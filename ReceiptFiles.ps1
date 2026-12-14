# Only the inbox and its direct Reviewed subfolder belong to the tracker.
function Get-ReceiptFolders {
    $inbox=Join-Path $PSScriptRoot 'Receipts'
    $reviewed=Join-Path $inbox 'Reviewed'
    foreach ($dir in $inbox,$reviewed) {
        if (Test-Path -LiteralPath $dir) {
            $item=Get-Item -LiteralPath $dir -Force
            if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Receipts and Reviewed must be regular local folders.'
            }
            $item.FullName
        }
    }
}
function Get-ReceiptFiles {
    foreach ($directory in Get-ReceiptFolders) {
        Get-ChildItem -LiteralPath $directory -File | Where-Object {
            $_.Extension -in '.jpg','.jpeg','.png' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
        } | Sort-Object Name
    }
}
function Move-ReviewedPhotos($db) {
    $dirs=@(Get-ReceiptFolders)
    if (!$dirs.Count) {throw 'Receipts folder is missing.'}
    $inbox=$dirs[0]
    $reviewed=Join-Path $inbox 'Reviewed'
    if ($dirs.Count -eq 1) {
        $null=New-Item -Path $reviewed -ItemType Directory
        $dirs=@(Get-ReceiptFolders)
    }
    if ($dirs.Count -ne 2 -or $dirs[1] -ne $reviewed) {throw 'Check the Reviewed folder.'}
    $known=@{}
    $saved=$db.Run("SELECT group_concat(id,',') FROM (SELECT sha256 id FROM receipts UNION SELECT photo FROM photo_copies JOIN receipts ON original=sha256)")
    if (!$saved) {return}
    foreach ($id in $saved.Split(',')) {$known[$id]=$true}
    foreach ($f in Get-ChildItem -LiteralPath $inbox -File) {
        if ($f.Extension -notin '.jpg','.jpeg','.png' -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)) {continue}
        try {
            $hash=(Get-FileHash -LiteralPath $f.FullName -ErrorAction Stop).Hash
            if (!$known[$hash]) {continue}
            $target=Join-Path $reviewed $f.Name
            if (Test-Path -LiteralPath $target) {
                $target=Join-Path $reviewed ([guid]::NewGuid().ToString('N')+$f.Extension)
            }
            if ($f.DirectoryName -ne $inbox -or [IO.Path]::GetDirectoryName($target) -ne $reviewed) {throw 'Unexpected photo path.'}
            Move-Item -LiteralPath $f.FullName -Destination $target -ErrorAction Stop
        } catch {Write-Warning 'Could not move a photo to Reviewed. Close the file and click Scan now.'}
    }
}
