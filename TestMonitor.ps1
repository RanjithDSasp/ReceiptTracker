$ErrorActionPreference='Stop'
# Exercise the monitor against an isolated, empty project with a blank test image.
$work=Join-Path $env:TEMP ("receipt-check-"+[guid]::NewGuid())
$null=New-Item -ItemType Directory $work
$null=New-Item -ItemType Directory "$work\Receipts","$work\review"
Copy-Item "$PSScriptRoot\*.ps1" $work
Copy-Item "$PSScriptRoot\dashboard" $work -Recurse
foreach ($name in 'receipts','items') {
    Get-Content "$PSScriptRoot\review\$name.csv" -First 1 | Set-Content "$work\review\$name.csv"
}
. "$work\Monitor.ps1" -CheckOnly
$blank=[Drawing.Bitmap]::new(300,400)
$blank.Save("$work\Receipts\test.png",[Drawing.Imaging.ImageFormat]::Png)
$blank.Dispose()
Test-FolderChange
if ($script:entries.Count) {throw 'Imported before stable'}
Test-FolderChange
if ($script:entries.Count -ne 1 -or !$script:entries[0].Pending) {throw 'Review queue failed'}
$entry=$script:entries[0]
$draft=Get-ReviewData $entry
$dummy=[Windows.Forms.Form]::new()
$grid=New-ItemGrid $dummy
function Invoke-ReviewButton($parent,$caption) {
    $b=$parent.Controls | Where-Object Text -eq $caption
    if (!$b) {throw "Missing button $caption"}
    $handler=[Windows.Forms.Button].GetMethod('OnClick',[Reflection.BindingFlags]'Instance,NonPublic')
    $handler.Invoke($b,@([EventArgs]::Empty))
}
$summary=New-Control $dummy Label '' 0 0 250 20
Add-ItemButtons $dummy $grid $summary
$null=$dummy.Handle
$null=$grid.Handle
$null=$grid.Rows.Add([object[]]@('Bag','1','each','17.43','0.00'))
$grid.CurrentCell=$grid.Rows[0].Cells[3]
Invoke-ReviewButton $dummy 'Edit item'
if (!$grid.IsCurrentCellInEditMode -or $grid.CurrentCell.ColumnIndex -ne 0){throw 'Name edit did not start'}
$grid.EditingControl.Text='Food Donation Bag'
[void]$grid.EndEdit()
if ((Read-GridItems $grid).item -ne 'Food Donation Bag') {throw 'Rename failed'}
$null=$grid.Rows.Add([object[]]@('Extra row','1','each','17.43','0.00'))
$grid.CurrentCell=$grid.Rows[1].Cells[4]
Invoke-ReviewButton $dummy 'Delete row'
if ($grid.Rows.Count -ne 2 -or (Read-GridItems $grid).item -ne 'Food Donation Bag'){throw 'Delete failed'}
Invoke-ReviewButton $dummy 'Add item'
if (!$grid.IsCurrentCellInEditMode -or $grid.CurrentCell.RowIndex -ne 1) {throw 'Add failed'}
[void]$grid.CancelEdit()
$grid.Rows.Clear()
'Item edit, add and delete checks passed'
$incomplete=[pscustomobject]@{item='Unknown product';quantity=1;unit='each';unitCents=$null;discountCents=0;check=$true}
Add-ReviewRow $grid $incomplete
if ($grid.Rows[0].Cells[3].Value -ne '' -or $grid.Rows[0].DefaultCellStyle.BackColor.Name -ne 'LemonChiffon') {throw 'Missing price not shown correctly'}
try {$null=Read-GridItems $grid;throw 'Missing price accepted'} catch {if ($_.Exception.Message -notmatch 'missing unit price') {throw}}
if (!$grid.Columns[5].ReadOnly -or $grid.Rows[0].Cells[5].FormattedValue -ne '') {throw 'Incomplete total'}
$cells=$grid.Rows[0].Cells
foreach ($case in @('2','9.49','0','18.98'),@('0.550','4.99','0','2.74'),@('2.490','0.59','0','1.47'),@('1.400','2.99','0','4.19'),@('2.980','1.88','0','5.60'),@('1.5','0.99','0.10','1.39'),@('1','1.00','1.00','0.00'),@('1','1.00','2.00',''),@('2','','0','')) {
    $cells[1].Value=$case[0];$cells[3].Value=$case[1];$cells[4].Value=$case[2]
    if ($cells[5].FormattedValue -ne $case[3]) {throw "Wrong preview for $case"}
}
$cells[1].Value='1'
'Line total checks passed'
$grid.Rows[0].Cells[3].Value='4.99'
if ((Read-GridItems $grid).netCents -ne 499) {throw 'Price correction failed'}
$grid.Rows.Clear()
[void]$grid.Rows.Add([object[]]@('Bananas','2.5','lb','0.60','0.10'))
$lines=@(Read-GridItems $grid)
if ($lines.Count -ne 1 -or $lines[0].netCents -ne 140) {throw 'Grid arithmetic failed'}
Save-Correction $entry '2026-01-01' 5 145 $lines
$record=Get-ReviewData $entry
if ($record.total -ne 145 -or $record.rows[0].item -ne 'Bananas') {throw 'Review load failed'}
$lines[0].netCents=90
$failed=$false
try {Save-Correction $entry '2026-01-02' 5 95 $lines} catch {$failed=$true}
if (!$failed -or (Get-ReviewData $entry).total -ne 145) {throw 'Rollback failed'}
$lines[0].netCents=140
Save-Correction $entry '2026-01-02' 10 150 $lines
Invoke-Scan -ExportOnly
$entry=$script:entries[0]
if ($entry.Path -ne "$work\Receipts\Reviewed\test.png" -or (Test-Path "$work\Receipts\test.png")) {throw 'Saved photo not moved'}
if ((Show-Review $entry -CheckOnly) -ne 1) {throw 'Reviewed item not editable'}
Save-Correction $entry '2026-01-02' 10 150 $lines
Copy-Item -LiteralPath $entry.Path -Destination "$work\Receipts\copy.png"
& "$work\Import.ps1" -Rescan
Update-List
if ($script:entries.Count -ne 1 -or $script:entries[0].Pending -or (Get-ReviewData $entry).total -ne 150) {throw 'Rescan failed'}
if (!(Select-String -Path "$work\Dashboard.html" -SimpleMatch '"total":150')) {throw 'Report stale'}
$dummy.Dispose()
'Monitor checks passed'

