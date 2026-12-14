. "$PSScriptRoot\ReceiptFiles.ps1"
function Get-CopyOriginal($db,$id) {
    if ($id -notmatch '^[A-F0-9]{64}$') {throw 'Invalid receipt ID.'}
    if ($db.Run("SELECT 1 FROM sqlite_master WHERE type='table' AND name='photo_copies'")) {
        return $db.Run("SELECT original FROM photo_copies JOIN receipts ON original=sha256 WHERE photo='$id'")
    }
}

function Get-ReviewData($entry) {
    $id=$entry.Id
    $db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
    try {
        $original=Get-CopyOriginal $db $id
        if ($original) {$id=$original}
        $record=$db.Run("SELECT json_object('shop',store || ', ' || state,'date',purchase_date,'tax',tax_cents,'total',total_cents) FROM receipts WHERE sha256='$id'")
        if ($record) {
            $details=$record | ConvertFrom-Json
            $lines=$db.Run("SELECT json_group_array(json_object('item',item,'quantity',quantity,'unit',unit,'unitCents',unit_cents,'discountCents',discount_cents)) FROM (SELECT * FROM items WHERE receipt_id='$id' ORDER BY line)")
            return @{isCopy=[bool]$original;shop=$details.shop;date=$details.date;tax=$details.tax;total=$details.total;rows=@($lines | ConvertFrom-Json | ForEach-Object {$_})}
        }
    } finally {$db.Dispose()}
    $catalog=@{}
    Import-Csv "$PSScriptRoot\review\items.csv" | ForEach-Object {$catalog[$_.item]=$_.item}
    try { Convert-Receipt @(Read-ReceiptLines $entry.Path -Enhanced) $catalog $id -Draft }
    catch {throw 'Could not read the photo. Check the image file and retry.'}
}
function ConvertTo-Cents([string]$value) {
    $value=$value.Trim()
    if ($value -notmatch '^(?:\d{1,6}(?:\.\d{1,2})?|\.\d{1,2})$') {throw 'Enter dollars and cents, for example 2.59.'}
    [int]([decimal]$value*100)
}
function Format-Dollars($cents) {
    if ($null -eq $cents) {return ''}
    if ($null -ne $cents) { ([decimal]$cents/100).ToString('0.00',[cultureinfo]::InvariantCulture) }
}
function Get-LineValues($q,$priceText,$discountText,$name) {
    if ([string]::IsNullOrWhiteSpace($priceText)){throw "Enter the missing unit price for $name."}
    if ($q -notmatch '^(?:\d{1,4}(?:\.\d{1,3})?|\.\d{1,3})$' -or [decimal]$q -le 0) {throw "Check quantity for $name."}
    $price=ConvertTo-Cents $priceText
    $discount=if ($discountText) {ConvertTo-Cents $discountText} else {0}
    $amount=[math]::Round(([decimal]$q*$price),0,[MidpointRounding]::AwayFromZero)-$discount
    if ($price -eq 0 -or $amount -lt 0) {throw "Check price or discount for $name."}
    return @{price=$price;discount=$discount;amount=$amount}
}
function Read-GridItems($grid) {
    [void]$grid.EndEdit()
    foreach ($row in $grid.Rows) {
        if ($row.IsNewRow) {continue}
        $name=([string]$row.Cells[0].Value).Trim()
        if ($name -notmatch '^[a-zA-Z0-9 ]{1,90}$') {throw 'Use letters, numbers and spaces in each product name.'}
        $q=[string]$row.Cells[1].Value
        $unit=$row.Cells[2].Value
        if ($unit -notin 'each','lb','unspecified') {throw "Select a unit for $name."}
        $line=Get-LineValues $q $row.Cells[3].Value $row.Cells[4].Value $name
        [pscustomobject]@{item=$name;quantity=$q;unit=$unit;unitCents=$line.price;discountCents=$line.discount;netCents=$line.amount}
    }
}
function Save-Correction($entry,$date,$tax,$total,$rows,$shop='Cub, MN') {
    $id=$entry.Id
    if ((Get-FileHash -LiteralPath $entry.Path).Hash -ne $id) {throw 'Image changed. Scan again before editing.'}
    try { $null=[datetime]::ParseExact($date,'yyyy-MM-dd',[cultureinfo]::InvariantCulture) }
    catch {throw 'Enter the purchase date as YYYY-MM-DD.'}
    $sub=($rows | Measure-Object netCents -Sum).Sum
    if (!$rows.Count -or $sub+$tax -ne $total) {
        $difference=$total-$sub-$tax
        $direction=if ($difference -gt 0) {'short of'} else {'over'}
        throw ('Items plus tax are $' + (Format-Dollars ($sub+$tax)) + ', $' + (Format-Dollars ([math]::Abs($difference))) + " $direction the printed total. Check missing items, prices and tax.")
    }
    if($shop -notin 'Cub, MN','Walmart, CO','Target, MN'){throw 'Confirm the store and state first.'}
    $store,$state=$shop -split ', '
    $receipt=@{sha256=$id;date=$date;store=$store;state=$state;subtotalCents=$sub;taxCents=$tax;totalCents=$total}
    $db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
    try {
        $db.Run('PRAGMA foreign_keys=ON')
        $db.Run('BEGIN IMMEDIATE')
        if (Get-CopyOriginal $db $id) {throw 'Already counted. Edit the original receipt on the dashboard.'}
        $db.Run("DELETE FROM receipts WHERE sha256='$id'")
        Save-Receipt $db $receipt $rows 'manual'
        $db.Run('COMMIT')
    } finally { $db.Dispose() } # Closing an uncommitted connection rolls back a failed edit.
}
function New-Control($parent,$kind,$label,$x,$y,$width,$height) {
    $control=New-Object "System.Windows.Forms.$kind"
    $control.SetBounds($x,$y,$width,$height)
    if ($label) {$control.Text=$label}
    $parent.Controls.Add($control)
    return $control
}
function New-ItemGrid($parent) {
    $grid=New-Control $parent DataGridView '' 10 136 550 412
    $grid.Anchor='Top,Bottom,Left,Right'
    $grid.BackgroundColor='White'
    $grid.AutoSizeColumnsMode='Fill'
    $grid.RowHeadersWidth=32
    $grid.AllowUserToOrderColumns=$false
    $grid.RowTemplate.Height=27
    $grid.MultiSelect=$false
    [void]$grid.Columns.Add('product','Item')
    [void]$grid.Columns.Add('qty','Qty')
    $unit=[Windows.Forms.DataGridViewComboBoxColumn]::new()
    $unit.HeaderText='Unit'
    $unit.Items.AddRange([object[]]@('each','lb','unspecified'))
    [void]$grid.Columns.Add($unit)
    [void]$grid.Columns.Add('price','Price ($)')
    [void]$grid.Columns.Add('discount','Discount ($)')
    [void]$grid.Columns.Add('lineTotal','Total ($)')
    $grid.Columns[5].ReadOnly=$true
    $grid.Columns[5].DefaultCellStyle.Alignment='MiddleRight'
    $grid.Columns[5].DefaultCellStyle.ForeColor=[Drawing.Color]::FromArgb(0,100,78)
    $grid.Columns[5].ToolTipText='Quantity x unit price, less the line discount, before tax'
    $grid.Columns[4].HeaderText='Discount'
    $grid.Columns[4].ToolTipText='Discount in dollars for the entire line'
    $widths=166,55,73,68,71,70
    for ($i=0;$i -lt 6;$i++) {$grid.Columns[$i].FillWeight=$widths[$i]}
    $grid.add_CellFormatting({param($sender,$e)
        if ($e.ColumnIndex -ne 5 -or $e.RowIndex -lt 0) {return}
        $e.Value=''
        $e.FormattingApplied=$true
        $row=$sender.Rows[$e.RowIndex]
        if ($row.IsNewRow) {return}
        $values=@($row.Cells[1].Value,$row.Cells[3].Value,$row.Cells[4].Value)
        if ($sender.IsCurrentCellInEditMode -and $sender.CurrentCell.RowIndex -eq $e.RowIndex -and $sender.EditingControl) {
            $index=[array]::IndexOf([int[]](1,3,4),[int]$sender.CurrentCell.ColumnIndex)
            if ($index -ge 0) {$values[$index]=$sender.EditingControl.Text}
        }
        try {
            $line=Get-LineValues $values[0] $values[1] $values[2] 'this item'
            $e.Value=Format-Dollars $line.amount
        } catch { $e.Value='' }
    })
    $grid.add_CellValueChanged({param($sender,$e)
        if ($e.RowIndex -ge 0 -and $e.ColumnIndex -in 1,3,4) {$sender.InvalidateCell(5,$e.RowIndex)}
    })
    $grid.add_EditingControlShowing({param($sender,$e)
        if ($e.Control -is [Windows.Forms.DataGridViewTextBoxEditingControl] -and !$e.Control.Tag) {
            $e.Control.Tag='linePreview'
            $e.Control.add_TextChanged({param($box,$eventArgs)
                $table=$box.EditingControlDataGridView
                if ($table -and $table.CurrentCell -and $table.CurrentCell.ColumnIndex -in 1,3,4) {
                    $table.InvalidateCell(5,$table.CurrentCell.RowIndex)
                }
            })
        }
    })
    $grid.add_CellEndEdit({param($sender,$e)
        if ($e.RowIndex -ge 0 -and $e.RowIndex -lt $sender.Rows.Count) {$sender.InvalidateCell(5,$e.RowIndex)}
    })
    foreach ($col in $grid.Columns) {$col.SortMode='NotSortable'}
    $grid.add_DefaultValuesNeeded({param($sender,$e)
        $e.Row.Cells[1].Value='1'
        $e.Row.Cells[2].Value='each'
        $e.Row.Cells[4].Value='0.00'
    })
    return $grid
}
function Add-ReviewRow($grid,$item) {
    # Binding an object array containing AutomationNull to Rows.Add can crash
    # Windows PowerShell. Create the row first, then set typed cell values.
    $row=$grid.Rows[$grid.Rows.Add()]
    $row.Cells[0].Value=[string]$item.item
    $row.Cells[1].Value=[string]$item.quantity
    $row.Cells[2].Value=[string]$item.unit
    $row.Cells[3].Value=[string](Format-Dollars $item.unitCents)
    $row.Cells[4].Value=[string](Format-Dollars $item.discountCents)
    if ($item.check -or !$item.unitCents) {
        $row.DefaultCellStyle.BackColor=[Drawing.Color]::LemonChiffon
    }
}

