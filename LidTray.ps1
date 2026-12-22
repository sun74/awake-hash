# Awake# — tray app for lid-close on battery (NOT PowerToys Awake)
# Left-click: toggle Do nothing <-> Hibernate
# Right-click: menu (incl. start with Windows)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'LidToggle.Lib.ps1')

$mutex = New-Object System.Threading.Mutex($false, 'Local\AwakeHash_LidTray')
if (-not $mutex.WaitOne(0, $false)) { exit 0 }

function New-LidIcon {
    param([Parameter(Mandatory)][bool]$DoNothing, [int]$Size = 32)
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $bodyBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 55, 65, 81))
    $g.FillRectangle($bodyBrush, 4, 18, 24, 10)
    $bodyBrush.Dispose()

    if ($DoNothing) {
        $screen = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 16, 185, 129))
        $g.FillRectangle($screen, 6, 6, 20, 13)
        $screen.Dispose()
        $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 5, 150, 105), 2)
        $g.DrawLine($pen, 8, 26, 24, 26)
        $pen.Dispose()
    } else {
        $lid = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 99, 102, 241))
        $g.FillRectangle($lid, 6, 10, 20, 9)
        $lid.Dispose()
        $font = New-Object System.Drawing.Font 'Segoe UI', 7, ([System.Drawing.FontStyle]::Bold)
        $g.DrawString('Z', $font, [System.Drawing.Brushes]::White, 11, 9)
        $font.Dispose()
    }

    $g.Dispose()
    $icon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
    return @{ Icon = $icon; Bitmap = $bmp }
}

$form = New-Object System.Windows.Forms.Form
$form.ShowInTaskbar = $false
$form.WindowState = 'Minimized'
$form.FormBorderStyle = 'FixedToolWindow'
$form.Opacity = 0
$form.Visible = $false

$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itemNothing = New-Object System.Windows.Forms.ToolStripMenuItem 'Καμία ενέργεια (κλείσιμο καπακιού)'
$itemHibernate = New-Object System.Windows.Forms.ToolStripMenuItem 'Αδρανοποίηση (κλείσιμο καπακιού)'
$sep1 = New-Object System.Windows.Forms.ToolStripSeparator
$itemStartup = New-Object System.Windows.Forms.ToolStripMenuItem 'Έναρξη με τα Windows'
$itemRefresh = New-Object System.Windows.Forms.ToolStripMenuItem 'Ανανέωση κατάστασης'
$itemUpdateCheck = New-Object System.Windows.Forms.ToolStripMenuItem 'Έλεγχος για ενημέρωση'
$itemNewVersion = New-Object System.Windows.Forms.ToolStripMenuItem 'Νέα έκδοση'
$itemNewVersion.Visible = $false
$sep2 = New-Object System.Windows.Forms.ToolStripSeparator
$itemExit = New-Object System.Windows.Forms.ToolStripMenuItem 'Έξοδος'
[void]$menu.Items.Add($itemNothing)
[void]$menu.Items.Add($itemHibernate)
[void]$menu.Items.Add($sep1)
[void]$menu.Items.Add($itemStartup)
[void]$menu.Items.Add($itemRefresh)
[void]$menu.Items.Add($itemUpdateCheck)
[void]$menu.Items.Add($itemNewVersion)
[void]$menu.Items.Add($sep2)
[void]$menu.Items.Add($itemExit)
$notify.ContextMenuStrip = $menu

$script:iconHold = $null

function Update-LidTrayUi {
    param([switch]$Balloon)
    $action = Get-LidBatteryAction
    $doNothing = ($action -eq 0)
    $label = Get-LidActionLabel -Action $action
    $tip = "Awake#: $label"
    if ($tip.Length -gt 63) { $tip = $tip.Substring(0, 63) }
    $notify.Text = $tip

    $itemNothing.Checked = $doNothing
    $itemHibernate.Checked = (-not $doNothing -and $action -eq 2)
    $itemStartup.Checked = Test-AwakeHashStartsWithWindows

    if ($script:iconHold -ne $null) {
        try { $script:iconHold.Icon.Dispose() } catch {}
        try { $script:iconHold.Bitmap.Dispose() } catch {}
    }
    $script:iconHold = New-LidIcon -DoNothing:$doNothing
    $notify.Icon = $script:iconHold.Icon

    if ($Balloon) {
        $notify.BalloonTipTitle = 'Awake#'
        $notify.BalloonTipText = "Καπάκι (μπαταρία): $label"
        $notify.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
        $notify.ShowBalloonTip(1800)
    }
}

function Set-AndRefresh {
    param([int]$Action, [switch]$Balloon)
    Set-LidBatteryAction -Action $Action
    Update-LidTrayUi -Balloon:$Balloon
}

function Toggle-Lid {
    $cur = Get-LidBatteryAction
    if ($cur -eq 0) { Set-AndRefresh -Action 2 -Balloon } else { Set-AndRefresh -Action 0 -Balloon }
}

