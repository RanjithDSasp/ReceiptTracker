$ErrorActionPreference='Stop'
. "$PSScriptRoot\Parse.ps1"
. "$PSScriptRoot\Database.ps1"
$sample=@('Cub','MN','1/6/26','PRODUCE','BANANAS 4011 $1.18 F','2.000 lb @ $0.59/lb',
    'GROCERY','GM CHEERIOS HN 016000124950 $6.99 F','SAVINGS -$1.00',
    'SUBTOTAL $7.17','TAX $0.10','TOTAL $7.27')
$id='A'*64
$scan=Convert-Receipt $sample @{} $id
if ($scan.rows.Count -ne 2 -or $scan.rows[0].unit -ne 'lb' -or $scan.rows[1].discountCents -ne 100) {throw 'Parser failed'}
$db=[ReceiptDb]::new(':memory:')
try {
    Initialize-Tables $db
    Save-Receipt $db $scan.receipt $scan.rows 'ocr'
    if ($db.Run('SELECT sum(net_cents) FROM items') -ne '717') {throw 'Net mismatch'}
    $sample[4]='UNKNOWN 4011 $1.18 F'
    if (Convert-Receipt $sample @{} $id) {throw 'Unknown label accepted'}
    $sample[4]='BANANAS 4011 $2.18 F'
    if (Convert-Receipt $sample @{} $id) {throw 'Mismatch accepted'}
} finally {$db.Dispose()}
$db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
try {
    if ($db.Run('PRAGMA integrity_check') -ne 'ok') {throw 'Integrity check failed'}
    if ($db.Run('SELECT count(*) FROM receipts WHERE subtotal_cents != (SELECT sum(net_cents) FROM items WHERE receipt_id=sha256)') -ne '0') {throw 'Subtotal mismatch'}
    foreach ($r in Import-Csv "$PSScriptRoot\review\receipts.csv") {
        # A reviewed source can be intentionally archived by the user.
        $archive=Join-Path "$PSScriptRoot\Deleted Receipts" $r.sha256
        if ((Test-Path -LiteralPath $archive) -and !$db.Run("SELECT 1 FROM receipts WHERE sha256='$($r.sha256)'")) {
            $archived=Get-ChildItem -LiteralPath $archive -File -Recurse | Where-Object {(Get-FileHash -LiteralPath $_.FullName).Hash -eq $r.sha256}
            if ($archived) {continue}
        }
        if ($db.Run("SELECT source FROM receipts WHERE sha256='$($r.sha256)'") -eq 'manual') {continue}
        if ($db.Run("SELECT total_cents FROM receipts WHERE sha256='$($r.sha256)'") -ne $r.totalCents) {throw 'Missing reviewed receipt'}
    }
    $db.Run('SELECT group_concat(category || " " || cents,", ") FROM (SELECT category,sum(net_cents) cents FROM items GROUP BY category)')
    'Checks passed'
} finally {$db.Dispose()}

