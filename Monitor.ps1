param([switch]$CheckOnly)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.Application]::EnableVisualStyles()
. "$PSScriptRoot\Database.ps1"
. "$PSScriptRoot\Ocr.ps1"
. "$PSScriptRoot\Parse.ps1"
. "$PSScriptRoot\Review.ps1"
. "$PSScriptRoot\Mobile.ps1"
. "$PSScriptRoot\SetupMobile.ps1"

. "$PSScriptRoot\ReceiptFiles.ps1"
function Get-Photos { Get-ReceiptFiles }
function Get-Snapshot {
    (@(Get-Photos | ForEach-Object {"$($_.Name)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)"} | Sort-Object) -join ';')
}
function Get-PhotoList {
    $db=[ReceiptDb]::new("$PSScriptRoot\tracker.sqlite")
    try {
        $seen=@{}
        $script:copyCount=0
        foreach ($file in Get-Photos) {
            $id=(Get-FileHash -LiteralPath $file.FullName).Hash
            if ($seen[$id]) {continue}
            $seen[$id]=$true
            $info=$db.Run("SELECT purchase_date || '    ' || store || ', ' || state || '    $' || printf('%.2f',total_cents/100.0) FROM receipts WHERE sha256='$id'")
            if (!$info -and $db.Run("SELECT 1 FROM photo_copies JOIN receipts ON original=sha256 WHERE photo='$id'")) {
                $script:copyCount++
                continue
            }
            if (!$info) {$info='Needs review'}
            [pscustomobject]@{Id=$id;Path=$file.FullName;Title="$info     $($file.Name)";Pending=($info -eq 'Needs review')}
        }
    } finally {$db.Dispose()}
}

$script:entries=@()
$script:mode='Offline'
$script:status='Starting...'
$script:warning=$false
$script:ready=$false
$script:busy=$false
$script:queue=[Collections.Generic.Queue[string]]::new()

function Update-List {
    $script:entries=@(Get-PhotoList | Sort-Object Pending,Title -Descending)
    $pending=@($script:entries | Where-Object Pending).Count
    $script:warning=$pending -gt 0
    $script:status=if ($pending) {if ($pending -eq 1) {"1 needs review"} else {"$pending need review"}} else {"All caught up"}
    if ($script:copyCount) {$script:status+="   |   Duplicate photos skipped ($script:copyCount)"}
    $script:status+="   |   Checked $(Get-Date -Format 'h:mm:ss tt')"
}
function Send-Dashboard([switch]$WithData) {
    if (!$script:ready -or $CheckOnly) {return}
    $payload=@{kind='tracker';status=$script:status;warning=$script:warning;mode=$script:mode;busy=$script:busy}
    if ($WithData) {
        $payload.files=@(foreach($entry in $script:entries){
            $label=if ($entry.Pending) {
                $fileName=[IO.Path]::GetFileName($entry.Path)
                if ($fileName -match '^Mobile_') {"New phone photo  |  "+$entry.Id.Substring(0,8)}
                else {"Needs review  |  "+$fileName}
            } else {$entry.Title.Substring(0,$entry.Title.Length-[IO.Path]::GetFileName($entry.Path).Length).Trim()}
            @{id=$entry.Id;label=$label;pending=$entry.Pending}
        })
    }
    $json=$payload | ConvertTo-Json -Depth 5 -Compress
    if ($WithData) {
        $records=& "$PSScriptRoot\BuildDashboard.ps1" -DataOnly
        $json=$json.Substring(0,$json.Length-1)+',"rows":'+$records+'}'
    }
    $script:view.CoreWebView2.PostWebMessageAsJson($json)
}
function Invoke-Scan([switch]$ExportOnly) {
    $script:status='Checking receipt images...'
    Send-Dashboard
    try {
        $before=Get-Snapshot
        $messages=@(& "$PSScriptRoot\Import.ps1" -ExportOnly:$ExportOnly 3>&1)
        Update-List
        if (!$ExportOnly) {$script:previous=$before}
        if ($messages -match 'Could not move a photo') {
            $script:status='Could not move a photo to Reviewed. Close the file and click Scan now.'
            $script:warning=$true
        }
        if ($messages -match 'Close Purchases.csv') {
            $script:status='Close Purchases.csv and scan again to refresh the export.'
            $script:warning=$true
        }
        Send-Dashboard -WithData
    } catch {
        $script:status='Scan paused. Check local files and click Scan now.'
        $script:warning=$true
        if ($CheckOnly -or !$script:ready) {throw}
        Send-Dashboard
    }
}
function Test-FolderChange {
    $now=Get-Snapshot
    if ($now -ne $script:previous -and $now -eq $script:candidate) {Invoke-Scan}
    $script:candidate=$now
}
if ($CheckOnly) {
    Invoke-Scan
    $script:status
    foreach ($record in $script:entries) {
        if (!$record.Pending) {Show-Review $record -CheckOnly}
    }
    return
}

