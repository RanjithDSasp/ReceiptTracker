if (!('ReceiptPhotoMatch' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
public static class ReceiptPhotoMatch {
    // Re-encoding slightly changes individual pixels. Compare the entire
    // photo, including each local patch, so even changed digits stand out.
    static Bitmap Preview(Image source) {
        var result = new Bitmap(512, 1024);
        using (var g = Graphics.FromImage(result)) {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(source, new Rectangle(0,0,512,1024), 0,0,source.Width,source.Height,GraphicsUnit.Pixel);
        }
        return result;
    }
    static void Orient(Image image) {
        if (image.Width > image.Height) image.RotateFlip(RotateFlipType.Rotate90FlipNone);
    }
    public static bool Same(string first,string second) {
        using (var a = Image.FromFile(first))
        using (var b = Image.FromFile(second)) {
            Orient(a); Orient(b);
            if (Math.Min(a.Height,b.Height)<600 || Math.Abs((double)a.Width/a.Height - (double)b.Width/b.Height)>0.0006) return false;
            using (var x = Preview(a))
            using (var y = Preview(b)) {
                int total=0, dark=0, light=0;
                for(int j=0;j<1024;j+=8) for(int i=0;i<512;i+=8) {
                    int patch=0;
                    for(int v=j;v<j+8;v++) for(int u=i;u<i+8;u++) {
                        var p=x.GetPixel(u,v); var q=y.GetPixel(u,v);
                        int f=p.R+2*p.G+p.B, t=q.R+2*q.G+q.B;
                        if(f<400) dark++;
                        if(f>680) light++;
                        int d=Math.Abs(f-t);
                        if(d>100) return false;
                        patch+=d;
                    }
                    if(patch>64*4*5) return false;
                    total+=patch;
                }
                return total<512*1024*4*2 && dark>500 && light>500;
            }
        }
    }
}
"@
}