function Start-ItemEdit($table,[switch]$Add) {
    if ($table.ReadOnly -or !$table.EndEdit()) {return}
    $index=if ($Add) {$table.NewRowIndex} elseif ($table.CurrentRow) {$table.CurrentRow.Index} else {-1}
    if ($index -lt 0) {return}
    $table.CurrentCell=$table.Rows[$index].Cells[0]
    [void]$table.Focus()
    if ($table.BeginEdit($true) -and $table.EditingControl) {$table.EditingControl.SelectAll()}
}
function Remove-ItemRow($table) {
    if ($table.ReadOnly -or !$table.CurrentRow -or $table.CurrentRow.IsNewRow) {return}
    $row=$table.CurrentRow
    if ($table.EndEdit() -and $row.Index -ge 0 -and !$row.IsNewRow) {$table.Rows.RemoveAt($row.Index)}
}
function Add-ItemButtons($panel,$table,$summary) {
    $rename=New-Control $panel Button 'Edit item' 10 99 105 31
    $add=New-Control $panel Button 'Add item' 123 99 100 31
    $remove=New-Control $panel Button 'Delete row' 231 99 110 31
    $remove.ForeColor=[Drawing.Color]::DarkRed
    $null=New-Control $panel Label 'Select any cell in the row.' 352 105 205 25
    $rename.Tag=$table
    $add.Tag=$table
    $remove.Tag=$table
    $rename.add_Click({param($button,$eventArgs) Start-ItemEdit $button.Tag})
    $add.add_Click({param($button,$eventArgs) Start-ItemEdit $button.Tag -Add})
    $remove.add_Click({param($button,$eventArgs) Remove-ItemRow $button.Tag})
    $table.Tag=$summary
    $updateCount={param($sender,$eventArgs)
        if ($sender.IsDisposed -or $sender.Disposing -or !$sender.Tag) {return}
        $n=$sender.Rows.Count
        if ($sender.NewRowIndex -ge 0) {$n--}
        $sender.Tag.Text="$n lines. Check highlighted rows and totals."
    }
    $table.add_RowsAdded($updateCount)
    $table.add_RowsRemoved($updateCount)
}

