$ErrorActionPreference='Stop'
. "$PSScriptRoot\Mobile.ps1"
. "$PSScriptRoot\SetupMobile.ps1"
$testPath=Join-Path $env:TEMP ('dnschoice-'+[guid]::NewGuid()+'.txt')
function Get-DnsChoicePath { $testPath }
function Get-ReceiptAddresses($domain) {if ($localIP) {$localIP}}
function Get-RemoteReceiptRecords($domain,$kind) {
    $script:calls++
    if ($kind -eq 1) {$answer}
}
function Request-ReceiptDnsConsent($domain,[switch]$Connect) {
    $script:prompts++
    return $choice
}
$site='test-tracker.duckdns.org'
$ip=$answer='192.168.1.50'
$calls=$prompts=0
$localIP=$ip
$choice='Decline'
Confirm-ReceiptAddress $site $ip -Connect
$localIP=$null
try {Confirm-ReceiptAddress $site $ip -Connect; throw 'Decline ignored'} catch {if ($_.Exception.Message -notlike 'DNS check cancelled*'){throw}}
if ($calls -or $prompts -ne 1){throw 'Unexpected request'}
$choice='Once'
Confirm-ReceiptAddress $site $ip -Connect
if (Test-DnsChoice $site){throw 'Saved once'}
$choice='Remember'
Confirm-ReceiptAddress $site $ip -Connect
$choice='Decline'
Confirm-ReceiptAddress $site $ip -Connect
if ($prompts -ne 3 -or $calls -ne 6 -or !(Test-DnsChoice $site)){throw 'Permission reuse failed'}
if (Test-DnsChoice 'different.duckdns.org'){throw 'Wrong hostname'}
try {Confirm-ReceiptAddress $site $ip; throw 'Setup reused consent'} catch {if ($_.Exception.Message -notlike 'DNS check cancelled*'){throw}}
$localIP='192.168.1.51'
try {Confirm-ReceiptAddress $site $ip -Connect;throw 'Bad local address accepted'} catch {if ($_.Exception.Message -notlike 'The hostname must*'){throw}}
if ($calls -ne 6){throw 'Conflict leaked'}
$localIP=$null
$answer='192.168.1.52'
try {Confirm-ReceiptAddress $site $ip -Connect;throw 'Bad fallback accepted'} catch {if ($_.Exception.Message -notlike 'The hostname must*'){throw}}
Clear-DnsChoice
if (Test-DnsChoice $site){throw 'Revoke failed'}
try {Confirm-ReceiptAddress $site $ip -Connect;throw 'Revoke ignored'} catch {if ($_.Exception.Message -notlike 'DNS check cancelled*'){throw}}
'PASS: DNS local first, decline, once, remember, scope, conflicting answers, revoke'