$itemNothing.Add_Click({ Set-AndRefresh -Action 0 -Balloon })
$itemHibernate.Add_Click({ Set-AndRefresh -Action 2 -Balloon })
$itemStartup.Add_Click({
    $newState = -not (Test-AwakeHashStartsWithWindows)
    Set-AwakeHashStartsWithWindows -Enabled:$newState
    $itemStartup.Checked = $newState
    $notify.BalloonTipTitle = 'Awake#'
    if ($newState) {
        $notify.BalloonTipText = 'Έναρξη με τα Windows: ενεργό'
    } else {
        $notify.BalloonTipText = 'Έναρξη με τα Windows: ανενεργό'
    }
    $notify.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
    $notify.ShowBalloonTip(1600)
})
$itemRefresh.Add_Click({ Update-LidTrayUi })
$itemUpdateCheck.Add_Click({
    # If a check is already in flight, keep the flag so its result is reported as manual.
    $script:updateManual = $true
    Start-AwakeHashUpdateCheck
})
$itemNewVersion.Add_Click({
    $url = Get-AwakeHashReleasesPage
    if ($script:updateLatest -and $script:updateLatest.Url) { $url = $script:updateLatest.Url }
    Start-Process $url
})
$itemExit.Add_Click({
    $notify.Visible = $false
    $notify.Dispose()
    [System.Windows.Forms.Application]::Exit()
})

# --- Update check (async via WebClient, never blocks the UI) ---
$script:updateSources = Get-AwakeHashUpdateSources
$script:updateIndex = 0
$script:updateBusy = $false
$script:updateManual = $false
$script:updateLatest = $null

function Show-LidTrayBalloon {
    param(
        [string]$Title,
        [string]$Text,
        [System.Windows.Forms.ToolTipIcon]$Icon = [System.Windows.Forms.ToolTipIcon]::Info
    )
    $notify.BalloonTipTitle = $Title
    $notify.BalloonTipText = $Text
    $notify.BalloonTipIcon = $Icon
    $notify.ShowBalloonTip(1800)
}

function Start-AwakeHashUpdateDownload {
    $src = $script:updateSources[$script:updateIndex]
    try {
        $script:wc.DownloadStringAsync([Uri]$src.Url)
    } catch {
        Complete-AwakeHashUpdateCheck
    }
}

function Start-AwakeHashUpdateCheck {
    if ($script:updateBusy) { return }
    Initialize-AwakeHashTls
    $script:updateBusy = $true
    $script:updateIndex = 0
    Start-AwakeHashUpdateDownload
}

function Complete-AwakeHashUpdateCheck {
    param([hashtable]$Latest)
    $manual = $script:updateManual
    $script:updateManual = $false
    $script:updateBusy = $false

    if (-not $Latest) {
        if ($manual) {
            Show-LidTrayBalloon 'Awake#' 'Δεν ήταν δυνατός ο έλεγχος για ενημέρωση (χωρίς σύνδεση;).' ([System.Windows.Forms.ToolTipIcon]::Warning)
        }
        return
    }

    $script:updateLatest = $Latest
    $cur = Get-AwakeHashVersion
    if ((Compare-AwakeHashVersion -Reference $cur -Difference $Latest.Version) -lt 0) {
        $itemNewVersion.Text = 'Νέα έκδοση v' + $Latest.Version + ' — Λήψη...'
        $itemNewVersion.Visible = $true
        # Balloon once per new version (always on manual check).
        $notified = Get-AwakeHashNotifiedVersion
        if ($manual -or ($notified -ne $Latest.Version)) {
            Show-LidTrayBalloon 'Awake#' ('Νέα έκδοση v' + $Latest.Version + ' — κλικ στο μενού για λήψη.')
            Set-AwakeHashNotifiedVersion -Version $Latest.Version
        }
    } elseif ($manual) {
        Show-LidTrayBalloon 'Awake#' ('Έχεις ήδη την τελευταία έκδοση (v' + $cur + ').')
    }
}

$script:wc = New-Object System.Net.WebClient
$script:wc.Headers['User-Agent'] = 'AwakeHash/' + (Get-AwakeHashVersion) + ' (' + (Get-AwakeHashReleasesPage) + ')'
$script:wc.Proxy = [System.Net.WebRequest]::GetSystemWebProxy()
if ($script:wc.Proxy) {
    $script:wc.Proxy.Credentials = [System.Net.CredentialCache]::DefaultNetworkCredentials
}

$script:wc.add_DownloadStringCompleted({
    param($sender, $e)
    if (-not $e.Cancelled -and -not $e.Error -and $e.Result) {
        $info = ConvertFrom-AwakeHashReleaseText -Text ([string]$e.Result) -Source $script:updateSources[$script:updateIndex].Key
        if ($info) {
            Complete-AwakeHashUpdateCheck -Latest $info
            return
        }
    }
    # This source failed or was unparseable: try the next one, else finish quietly.
    $script:updateIndex++
    if ($script:updateIndex -lt $script:updateSources.Count) {
        Start-AwakeHashUpdateDownload
    } else {
        Complete-AwakeHashUpdateCheck
    }
})

$notify.Add_MouseClick({
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        Toggle-Lid
    }
})

Update-LidTrayUi
Start-AwakeHashUpdateCheck
[System.Windows.Forms.Application]::Run()
