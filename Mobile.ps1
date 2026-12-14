# Mobile only. Never substitute a different IP or change the machine's resolver.
function Get-ReceiptAddresses($domain) {
    try {[Net.Dns]::GetHostAddresses($domain) | ForEach-Object {$_.IPAddressToString}}
    catch [Net.Sockets.SocketException] {
        if ($_.Exception.SocketErrorCode -notin 'HostNotFound','NoData','TryAgain') {throw}
    }
}
function Get-DnsChoicePath {
    Join-Path $env:LOCALAPPDATA 'ReceiptTrackerMobile\google-dns-host.txt'
}
function Test-DnsChoice($domain) {
    try {return ([IO.File]::ReadAllText((Get-DnsChoicePath)) -ceq $domain)}
    catch {return $false}
}
function Clear-DnsChoice {
    $path=Get-DnsChoicePath
    if ([IO.File]::Exists($path)) {[IO.File]::WriteAllText($path,'')}
}
function Request-ReceiptDnsConsent($domain,[switch]$Connect) {
    $dialog=[Windows.Forms.Form]::new()
    try {
        $dialog.Text='Mobile DNS verification'
        $dialog.StartPosition='CenterScreen'
        $dialog.FormBorderStyle='FixedDialog'
        $dialog.MaximizeBox=$false
        $dialog.MinimizeBox=$false
        $dialog.Font=[Drawing.Font]::new('Segoe UI',10)
        $dialog.ClientSize=[Drawing.Size]::new(535,282)
        $null=New-Control $dialog Label "Windows found no address for $domain. Check this name using Google DNS over HTTPS?" 18 13 498 68
        $null=New-Control $dialog Label 'Google sees the hostname and your public IP. No receipt or DuckDNS token is sent. Your iPhone must still resolve the name separately.' 18 84 498 76
        $remember=New-Control $dialog CheckBox 'Remember for Connect iPhone when Windows finds no address for this hostname.' 18 159 498 58
        $remember.Visible=[bool]$Connect
        $yes=New-Control $dialog Button 'Yes' 292 228 106 38
        $no=New-Control $dialog Button 'No' 410 228 106 38
        $yes.DialogResult='Yes'
        $no.DialogResult='No'
        $dialog.CancelButton=$no
        $dialog.ActiveControl=$no
        if ($dialog.ShowDialog() -ne 'Yes') {return 'Decline'}
        if ($Connect -and $remember.Checked) {return 'Remember'}
        return 'Once'
    } finally {$dialog.Dispose()}
}
function Get-RemoteReceiptRecords($domain,$kind) {
    $url="https://dns.google/resolve?name=$domain&type=$kind&edns_client_subnet=0.0.0.0/0"
    $reply=Invoke-RestMethod -Uri $url -TimeoutSec 8 -MaximumRedirection 0 -ErrorAction Stop
    if ($null -eq $reply.Status -or $reply.Status -ne 0 -or $reply.TC -or
        $reply.Question.Count -ne 1 -or $reply.Question[0].name.TrimEnd('.') -ne $domain -or
        $reply.Question[0].type -ne $kind) {throw 'Encrypted DNS response was incomplete.'}
    foreach ($record in $reply.Answer) {
        if ($record.type -ne $kind -or $record.name.TrimEnd('.') -ne $domain) {throw 'Unexpected DNS alias or address type.'}
        $record.data
    }
}
function Confirm-ReceiptAddress($domain,$ip,[switch]$Connect) {
    if ($domain -notmatch '^[a-z0-9-]{3,55}\.duckdns\.org$' -or $ip -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)') {throw 'Invalid home network address or hostname.'}
    $answers=@(Get-ReceiptAddresses $domain)
    if (!$answers.Count) {
        if (!$Connect -or !(Test-DnsChoice $domain)) {
            $decision=Request-ReceiptDnsConsent $domain -Connect:$Connect
            if ($decision -notin 'Once','Remember') {throw 'DNS check cancelled. Upload is off.'}
            if ($Connect -and $decision -eq 'Remember') {
                try {[IO.File]::WriteAllText((Get-DnsChoicePath),$domain)}
                catch {throw 'Could not save DNS permission. Retry without Remember. Upload is off.'}
            }
        }
        $answers=@(Get-RemoteReceiptRecords $domain 1)
        $answers+=@(Get-RemoteReceiptRecords $domain 28)
    }
    if ($answers.Count -ne 1 -or $answers[0] -ne $ip) {
        throw 'The hostname must point exclusively to this laptop. No upload started.'
    }
}

