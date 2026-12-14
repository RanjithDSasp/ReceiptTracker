param([switch]$Rescan,[switch]$ExportOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Ocr.ps1"
. "$PSScriptRoot\Parse.ps1"
. "$PSScriptRoot\Database.ps1"
. "$PSScriptRoot\ReceiptFiles.ps1"
$reviews=Import-Csv "$PSScriptRoot\review\receipts.csv"
$items=Import-Csv "$PSScriptRoot\review\items.csv"
$catalog=@{}
foreach ($item in $items) {$catalog[$item.item]=$item.item}
$db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
try {
    Initialize-Tables $db
    . "$PSScriptRoot\PhotoMatch.ps1"
    $db.Run('CREATE TABLE IF NOT EXISTS photo_copies(photo TEXT PRIMARY KEY, original TEXT NOT NULL)')
    $db.Run('DELETE FROM photo_copies WHERE original NOT IN (SELECT sha256 FROM receipts) OR photo IN (SELECT sha256 FROM receipts)')
    $photos=@{}
    if (!$ExportOnly) {
    $files=@(Get-ReceiptFiles)
    foreach ($file in $files) {
        $id=(Get-FileHash -LiteralPath $file.FullName).Hash
        $previous=$db.Run("SELECT source FROM receipts WHERE sha256='$id'")
        if ($previous -and (!$Rescan -or $previous -eq 'manual')) {
            Write-Output "Already imported $($id.Substring(0,8))"
            continue
        }
        $transaction=$false
        try {
            if (!$previous -and $id -notin $reviews.sha256) {
                if ($db.Run("SELECT original FROM photo_copies WHERE photo='$id'")) {continue}
                if (!$photos.Count) {
                    foreach ($candidate in $files) {
                        $hash=(Get-FileHash -LiteralPath $candidate.FullName).Hash
                        $photos[$hash]=$candidate.FullName
                    }
                }
                $match=$null
                foreach ($key in $photos.Keys) {
                    if ($key -eq $id -or !$db.Run("SELECT 1 FROM receipts WHERE sha256='$key'")) {continue}
                    try {
                        if ([ReceiptPhotoMatch]::Same($file.FullName,$photos[$key])) {$match=$key;break}
                    } catch {continue}
                }
                if ($match) {
                    $db.Run("INSERT OR IGNORE INTO photo_copies VALUES('$id','$match')")
                    Write-Output "Already counted $($id.Substring(0,8)) as $($match.Substring(0,8))"
                    continue
                }
            }
            $lines=@(Read-ReceiptLines $file.FullName)
            $scan=Convert-Receipt $lines $catalog $id
            $receipt=$reviews | Where-Object sha256 -eq $id
            if ($receipt) {
                $rows=@($items | Where-Object sha256 -eq $id)
                $source='reviewed'
                if ((Get-PrintedDate $lines) -ne $receipt.date) {Write-Warning 'Using visually reviewed date'}
            } elseif ($scan) {
                $receipt=$scan.receipt
                $rows=$scan.rows
                $source='ocr'
            } else {
                Write-Warning "Review needed for $($file.Name). No new data saved."
                continue
            }
            $db.Run('BEGIN IMMEDIATE')
            $transaction=$true
            $db.Run("DELETE FROM receipts WHERE sha256='$id'")
            Save-Receipt $db $receipt $rows $source
            $db.Run('COMMIT')
            $transaction=$false
            Write-Output "$($receipt.date)  $source  $($rows.Count) lines  $($receipt.totalCents) cents"
        } catch {
            if ($transaction) {$db.Run('ROLLBACK')}
            Write-Warning "Could not import $($file.Name): $($_.Exception.Message) at line $($_.InvocationInfo.ScriptLineNumber)"
        } finally {$lines=$null}
    }
    }
    Move-ReviewedPhotos $db
    $db.Run("SELECT count(*) || ' receipts, ' || sum(total_cents) || ' cents, ' || (SELECT count(*) FROM items) || ' lines' FROM receipts")
    $csv=$db.Run(@"
SELECT group_concat(row_text, char(13)||char(10)) FROM (
 SELECT printf('%s,%s,%s,%s,%s,%g,%s,%.2f,%.2f,%.2f',
 purchase_date, store, state, category, item, quantity, unit,
 unit_cents/100.0, discount_cents/100.0, net_cents/100.0) AS row_text
 FROM receipts JOIN items ON receipt_id=sha256
 ORDER BY purchase_date, sha256, line)
"@)
    try {
        @('Date,Store,State,Category,Item,Quantity,Unit,UnitPriceUSD,DiscountUSD,NetUSD',$csv) |
            Set-Content -LiteralPath "$PSScriptRoot\Purchases.csv" -Encoding UTF8
    } catch { Write-Warning 'Close Purchases.csv and scan again to update the export.' }
} finally {$db.Dispose()}
& "$PSScriptRoot\BuildDashboard.ps1"


