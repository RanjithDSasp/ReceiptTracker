param([switch]$DataOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Database.ps1"
$db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
try {
    # Only report fields leave the database. Row numbers identify receipts within this snapshot.
    $json=$db.Run(@"
SELECT json_group_array(json_object('id',r.rowid,'date',purchase_date,'store',store,
 'state',state,'tax',tax_cents,'total',total_cents,'item',item,'category',category,
 'qty',quantity,'unit',unit,'price',unit_cents,'discount',discount_cents,'net',net_cents))
FROM receipts r JOIN items i ON r.sha256=i.receipt_id
ORDER BY purchase_date
"@)
} finally {$db.Dispose()}
if ($DataOnly) {return $json}
$template=Get-Content "$PSScriptRoot\dashboard\template.html" -Raw -Encoding UTF8
$art=[Convert]::ToBase64String([IO.File]::ReadAllBytes("$PSScriptRoot\dashboard\groceries.png"))
$market=[Convert]::ToBase64String([IO.File]::ReadAllBytes("$PSScriptRoot\dashboard\market.png"))
$html=$template.Replace('/*STYLE*/',(Get-Content "$PSScriptRoot\dashboard\style.css" -Raw -Encoding UTF8)).
    Replace('/*SCRIPT*/',(Get-Content "$PSScriptRoot\dashboard\app.js" -Raw -Encoding UTF8)).
    Replace('/*GROCERIES*/',$art).
    Replace('/*MARKET*/',$market).
    Replace('/*ROWS*/',$json.Replace('<','\u003c'))
Set-Content "$PSScriptRoot\Dashboard.html" $html -Encoding UTF8