function Invoke-DashboardAction($action) {
    switch -Regex ($action) {
        '^ready$' {$script:ready=$true;Send-Dashboard -WithData}
        '^scan$' {Invoke-Scan}
        '^add$' {
            $picker=[Windows.Forms.OpenFileDialog]::new()
            try {
                $picker.Title='Choose a receipt photo'
                $picker.Filter='Receipt photos (*.jpg, *.jpeg, *.png)|*.jpg;*.jpeg;*.png'
                if ($picker.ShowDialog($form) -ne 'OK') {return}
                $file=Get-Item -LiteralPath $picker.FileName
                if ($file.Extension -notin '.jpg','.jpeg','.png') {throw 'Choose a JPEG or PNG photo.'}
                $folders=@(Get-ReceiptFolders)
                if (!$folders.Count) {throw 'Receipts folder is missing.'}
                $hash=(Get-FileHash -LiteralPath $file.FullName).Hash
                if ($hash -notin $script:entries.Id -and $file.DirectoryName -notin $folders) {
                    $target=Join-Path $folders[0] ("Receipt_"+[guid]::NewGuid().ToString("N")+$file.Extension)
                    [IO.File]::Copy($file.FullName,$target,$false)
                }
                Invoke-Scan
            } finally {$picker.Dispose()}
        }
        '^export$' {
            $dlg=[Windows.Forms.SaveFileDialog]::new()
            try {
                $dlg.Filter='CSV file (*.csv)|*.csv'
                $dlg.FileName='Purchases.csv'
                if ($dlg.ShowDialog($form) -eq 'OK' -and $dlg.FileName -ne "$PSScriptRoot\Purchases.csv"){
                    [IO.File]::Copy("$PSScriptRoot\Purchases.csv",$dlg.FileName,$true)
                }
            } finally {$dlg.Dispose()}
        }
        '^edit:([A-F0-9]{64})$' {
            $selected=$Matches[1]
            $entry=$script:entries | Where-Object Id -eq $selected
            if (!$entry -or !(Test-Path -LiteralPath $entry.Path)) {Invoke-Scan;return}
            if (Show-Review $entry) {Invoke-Scan -ExportOnly}
            else {Update-List;Send-Dashboard -WithData}
        }
        '^setup$' {$script:mode='Mobile setup';Send-Dashboard;Show-MobileSetup}
        '^connect$' {$script:mode='Mobile upload';Send-Dashboard;Start-PhoneUpload;Invoke-Scan}
    }
}

