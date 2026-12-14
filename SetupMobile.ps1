# PowerShell 5.1 rejects duplicate named arguments. Posh-ACME forwards the
# certificate parameters to New-PAAccount with its own explicit -EA Stop.
function Request-PhoneOrder($sub,$secret) {
    $ErrorActionPreference='Stop'
    $pass=ConvertTo-SecureString ([ReceiptSession]::RandomToken()) -AsPlainText -Force
    $request=@{Domain="$sub.duckdns.org";DirectoryUrl='LE_PROD';Plugin='DuckDNS'
        PluginArgs=@{DuckDomain=$sub;DuckToken=$secret}
        PfxPassSecure=$pass;AcceptTOS=$true;AlwaysNewKey=$true}
    try {
        $null=New-PACertificate @request 3>$null
    } catch {
        # Only report allowlisted steps and exception types. Server messages
        # and invocation details can contain credentials or private paths.
        $trace=$_.ScriptStackTrace
        $step=switch -Regex ($trace) {
            'New-PAAccount|Get-PAAccount' {'account registration';break}
            'New-PAOrder' {'certificate order';break}
            'Add-DnsTxt|Remove-DnsTxt|Publish-Challenge|Unpublish-Challenge' {'DuckDNS TXT update';break}
            'Submit-ChallengeValidation|Get-PAAuthorization' {'domain verification';break}
            'Submit-OrderFinalize' {'order finalization';break}
            'Complete-PAOrder' {'certificate download';break}
            'Set-PAServer|Get-PAServer' {'certificate directory lookup';break}
            default {'certificate request'}
        }
        $kind=$_.Exception.GetType().Name
        if ($_.Exception.Message -match 'rateLimited|too many (certificates|failed authorizations|requests)') {
            $kind='rate limit reached; wait before retrying'
        }
        throw "Setup stopped during $step ($kind). Upload is off."
    }
}
# Invoked explicitly from Mobile setup. No configuration or network on import.
function Set-PhoneCertificate($sub,$secret,$link) {
    $ErrorActionPreference='Stop'
    if ($sub -notmatch '^[a-z0-9][a-z0-9-]{1,53}[a-z0-9]$') {throw 'Check the DuckDNS subdomain.'}
    $name="$sub.duckdns.org"
    $homeDir="$env:LOCALAPPDATA\ReceiptTrackerMobile"
    $env:POSHACME_HOME=(New-Item "$homeDir\acme" -ItemType Directory -Force).FullName
    $stage='contacting DuckDNS'
    try {
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        $token=[Net.NetworkCredential]::new('',$secret).Password
        if ($token -notmatch '^[a-zA-Z0-9-]{20,100}$') {throw 'Invalid token'}
        $response=Invoke-RestMethod -Method Get -Uri "https://www.duckdns.org/update?domains=$sub&token=$token&ip=$($link.ip)" -MaximumRedirection 0 -TimeoutSec 20
        if ($response.Trim() -ne 'OK') {throw 'DNS update failed'}
        $stage='checking the DNS address. If the check was cancelled or the response did not match, retry after verifying the hostname'
        Confirm-ReceiptAddress $name $link.ip
        $stage='loading the certificate tools'
        Import-Module "$PSScriptRoot\acme\Posh-ACME.psd1" -ErrorAction Stop
        $stage='order'
        Request-PhoneOrder $sub $secret
        $stage='reading the issued certificate from local storage'
        $issued=Get-PACertificate -MainDomain $name
        if (!$issued.Thumbprint) {throw 'No certificate'}
        $stage='installing the server certificate in your Windows account'
        $issued | Install-PACertificate -StoreLocation CurrentUser -NotExportable -ErrorAction Stop
        $cert=Get-Item -LiteralPath "Cert:\CurrentUser\My\$($issued.Thumbprint)"
        if (!$cert.HasPrivateKey -or $cert.GetNameInfo('DnsName',$false) -ne $name -or !$cert.Verify()) {throw 'Invalid chain'}
        $stage='saving local mobile settings'
        $config=@{name=$name;ip=$link.ip;bits=$link.bits;network=$link.network;adapter=$link.adapter;thumb=$issued.Thumbprint}
        $config | ConvertTo-Json | Set-Content "$homeDir\settings.json" -Encoding UTF8
        return $cert.NotAfter.ToShortDateString()
    } catch {
        if ($stage -eq 'order') {
            if ($_.Exception.Message -match '^Setup stopped during [A-Za-z ]+ \([A-Za-z0-9 ;]+\)\. Upload is off\.$') {throw}
            throw 'Certificate request failed before completion. Upload is off.'
        }
        throw "Setup stopped while $stage. Upload is off."
    } finally {$token=$null}
}
function Request-PrivateRule {
    $cfgPath="$env:LOCALAPPDATA\ReceiptTrackerMobile\settings.json"
    if (!(Test-Path $cfgPath)) {throw 'Complete HTTPS setup first.'}
    $saved=Get-Content $cfgPath -Raw | ConvertFrom-Json
    $link=Get-HomeLink
    if (!(Test-HomeLink $link $saved)) {throw 'Connect to the configured Private home network first.'}
    $ip=([ipaddress]$link.ip).ToString()
    $question="Allow Windows PowerShell to receive TCP 49443 only on $ip from local subnets on Private networks? This firewall rule stays until removed. Uploads still require Connect iPhone."
    if ([Windows.Forms.MessageBox]::Show($question,'Receipt Tracker firewall','YesNo','Question') -ne 'Yes') {return}
    # Elevate only the fixed Windows cmdlet and a validated numeric adapter address.
    $cmd="New-NetFirewallRule -Name ReceiptTrackerPhone49443 -DisplayName 'Receipt Tracker phone upload' -Direction Inbound -Action Allow -Enabled True -Profile Private -Protocol TCP -LocalPort 49443 -LocalAddress $ip -RemoteAddress LocalSubnet -Program ([Environment]::SystemDirectory + '\WindowsPowerShell\v1.0\powershell.exe') -EdgeTraversalPolicy Block -ErrorAction Stop"
    $proc=Start-Process -FilePath "$([Environment]::SystemDirectory)\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList @('-NoProfile','-NonInteractive','-Command',$cmd) -WindowStyle Hidden -Verb RunAs -PassThru -Wait
    if ($proc.ExitCode) {throw 'Rule not added. It may already exist. Check Windows Defender Firewall with Advanced Security.'}
}
function Show-MobileSetup {
    $setup=[Windows.Forms.Form]::new()
    $setup.Text='Receipt Tracker | Set up or renew mobile HTTPS'
    $setup.ClientSize=[Drawing.Size]::new(610,588)
    $setup.FormBorderStyle='FixedDialog'
    $setup.StartPosition='CenterScreen'
    $setup.Font=[Drawing.Font]::new('Segoe UI',10)
    $null=New-Control $setup Label '1. Use only your own trusted home Wi-Fi. In Windows Settings > Network & internet, check the connection is Private. Reserve the laptop address in your router if possible.' 20 14 568 66
    $null=New-Control $setup Label '2. Register a dedicated random name at www.duckdns.org. The name will be public. Enter only the part before .duckdns.org. Never share your account token.' 20 84 568 61
    $null=New-Control $setup Label 'Subdomain' 20 154 160 28
    $sub=New-Control $setup TextBox '' 177 152 395 30
    $null=New-Control $setup Label 'DuckDNS token' 20 194 150 28
    $secret=New-Control $setup TextBox '' 177 193 395 30
    $secret.UseSystemPasswordChar=$true
    $null=New-Control $setup Label '3. Setup publishes your private IPv4 address and DNS proof, then requests a public certificate. No receipts are sent. Keys and ACME settings stay in your Windows profile. Setup can take several minutes. No automatic renewals.' 20 242 564 83
    $agree=New-Control $setup CheckBox "I accept the Let's Encrypt Subscriber Agreement at letsencrypt.org/repository/ and authorize the DNS update." 20 324 565 53
    $action=New-Control $setup Button 'Configure HTTPS' 20 390 200 42
    $firewall=New-Control $setup Button 'Allow home uploads in Firewall...' 238 390 333 42
    $firewall.add_Click({
        try {Request-PrivateRule} catch {[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Firewall setup')}
    })
    $notice=New-Control $setup Label '' 20 439 565 86
    $forget=New-Control $setup Button 'Forget Google DNS permission' 20 531 300 40
    $forget.add_Click({
        try {
            Clear-DnsChoice
            $notice.Text='Google DNS permission cleared. Connect iPhone will ask if Windows cannot resolve the name.'
        } catch {$notice.Text='Could not clear DNS permission. Check access to the mobile settings folder.'}
    })
    $action.add_Click({
        try {
            if (!$agree.Checked -or !$secret.TextLength) {throw 'Enter the token and review the agreement first.'}
            $action.Enabled=$false
            $link=Get-HomeLink
            Import-PhoneTypes
            $notice.Text='Configuring HTTPS. Keep this window open for a few minutes.'
            $notice.Refresh()
            $secured=ConvertTo-SecureString ($secret.Text.Trim()) -AsPlainText -Force
            $secret.Clear()
            $until=Set-PhoneCertificate ($sub.Text.Trim().ToLowerInvariant()) $secured $link
            $notice.Text="Ready through $until. Check the firewall rule before connecting."
        } catch {$notice.Text=$_.Exception.Message}
        finally {$action.Enabled=$true}
    })
    try {[void]$setup.ShowDialog()} finally {$setup.Dispose()}
}