function Request-ReceiptRemoval($owner,$entry) {
    $id=$entry.Id
    if ($id -notmatch '^[A-F0-9]{64}$') {throw 'Invalid receipt ID.'}
    $folders=@(Get-ReceiptFolders)
    if ([IO.Path]::GetDirectoryName($entry.Path) -notin $folders -or (Get-FileHash -LiteralPath $entry.Path).Hash -ne $id) {
        throw 'Photo changed. Close the editor and scan again.'
    }
    $db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
    $moved=@()
    try {
        if (Get-CopyOriginal $db $id) {throw 'This photo is a copy. Open the original receipt.'}
        $saved=$db.Run("SELECT purchase_date || '  ' || store || ', ' || state || '  $' || printf('%.2f',total_cents/100.0) FROM receipts WHERE sha256='$id'")
        $copies=$db.Run("SELECT group_concat(photo,',') FROM photo_copies WHERE original='$id'")
        $ids=@($id)+@($copies -split ',')
        $photos=@(foreach ($f in Get-ReceiptFiles) {
            if ($f.Extension -notin '.jpeg','.jpg','.png') {continue}
            $hash=(Get-FileHash -LiteralPath $f.FullName).Hash
            if ($hash -in $ids) {[pscustomobject]@{Path=$f.FullName;Name=$f.Name;Hash=$hash}}
        })
        if ($entry.Path -notin $photos.Path) {throw 'Photo changed. Close the editor and scan again.'}
        $subject=if ($saved) {"$saved. Remove all items and this purchase from spending totals?"} else {'Remove this unsaved receipt from the review queue?'}
        $message=$subject+[Environment]::NewLine+[IO.Path]::GetFileName($entry.Path)+[Environment]::NewLine+[Environment]::NewLine+
            "Move $($photos.Count) photo(s), including any linked copies, to Deleted Receipts. Unsaved edits will be lost."
        if (!(Confirm-ReceiptRemoval $owner $message)) {return $false}
        $archive=Join-Path $PSScriptRoot 'Deleted Receipts'
        $group=Join-Path $archive $id
        foreach ($dir in $archive,$group) {
            if ([IO.Directory]::CreateDirectory($dir).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Choose a regular local folder for Deleted Receipts.'}
        }
        $destination=Join-Path $group ([guid]::NewGuid().ToString('N'))
        $null=[IO.Directory]::CreateDirectory($destination)
        $db.Run('PRAGMA foreign_keys=ON')
        $db.Run('BEGIN IMMEDIATE')
        try {
            foreach ($photo in $photos) {
                if ((Get-FileHash -LiteralPath $photo.Path).Hash -ne $photo.Hash) {throw 'Photo changed.'}
                $target=Join-Path $destination $photo.Name
                if (Test-Path -LiteralPath $target) {$photo.Name=[guid]::NewGuid().ToString('N')+[IO.Path]::GetExtension($photo.Name);$target=Join-Path $destination $photo.Name}
                Move-Item -LiteralPath $photo.Path -Destination $target -ErrorAction Stop
                $moved+=$photo
            }
            $db.Run("DELETE FROM photo_copies WHERE original='$id' OR photo='$id'")
            $db.Run("DELETE FROM receipts WHERE sha256='$id'")
            $db.Run('COMMIT')
        } catch {
            $db.Run('ROLLBACK')
            $failed=$false
            foreach ($photo in $moved) {
                try {Move-Item -LiteralPath (Join-Path $destination $photo.Name) -Destination $photo.Path -ErrorAction Stop}
                catch {$failed=$true}
            }
            if ($failed) {throw 'Delete failed. Check Deleted Receipts for photos that could not be restored.'}
            throw 'Receipt not deleted. Close other programs using the photo and try again.'
        }
        return $true
    } finally {$db.Dispose()}
}
function Confirm-ReceiptRemoval($owner,$message) {
    return ([Windows.Forms.MessageBox]::Show($owner,$message,'Delete receipt?','YesNo','Warning','Button2') -eq 'Yes')
}

function Show-Review($entry,[switch]$CheckOnly) {
    $draft=Get-ReviewData $entry
    $dialog=[Windows.Forms.Form]::new()
    $dialog.Text='Receipt Tracker | Review receipt'
    $dialog.Font=[Drawing.Font]::new('Segoe UI',10)
    $dialog.ClientSize=[Drawing.Size]::new(1090,640)
    $dialog.MinimumSize=[Drawing.Size]::new(1040,540)
    $dialog.StartPosition='CenterScreen'
    $panel=New-Control $dialog Panel '' 0 0 510 640
    $panel.AutoScroll=$true
    $panel.Anchor='Top,Bottom,Left'
    $edit=New-Control $dialog Panel '' 510 0 570 640
    $edit.Anchor='Top,Bottom,Left,Right'
    # Release the photo file while the editor displays a private bitmap.
    $sourceImage=[Drawing.Bitmap]::FromFile($entry.Path)
    try {$image=[Drawing.Bitmap]::new($sourceImage)} finally {$sourceImage.Dispose()}
    try {
        if ($image.Width -gt $image.Height) {$image.RotateFlip(1)}
        $photo=New-Control $panel PictureBox '' 0 0 490 ([int](490*$image.Height/$image.Width))
        $photo.Image=$image
        $photo.SizeMode='StretchImage'
        $storeBox=New-Control $edit ComboBox '' 10 7 160 28
        $storeBox.DropDownStyle='DropDownList'
        $storeBox.Items.AddRange([object[]]@('Cub, MN','Walmart, CO','Target, MN'))
        if ($draft.shop) {$storeBox.SelectedItem=$draft.shop}
        $summary=New-Control $edit Label "$($draft.rows.Count) lines. Check highlighted rows and totals." 182 10 380 25
        $null=New-Control $edit Label 'Date (YYYY-MM-DD)' 10 42 165 25
        $null=New-Control $edit Label 'Tax ($)' 184 42 110 25
        $null=New-Control $edit Label 'Printed total ($)' 320 42 145 25
        $dateBox=New-Control $edit TextBox $draft.date 10 68 146 28
        $taxBox=New-Control $edit TextBox (Format-Dollars $draft.tax) 184 68 105 28
        $totalBox=New-Control $edit TextBox (Format-Dollars $draft.total) 320 68 124 28
        $grid=New-ItemGrid $edit
        foreach ($r in $draft.rows) {Add-ReviewRow $grid $r}
        if (!$draft.isCopy) {Add-ItemButtons $edit $grid $summary}
        $feedback=New-Control $edit Label '' 10 551 550 36
        $feedback.Anchor='Left,Bottom,Right'
        $feedback.ForeColor='DarkRed'
        if ($null -eq $draft.total) {$feedback.Text='Check the original and enter the printed total.'}
        elseif (@($draft.rows | Where-Object check).Count) {$feedback.Text='Yellow rows need verification. Fill any blank prices before saving.'}
        $zoom=New-Control $edit Button 'Zoom photo' 10 594 115 35
        $zoom.Anchor='Left,Bottom'
        $zoom.add_Click({
            $photo.Width=if ($photo.Width -eq 490) {1450} else {490}
            $photo.Height=[int]($photo.Width*$image.Height/$image.Width)
        })
        $rotate=New-Control $edit Button 'Rotate' 130 594 85 35
        $rotate.Anchor='Left,Bottom'
        $rotate.add_Click({$image.RotateFlip(1);$photo.Height=[int]($photo.Width*$image.Height/$image.Width);$photo.Refresh()})
        if (!$draft.isCopy) {
            $deleteReceipt=New-Control $edit Button 'Delete receipt' 220 594 137 35
            $deleteReceipt.Anchor='Left,Bottom'
            $deleteReceipt.ForeColor=[Drawing.Color]::DarkRed
            $deleteReceipt.CausesValidation=$false
            $deleteReceipt.add_Click({
                try {
                    if (Request-ReceiptRemoval $dialog $entry) {$dialog.DialogResult='OK'}
                } catch {$feedback.Text=$_.Exception.Message}
            })
        }
        $save=New-Control $edit Button 'Save receipt' 427 594 131 35
        $save.Anchor='Right,Bottom'
        $save.add_Click({
            try {
                $edited=@(Read-GridItems $grid)
                Save-Correction $entry $dateBox.Text (ConvertTo-Cents $taxBox.Text) (ConvertTo-Cents $totalBox.Text) $edited $storeBox.Text
                $dialog.DialogResult='OK'
            } catch {$feedback.Text=$_.Exception.Message}
        })
        if ($draft.isCopy) {
            $summary.Text="Already counted. $($draft.rows.Count) saved lines."
            $grid.ReadOnly=$true
            $grid.AllowUserToAddRows=$false
            $grid.AllowUserToDeleteRows=$false
            $storeBox.Enabled=$false
            foreach ($box in $dateBox,$taxBox,$totalBox) {$box.ReadOnly=$true}
            $save.Visible=$false
            $close=New-Control $edit Button 'Close' 427 594 131 35
            $close.Anchor='Right,Bottom'
            $close.DialogResult='Cancel'
            $feedback.ForeColor='DarkGreen'
            $feedback.Text='This is a duplicate photo. To make changes, edit the original on the dashboard.'
        }
        if ($CheckOnly) {
            $checkRows=@(Read-GridItems $grid)
            if (($checkRows | Measure-Object netCents -Sum).Sum + (ConvertTo-Cents $taxBox.Text) -ne (ConvertTo-Cents $totalBox.Text)) {
                throw 'The editor did not reproduce the saved total.'
            }
            return $checkRows.Count
        }
        return ($dialog.ShowDialog() -eq 'OK')
    } finally {$dialog.Dispose();$image.Dispose()}
}