function Open-TrackerWindow {
    $root="$PSScriptRoot\WebView"
    $env:PATH="$root;$env:PATH"
    Add-Type -Path "$root\Microsoft.Web.WebView2.Core.dll"
    Add-Type -Path "$root\Microsoft.Web.WebView2.WinForms.dll"
    $form=[Windows.Forms.Form]::new()
    $form.Text='Receipt Tracker'
    $form.StartPosition='CenterScreen'
    $form.MinimumSize=[Drawing.Size]::new(760,550)
    $area=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $form.Size=[Drawing.Size]::new([Math]::Min(1340,$area.Width),[Math]::Min(940,$area.Height))
    $script:view=[Microsoft.Web.WebView2.WinForms.WebView2]::new()
    $props=[Microsoft.Web.WebView2.WinForms.CoreWebView2CreationProperties]::new()
    $props.UserDataFolder=Join-Path $env:LOCALAPPDATA "ReceiptTracker\WebView-$instance"
    $props.AdditionalBrowserArguments='--disable-background-networking --disable-sync'
    $view.CreationProperties=$props
    $view.Dock='Fill'
    $view.AllowExternalDrop=$false
    $form.Controls.Add($view)
    $report=[uri]::new("$PSScriptRoot\Dashboard.html")
    $timer=[Windows.Forms.Timer]::new()
    $timer.Interval=250
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $view.add_CoreWebView2InitializationCompleted({
        param($sender,$eventArgs)
        try {
            if (!$eventArgs.IsSuccess) {throw $eventArgs.InitializationException}
            $browser=$sender.CoreWebView2
            $browser.Settings.AreDevToolsEnabled=$false
            $browser.Settings.AreHostObjectsAllowed=$false
            $browser.Settings.AreDefaultContextMenusEnabled=$false
            $browser.Settings.IsStatusBarEnabled=$false
            $browser.add_NewWindowRequested({param($s,$e) $e.Handled=$true})
            $browser.add_NavigationStarting({
                param($s,$e)
                if ($e.Uri -cne $report.AbsoluteUri) {$e.Cancel=$true;return}
                $script:ready=$false
            })
            # Queue UI actions outside WebView callbacks so modal editors do not block the browser.
            $browser.add_WebMessageReceived({
                param($s,$e)
                if ($e.Source -cne $report.AbsoluteUri) {return}
                $action=$e.TryGetWebMessageAsString()
                if ($action -cmatch '^(ready|add|scan|connect|setup|export|edit:[A-F0-9]{64})$') {
                    $script:queue.Enqueue($action)
                }
            })
            $browser.Navigate($report.AbsoluteUri)
        } catch {$script:failure=$_.Exception.Message;$form.Close()}
    })
    $timer.add_Tick({
        if ($script:busy) {return}
        $script:busy=$true
        $notify=$false
        try {
            if ($script:queue.Count) {
                $notify=$true
                Invoke-DashboardAction $script:queue.Dequeue()
            } elseif ($script:ready -and $wake.WaitOne(0)) {
                $notify=$true
                if ($form.WindowState -eq 'Minimized') {$form.WindowState='Normal'}
                $form.Activate()
                $form.BringToFront()
                Invoke-Scan
            } elseif ($script:ready -and $watch.ElapsedMilliseconds -ge 3000) {
                $watch.Restart()
                $beforePoll=$script:status
                Test-FolderChange
                $notify=($beforePoll -ne $script:status)
            }
        } catch {
            $script:warning=$true
            $script:status=$_.Exception.Message
            $notify=$true
        } finally {
            $script:mode='Offline'
            $script:busy=$false
            if ($notify -and !$form.IsDisposed) {Send-Dashboard}
        }
    })
    $form.add_Shown({
        try {
            Invoke-Scan
            $null=$view.EnsureCoreWebView2Async($null)
            $timer.Start()
        } catch {$script:failure=$_.Exception.Message;$form.Close()}
    })
    try {
        [Windows.Forms.Application]::Run($form)
        if ($script:failure) {throw $script:failure}
    } finally {$timer.Dispose();$view.Dispose();$form.Dispose()}
}

# The first process owns this auto-reset event. Later launches only signal it.
$hash=[Security.Cryptography.SHA256]::Create()
try {$instance=[BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($PSScriptRoot.ToUpperInvariant()))).Replace('-','').Substring(0,20)}
finally {$hash.Dispose()}
$first=$false
$wake=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,"Local\ReceiptTracker-$instance",[ref]$first)
try {
    if (!$first) {[void]$wake.Set();return}
    Open-TrackerWindow
} catch {
    [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Receipt Tracker could not start')
    exit 1
} finally {$wake.Dispose()}