$sample=[Drawing.Bitmap]::new(512,1024)
$g=[Drawing.Graphics]::FromImage($sample)
$g.Clear([Drawing.Color]::White)
$g.FillRectangle([Drawing.Brushes]::Black,64,64,128,128)
$sample.Save("$work\a.png",[Drawing.Imaging.ImageFormat]::Png)
$sample.Save("$work\b.jpg",[Drawing.Imaging.ImageFormat]::Jpeg)
$g.FillRectangle([Drawing.Brushes]::Black,150,500,5,8)
$sample.Save("$work\c.png",[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$sample.Dispose()
if (![ReceiptPhotoMatch]::Same("$work\a.png","$work\b.jpg")) {throw 'Re-encoded copy missed'}
if ([ReceiptPhotoMatch]::Same("$work\a.png","$work\c.png")) {throw 'Different photo merged'}
'Photo matching checks passed'

$copy=[pscustomobject]@{Id=(Get-FileHash "$work\b.jpg").Hash;Path="$work\b.jpg";Pending=$true}
$db=[ReceiptDb]::new("$work\tracker.sqlite")
try {$db.Run("INSERT INTO photo_copies VALUES('$($copy.Id)','$($entry.Id)')")} finally {$db.Dispose()}
$draft=Get-ReviewData $copy
if (!$draft.isCopy -or $draft.total -ne 150 -or (Show-Review $copy -CheckOnly) -ne 1) {throw 'Copy review failed'}
try {Save-Correction $copy '2026-01-02' 10 150 $lines;throw 'Copy saved twice'} catch {if ($_.Exception.Message -notmatch '^Already counted') {throw}}
if ((Get-ReviewData $entry).isCopy) {throw 'Original locked'}
'Duplicate review checks passed'




# All removal scenarios run against generated images in the temporary project.
if ([IO.Path]::GetDirectoryName($work) -ne $env:TEMP.TrimEnd('\') -or [IO.Path]::GetFileName($work) -notlike 'receipt-check-*') {throw 'Unexpected test workspace'}
$script:confirmDelete=$false
function Confirm-ReceiptRemoval($owner,$message) {return $script:confirmDelete}
Copy-Item -LiteralPath "$work\b.jpg" -Destination "$work\Receipts\linked.jpg"
Copy-Item -LiteralPath "$work\c.png" -Destination "$work\Receipts\pending.png"
$pending=[pscustomobject]@{Id=(Get-FileHash "$work\Receipts\pending.png").Hash;Path="$work\Receipts\pending.png";Pending=$true}
if ((Request-ReceiptRemoval $null $entry) -or !(Test-Path -LiteralPath $entry.Path)) {throw 'Cancel failed'}
$script:confirmDelete=$true
Invoke-Scan -ExportOnly
if (!(Test-Path -LiteralPath $pending.Path) -or !(Test-Path "$work\Receipts\Reviewed\linked.jpg") -or
    !(Test-Path "$work\Receipts\Reviewed\copy.png")) {throw 'Pending or duplicate sorting failed'}
if (!(Request-ReceiptRemoval $null $pending) -or (Test-Path -LiteralPath $pending.Path)) {throw 'Pending delete failed'}
Invoke-Scan -ExportOnly
if ($script:entries.Count -ne 1 -or (Get-ReviewData $entry).total -ne 150) {throw 'Wrong receipt changed'}
$lock=[IO.File]::Open("$work\Receipts\Reviewed\test.png",'Open','Read','Read')
try {
    try {$null=Request-ReceiptRemoval $null $entry;throw 'Lock ignored'} catch {if ($_.Exception.Message -notlike 'Receipt not deleted*'){throw}}
} finally {$lock.Dispose()}
if (@(Get-Photos).Count -ne 3 -or (Get-ReviewData $entry).total -ne 150) {throw 'Failed to roll back deletion'}
if (!(Request-ReceiptRemoval $null $entry)) {throw 'Saved delete failed'}
Invoke-Scan -ExportOnly
if ($script:entries.Count -or @(Get-Photos).Count -or @(Import-Csv "$work\Purchases.csv").Count -or
    (Select-String -Path "$work\Dashboard.html" -SimpleMatch '"total":150')) {throw 'Stale receipt after removal'}
Invoke-Scan
if ($script:entries.Count -or @(Get-ChildItem "$work\Deleted Receipts" -File -Recurse).Count -ne 4) {throw 'Rescan or archive failed'}
$db=[ReceiptDb]::new("$work\tracker.sqlite")
try {
    foreach($tab in 'receipts','items','photo_copies'){if ($db.Run("SELECT count(*) FROM $tab") -ne '0'){throw "Rows left in $tab"}}
} finally {$db.Dispose()}
'Receipt removal checks passed'