# No network or certificate work at script load. All callers start in offline mode.
function Get-HomeLink {
    $links=@(foreach ($profile in Get-NetConnectionProfile -ErrorAction Stop) {
        if ($profile.NetworkCategory -ne 'Private') {continue}
        $index=$profile.InterfaceIndex
        $nic=Get-NetAdapter -InterfaceIndex $index -ErrorAction Stop
        if (!$nic.HardwareInterface -or $nic.Status -ne 'Up') {continue}
        foreach ($address in Get-NetIPAddress -InterfaceIndex $index -AddressFamily IPv4 -AddressState Preferred) {
            if ($address.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)' -and $address.PrefixLength -ge 8) {
                [pscustomobject]@{ip=$address.IPAddress;bits=[int]$address.PrefixLength;network=[string]$profile.InstanceID;adapter=[string]$nic.InterfaceGuid}
            }
        }
    })
    if ($links.Count -ne 1 -or !$links[0].network) {
        throw 'Mobile upload requires one trusted Private home network. In Windows Settings > Network & internet, open your home connection and check its network profile. Leave public and guest networks Public.'
    }
    return $links[0]
}
function Test-HomeLink($homeLink,$saved) {
    return ($homeLink.ip -eq $saved.ip -and $homeLink.network -eq $saved.network -and
        $homeLink.adapter -eq $saved.adapter -and $homeLink.bits -eq $saved.bits)
}
function Import-PhoneTypes {
    if (!('ReceiptSession' -as [type])) {
        Add-Type -Path "$PSScriptRoot\ReceiptSession.cs" -ReferencedAssemblies System,System.Core,System.Drawing
    }
    if (!('QRCoder.QRCodeGenerator' -as [type])) {Add-Type -Path "$PSScriptRoot\QRCoder.dll"}
}
function New-PhoneQR($url) {
    $q=[QRCoder.QRCodeGenerator]::GenerateQrCode([Text.Encoding]::UTF8.GetBytes($url),[QRCoder.QRCodeGenerator+ECCLevel]::M)
    $renderer=[QRCoder.QRCode]::new($q)
    try {return $renderer.GetGraphic(6)} finally {$renderer.Dispose();$q.Dispose()}
}
function Show-PhoneSession($session,$homeLink) {
    $win=[Windows.Forms.Form]::new()
    $win.Text='Receipt Tracker | Mobile upload'
    $win.ClientSize=[Drawing.Size]::new(438,538)
    $win.StartPosition='CenterScreen'
    $win.FormBorderStyle='FixedDialog'
    $win.MaximizeBox=$false
    $win.Font=[Drawing.Font]::new('Segoe UI',11)
    $label=New-Control $win Label 'Scan with Camera on your iPhone.' 20 18 395 57
    $box=New-Control $win PictureBox '' 34 75 370 370
    $box.SizeMode='Zoom'
    $pin=New-Control $win Label '' 25 160 390 70
    $pin.Font=[Drawing.Font]::new('Consolas',32)
    $pin.TextAlign='MiddleCenter'
    $pin.Visible=$false
    $permit=New-Control $win Button 'Approve matching code' 91 266 256 45
    $permit.Visible=$false
    $stop=New-Control $win Button 'Disconnect and return offline' 50 471 340 44
    $stop.add_Click({$session.Dispose();$win.Close()})
    $permit.add_Click({$session.Approve($pin.Text);$permit.Visible=$false})
    $tick=[Windows.Forms.Timer]::new()
    $tick.Interval=700
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $tick.add_Tick({
        try {
            if ($watch.Elapsed.TotalSeconds -gt 5) {
                if (!(Test-HomeLink (Get-HomeLink) $homeLink)) {$session.Dispose()}
                $watch.Restart()
            }
            if ($session.Closed) {$win.Close();return}
            if ($session.Connected) {
                $box.Visible=$permit.Visible=$false
                $pin.Visible=$true
                $pin.Text='Connected'
                $label.Text="Saved $($session.Received) new image(s). Disconnect when done. Idle limit 10 minutes, maximum 30 minutes."
            } elseif ($session.Code) {
                $box.Visible=$false
                $pin.Visible=$permit.Visible=$true
                $pin.Text=$session.Code
                $label.Text='Check the code on your iPhone. Disconnect immediately if it differs.'
            }
        } catch {$session.Dispose();$win.Close()}
    })
    try {
        $box.Image=New-PhoneQR $session.Link
        $label.Text='Scan with iPhone Camera within 5 minutes. Never bypass a Safari security warning.'
        $tick.Start()
        [void]$win.ShowDialog()
    } finally {
        $session.Dispose()
        $tick.Dispose()
        if ($box.Image) {$box.Image.Dispose()}
        $win.Dispose()
    }
}
function Start-PhoneUpload {
    $settings="$env:LOCALAPPDATA\ReceiptTrackerMobile\settings.json"
    if (!(Test-Path $settings)) {throw 'First click Mobile setup. You need a DuckDNS name and trusted HTTPS certificate. No listener has started.'}
    $conf=Get-Content $settings -Raw | ConvertFrom-Json
    $link=Get-HomeLink
    if (!(Test-HomeLink $link $conf)) {throw 'Home network or address changed. Return to the configured home network or run Mobile setup again.'}
    if ($conf.name -notmatch '^[a-z0-9-]{3,55}\.duckdns\.org$' -or $conf.thumb -notmatch '^[0-9A-F]{40}$') {throw 'Run Mobile setup again.'}
    $cert=Get-Item -LiteralPath "Cert:\CurrentUser\My\$($conf.thumb)" -ErrorAction Stop
    if (!$cert.HasPrivateKey -or $cert.NotAfter -lt (Get-Date).AddMinutes(31) -or
        $cert.GetNameInfo('DnsName',$false) -ne $conf.name -or !$cert.Verify()) {
        throw 'Cannot verify this certificate. Run Mobile setup to check renewal. Do not bypass certificate warnings.'
    }
    Confirm-ReceiptAddress $conf.name $link.ip -Connect
    Import-PhoneTypes
    $page=Get-Content "$PSScriptRoot\Phone.html" -Raw -Encoding UTF8
    $session=[ReceiptSession]::new([ipaddress]$link.ip,$link.bits,49443,$conf.name,$cert,$page,"$PSScriptRoot\Receipts")
    try {Show-PhoneSession $session $link} finally {$session.Dispose()}
}


