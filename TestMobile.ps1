$ErrorActionPreference='Stop'
. "$PSScriptRoot\Mobile.ps1"
Import-PhoneTypes
Add-Type -AssemblyName System.Drawing
$work=(New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("tracker-mobile-"+[guid]::NewGuid()))).FullName
$key=[Security.Cryptography.RSACryptoServiceProvider]::new(2048)
$key.PersistKeyInCsp=$false
$req=[Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=localhost',$key,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
$ephemeral=$req.CreateSelfSigned([DateTimeOffset]::Now.AddMinutes(-5),[DateTimeOffset]::Now.AddDays(1))
$cert=[Security.Cryptography.X509Certificates.X509Certificate2]::new($ephemeral.Export('Pfx'))
$server=[ReceiptSession]::new([ipaddress]::Loopback,32,0,'localhost',$cert,(Get-Content "$PSScriptRoot\Phone.html" -Raw),$work)
$link=[uri]$server.Link
function Invoke-Trial($path,$bearer,[byte[]]$data=@(),$origin=$link.Authority) {
    $client=[Net.Sockets.TcpClient]::new()
    try {
        $client.Connect([ipaddress]::Loopback,$link.Port)
        $client.ReceiveTimeout=6000
        $stream=[Net.Security.SslStream]::new($client.GetStream(),$false,[Net.Security.RemoteCertificateValidationCallback]{param($obj,$remote,$chain,$errs) return $remote.GetCertHashString() -eq $cert.Thumbprint})
        $stream.AuthenticateAsClient('localhost')
        $method=if ($bearer) {'POST'} else {'GET'}
        $request="$method /$path HTTP/1.1~Host: $($link.Authority)~Origin: https://$origin~Authorization: Bearer $bearer~Content-Type: image/jpeg~Content-Length: $($data.Length)~~"
        $bytes=[Text.Encoding]::ASCII.GetBytes($request.Replace('~',([string][char]13+[char]10)))
        $stream.Write($bytes,0,$bytes.Length)
        if ($data.Length) {$stream.Write($data,0,$data.Length)}
        $reply=([IO.StreamReader]::new($stream)).ReadToEnd()
        if ($reply -notmatch '^HTTP/1.1 (\d+)') {throw 'Missing HTTP status'}
        return @{status=$Matches[1];body=($reply -split '\r\n\r\n',2)[1]}
    } finally {$client.Close()}
}
try {
    $qr=New-PhoneQR $link.AbsoluteUri
    if ($qr.Width -lt 200) {throw 'QR failed'}
    $qr.Dispose()
    $token=$link.Fragment.Substring(1)
    if ((Invoke-Trial '' '').body -notmatch 'Take photo') {throw 'Upload form unavailable'}
    if ((Invoke-Trial 'tracker.sqlite' '').status -ne 403) {throw 'Unexpected file access'}
    if ((Invoke-Trial 'pair' $token @() 'untrusted.invalid').status -ne 403) {throw 'Unexpected origin accepted'}
    $paired=Invoke-Trial 'pair' $token
    $auth,$code=$paired.body.Split(' ')
    if ($server.Code -ne $code -or !$auth) {throw 'Pairing failed'}
    if ((Invoke-Trial 'pair' $token).status -ne 403) {throw 'Pairing replay'}
    $server.Approve('wrong')
    if ((Invoke-Trial 'upload' $auth).status -ne 403) {throw 'Upload before approval'}
    $server.Approve($code)
    if ((Invoke-Trial 'status' $auth).body -ne 'ready') {throw 'Approval failed'}
    if ((Invoke-Trial 'upload' $auth @(1,2,3,4)).status -ne 400) {throw 'Invalid image accepted'}
    $img=[Drawing.Bitmap]::new(320,600)
    $buffer=[IO.MemoryStream]::new()
    $img.Save($buffer,[Drawing.Imaging.ImageFormat]::Jpeg)
    $img.Dispose()
    $outcome=Invoke-Trial 'upload' $auth $buffer.ToArray()
    if ($outcome.status -ne 200) {throw $outcome.body}
    $null=Invoke-Trial 'upload' $auth $buffer.ToArray()
    if ($server.Received -ne 1 -or @(Get-ChildItem $work -File).Count -ne 1) {throw 'Duplicate or missing image'}
    $null=Invoke-Trial 'end' $auth
    Start-Sleep -Milliseconds 100
    if (!$server.Closed) {throw 'Session still open'}
} finally {$server.Dispose();$cert.Dispose();$key.Dispose();$ephemeral.Dispose()}
$probe=[Net.Sockets.TcpClient]::new()
try {$probe.Connect([ipaddress]::Loopback,$link.Port);throw 'Listener still active'} catch [Net.Sockets.SocketException] {} finally {$probe.Dispose()}
'PASS: loopback HTTPS, QR generation, origin check, pairing, replay rejection, approval, upload validation, duplicates and disconnect.'

