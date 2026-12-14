using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Net.Security;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Drawing;
using System.Drawing.Imaging;
using System.Text;
using System.Collections.Generic;
using System.Threading;
using System.Diagnostics;

public sealed class ReceiptSession : IDisposable {
    readonly object gate=new object();
    readonly TcpListener listener;
    readonly HashSet<TcpClient> clients=new HashSet<TcpClient>();
    readonly X509Certificate2 cert;
    readonly string page,folder,authority,nonce;
    readonly IPAddress local;
    readonly int prefix;
    readonly Stopwatch clock=Stopwatch.StartNew();
    readonly Timer expiry;
    string qr,session,phone,code;
    long last;
    bool paired,closed;
    int received;
    public string Link {get {lock(gate) return qr==null?null:"https://"+authority+"/#"+qr;}}
    public string Code {get {lock(gate) return code;}}
    public bool Connected {get {lock(gate) return paired;}}
    public bool Closed {get {lock(gate) return closed;}}
    public int Received {get {lock(gate) return received;}}
    public static string RandomToken(){
        byte[] b=new byte[24];
        using(var rng=RandomNumberGenerator.Create()) rng.GetBytes(b);
        return Convert.ToBase64String(b).Replace('+','-').Replace('/','_');
    }
    public ReceiptSession(IPAddress ip,int bits,int port,string name,X509Certificate2 certificate,string html,string path){
        local=ip;prefix=bits;cert=certificate;folder=path;
        nonce=RandomToken();qr=RandomToken();
        page=html.Replace("@nonce@",nonce);
        listener=new TcpListener(ip,port);
        listener.ExclusiveAddressUse=true;
        listener.Start(5);
        authority=name+":"+((IPEndPoint)listener.LocalEndpoint).Port;
        expiry=new Timer(delegate {lock(gate){if(Expired())Dispose();}},null,1000,1000);
        try {
            System.Net.NetworkInformation.NetworkChange.NetworkAddressChanged+=OnNetworkChange;
            new Thread(Accept){IsBackground=true}.Start();
        } catch { Dispose();throw; }
    }
    void OnNetworkChange(object sender,EventArgs args){ Dispose(); }
    bool Expired(){
        long ms=clock.ElapsedMilliseconds;
        return closed || ms>=1800000 || (paired?ms-last>=600000:ms>=300000);
    }
    public void Approve(string shown){
        lock(gate){
            if(!Expired() && code!=null && shown==code){paired=true;code=null;last=clock.ElapsedMilliseconds;}
        }
    }
    public void Dispose(){
        lock(gate){
            if(closed)return;
            closed=true;paired=false;qr=session=phone=code=null;
            expiry.Dispose();listener.Stop();
            foreach(var c in clients)c.Close();
            System.Net.NetworkInformation.NetworkChange.NetworkAddressChanged-=OnNetworkChange;
        }
    }
    bool SameNetwork(IPAddress peer){
        byte[] a=local.GetAddressBytes(), b=peer.GetAddressBytes();
        for(int i=0;i<prefix;i++)if(((a[i/8]^b[i/8])&(128>>(i%8)))!=0)return false;
        return true;
    }
    void Accept(){
        try{
            while(!Closed){
                TcpClient c=listener.AcceptTcpClient();
                lock(gate){
                    if(Expired()||clients.Count>=6||!SameNetwork(((IPEndPoint)c.Client.RemoteEndPoint).Address)){
                        c.Close();continue;
                    }
                    clients.Add(c);
                }
                ThreadPool.QueueUserWorkItem(delegate {Serve(c);});
            }
        }catch(Exception){Dispose();}
    }
    void Reply(Stream s,int status,string text,bool html=false){
        byte[] body=Encoding.UTF8.GetBytes(text);
        string h="HTTP/1.1 "+status+(status==200?" OK":" Error")+"\r\nConnection: close\r\nCache-Control: no-store\r\n"+
        "Referrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\n"+
        "Content-Security-Policy: default-src 'none'; script-src 'nonce-"+nonce+"'; style-src 'unsafe-inline'; img-src blob:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n"+
        "Content-Type: "+(html?"text/html":"text/plain")+"; charset=utf-8\r\nContent-Length: "+body.Length+"\r\n\r\n";
        byte[] header=Encoding.ASCII.GetBytes(h);
        s.Write(header,0,header.Length);s.Write(body,0,body.Length);
    }
    void Serve(TcpClient c){
        try{
            c.SendTimeout=c.ReceiveTimeout=10000;
            string peer=((IPEndPoint)c.Client.RemoteEndPoint).Address.ToString();
            using(var deadline=new Timer(delegate {c.Close();},null,45000,Timeout.Infinite))
            using(var s=new SslStream(c.GetStream(),false)){
                s.AuthenticateAsServer(cert,false,SslProtocols.Tls12,false);
                var request=new StringBuilder();
                int tail=0;
                while(tail!=0x0d0a0d0a){
                    int ch=s.ReadByte();
                    if(ch<0||ch>126||request.Length>=12288)return;
                    request.Append((char)ch);tail=(tail<<8)|ch;
                }
                string[] lines=request.ToString().TrimEnd().Split(new[]{"\r\n"},StringSplitOptions.None);
                var headers=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
                for(int n=1;n<lines.Length;n++){
                    int split=lines[n].IndexOf(':');if(split<1)return;
                    headers.Add(lines[n].Substring(0,split),lines[n].Substring(split+1).Trim());
                }
                if(headers["Host"]!=authority||headers.ContainsKey("Transfer-Encoding"))return;
                if(lines[0]=="GET / HTTP/1.1"){Reply(s,200,page,true);return;}
                string auth;
                if(!headers.ContainsKey("Origin")||headers["Origin"]!="https://"+authority||
                    !headers.TryGetValue("Authorization",out auth)){Reply(s,403,"Denied");return;}
                int status=403;string message="Session ended. Scan a new code.";bool upload=false,disconnect=false;
                lock(gate){
                    if(Expired())return;
                    if(lines[0]=="POST /pair HTTP/1.1" && qr!=null && auth=="Bearer "+qr){
                        qr=null;phone=peer;session=RandomToken();code=RandomToken().Substring(0,6);
                        status=200;message=session+" "+code;
                    }else if(session!=null&&auth=="Bearer "+session&&phone==peer){
                        if(lines[0]=="POST /status HTTP/1.1"){status=200;message=paired?"ready":"waiting";}
                        if(lines[0]=="POST /end HTTP/1.1"){disconnect=true;status=200;message="Disconnected";}
                        if(lines[0]=="POST /upload HTTP/1.1"&&paired&&received<30)upload=true;
                    }
                }
                if(upload){
                    int length;
                    if(!headers.ContainsKey("Content-Length")||!Int32.TryParse(headers["Content-Length"],out length)||
                       length<4||length>15*1024*1024||headers["Content-Type"]!="image/jpeg"){
                        Reply(s,400,"Use a JPEG up to 15 MB.");return;
                    }
                    byte[] bytes=new byte[length];
                    for(int pos=0;pos<length;){
                        int read=s.Read(bytes,pos,length-pos);if(read==0)return;pos+=read;
                    }
                    try{message=Save(bytes,peer,auth);status=200;}
                    catch(Exception){message="Could not save image. Retry with a smaller photo.";status=400;}
                }
                Reply(s,status,message);
                if(disconnect)Dispose();
            }
        }catch(Exception){ /* Malformed or interrupted client. Never log credentials or image data. */ }
        finally{lock(gate)clients.Remove(c);c.Close();}
    }
    static void ValidateDimensions(byte[] b){
        if(b[0]!=255||b[1]!=216)throw new InvalidDataException();
        int i=2;
        while(i+9<b.Length && b[i++]==255){
            int marker=b[i++],size=b[i]*256+b[i+1];
            if(size<2||i+size>b.Length)break;
            if(marker==192||marker==194){
                int w=b[i+5]*256+b[i+6],h=b[i+3]*256+b[i+4];
                if(size<8||w<1||h<1||w>6000||h>6000||(long)w*h>16000000)break;
                return;
            }
            if(marker==218 || (marker>=192&&marker<208&&marker!=196))break;
            i+=size;
        }
        throw new InvalidDataException();
    }
    // Redraw pixels into a fresh image. Never store client names, EXIF or the request body.
    static readonly object decoder=new object();
    string Save(byte[] bytes,string peer,string auth){
        lock(decoder){
            ValidateDimensions(bytes);
            using(var input=new MemoryStream(bytes))
            using(var image=Image.FromStream(input,false,true))
            using(var clean=new Bitmap(image.Width,image.Height,PixelFormat.Format24bppRgb))
            using(var output=new MemoryStream()){
                using(var g=Graphics.FromImage(clean))g.DrawImageUnscaled(image,0,0);
                clean.Save(output,ImageFormat.Jpeg);
                string hash;
                using(var sha=SHA256.Create())hash=BitConverter.ToString(sha.ComputeHash(output.ToArray())).Replace("-","");
                string path=Path.Combine(folder,"Mobile_"+hash+".jpg");
                lock(gate){
                    if(Expired()||!paired||phone!=peer||auth!="Bearer "+session||received>=30)throw new InvalidOperationException();
                    last=clock.ElapsedMilliseconds;
                    if(File.Exists(path))return "Already received this image.";
                    string tmp=path+"."+Guid.NewGuid().ToString("N")+".part";
                    try{File.WriteAllBytes(tmp,output.ToArray());File.Move(tmp,path);}
                    finally{if(File.Exists(tmp))File.Delete(tmp);}
                    received++;
                    return "Saved on laptop. Check the tracker for review.";
                }
            }
        }
    }
}
