# Awake# — tray app for lid-close on battery (NOT PowerToys Awake)
# Left-click: toggle Do nothing <-> Hibernate
# Right-click: menu (incl. start with Windows)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Lid switch watcher: receives WM_POWERBROADCAST / GUID_LID_SWITCH_STATE_CHANGE (0 = closed, 1 = open).
if (-not ('LidSwitchWatcher' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class LidSwitchWatcher : NativeWindow, IDisposable
{
    public event EventHandler<int> LidStateChanged;

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr RegisterPowerSettingNotification(IntPtr hRecipient, ref Guid PowerSettingGuid, int Flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterPowerSettingNotification(IntPtr handle);

    private static readonly Guid LidSwitchStateChange = new Guid("98a7f580-01f7-48ab-9112-361b6ad06d6d");
    private const int DEVICE_NOTIFY_WINDOW_HANDLE = 0;
    private const int WM_POWERBROADCAST = 0x0218;
    private const int PBT_POWERSETTINGCHANGE = 0x8013;

    private IntPtr _notify = IntPtr.Zero;

    public bool Attach(Form form)
    {
        AssignHandle(form.Handle);
        Guid g = LidSwitchStateChange;
        _notify = RegisterPowerSettingNotification(this.Handle, ref g, DEVICE_NOTIFY_WINDOW_HANDLE);
        return _notify != IntPtr.Zero;
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_POWERBROADCAST && (int)m.WParam == PBT_POWERSETTINGCHANGE)
        {
            IntPtr p = m.LParam;
            Guid setting = (Guid)Marshal.PtrToStructure(p, typeof(Guid));
            if (setting == LidSwitchStateChange)
            {
                int dataLength = Marshal.ReadInt32(p, 16);
                if (dataLength >= 4)
                {
                    int state = Marshal.ReadInt32(p, 20); // 0 = lid closed, 1 = lid open
                    var handler = LidStateChanged;
                    if (handler != null) { handler(this, state); }
                }
            }
        }
        base.WndProc(ref m);
    }

    public void Dispose()
    {
        if (_notify != IntPtr.Zero)
        {
            UnregisterPowerSettingNotification(_notify);
            _notify = IntPtr.Zero;
        }
        ReleaseHandle();
    }
}
'@ -ReferencedAssemblies 'System.Windows.Forms', 'System'
}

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
$itemShutdown = New-Object System.Windows.Forms.ToolStripMenuItem 'Τερματισμός (κλείσιμο καπακιού)'
$sep1 = New-Object System.Windows.Forms.ToolStripSeparator
$itemStartup = New-Object System.Windows.Forms.ToolStripMenuItem 'Έναρξη με τα Windows'
$itemRefresh = New-Object System.Windows.Forms.ToolStripMenuItem 'Ανανέωση κατάστασης'
$itemSettings = New-Object System.Windows.Forms.ToolStripMenuItem 'Ρυθμίσεις...'
$itemUpdateCheck = New-Object System.Windows.Forms.ToolStripMenuItem 'Έλεγχος για ενημέρωση'
$itemNewVersion = New-Object System.Windows.Forms.ToolStripMenuItem 'Νέα έκδοση'
$itemNewVersion.Visible = $false
$sep2 = New-Object System.Windows.Forms.ToolStripSeparator
$itemVersion = New-Object System.Windows.Forms.ToolStripMenuItem ('Έκδοση v' + (Get-AwakeHashVersion))
$itemVersion.Enabled = $false
$itemExit = New-Object System.Windows.Forms.ToolStripMenuItem 'Έξοδος'
[void]$menu.Items.Add($itemNothing)
[void]$menu.Items.Add($itemHibernate)
[void]$menu.Items.Add($itemShutdown)
[void]$menu.Items.Add($sep1)
[void]$menu.Items.Add($itemStartup)
[void]$menu.Items.Add($itemRefresh)
[void]$menu.Items.Add($itemSettings)
[void]$menu.Items.Add($itemUpdateCheck)
[void]$menu.Items.Add($itemNewVersion)
[void]$menu.Items.Add($sep2)
[void]$menu.Items.Add($itemVersion)
[void]$menu.Items.Add($itemExit)
$notify.ContextMenuStrip = $menu

$script:iconHold = $null

function Update-LidTrayUi {
    param([switch]$Balloon)
    $action = Get-LidBatteryAction
    $doNothing = ($action -eq 0)
    $label = Get-LidActionLabel -Action $action
    $tip = "Awake# v$(Get-AwakeHashVersion): $label"
    if ($tip.Length -gt 63) { $tip = $tip.Substring(0, 63) }
    $notify.Text = $tip

    $itemNothing.Checked = $doNothing
    $itemHibernate.Checked = (-not $doNothing -and $action -eq 2)
    $itemShutdown.Checked = ($action -eq 3)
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
        if ($action -eq 3) {
            # Shutdown can close unsaved work when the lid closes — warn.
            $notify.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Warning
        } else {
            $notify.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
        }
        $notify.ShowBalloonTip(1800)
    }
}

function Set-AndRefresh {
    param([int]$Action, [switch]$Balloon)
    Set-LidBatteryAction -Action $Action
    Update-LidTrayUi -Balloon:$Balloon
}

$itemNothing.Add_Click({ Set-AndRefresh -Action 0 -Balloon })
$itemHibernate.Add_Click({ Set-AndRefresh -Action 2 -Balloon })
$itemShutdown.Add_Click({ Set-AndRefresh -Action 3 -Balloon })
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
$itemSettings.Add_Click({ Show-AwakeHashSettings })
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

# --- Battery protection: lid closed + on battery + below threshold -> countdown -> shutdown ---
$script:lidState = 'unknown'   # 'unknown' | 'open' | 'closed' (from lid switch events)
$script:batterySuppressBelow = $null
$script:countdownForm = $null
$script:countdownTimer = $null
$script:countdownLabel = $null
$script:countdownLeft = 0
$script:countdownPercent = 0
$script:countdownThreshold = 0
$script:settingsForm = $null
$script:uiChkEnabled = $null
$script:uiNumPercent = $null
$script:uiNumMinutes = $null

function Get-AwakeHashBatteryPercent {
    # -1 when unknown / no battery.
    return [Math]::Round([System.Windows.Forms.SystemInformation]::PowerStatus.BatteryLifePercent * 100)
}

function Invoke-AwakeHashShutdown {
    Start-Process -FilePath 'shutdown.exe' -ArgumentList '/s', '/f', '/t', '0'
}

function Close-BatteryCountdown {
    if ($script:countdownTimer) {
        $script:countdownTimer.Stop()
        $script:countdownTimer.Dispose()
        $script:countdownTimer = $null
    }
    if ($script:countdownForm) {
        $script:countdownForm.Close()
        $script:countdownForm.Dispose()
        $script:countdownForm = $null
    }
}

function Update-BatteryCountdownLabel {
    $m = [Math]::Floor($script:countdownLeft / 60)
    $sec = $script:countdownLeft % 60
    $script:countdownLabel.Text = (
        'Η μπαταρία είναι στο ' + $script:countdownPercent + '% (όριο: ' + $script:countdownThreshold + '%),' +
        "`r`nμε κλειστό καπάκι και χωρίς φόρτιση." +
        "`r`nΟ υπολογιστής θα τερματιστεί σε " + $m + ':' + $sec.ToString('00') + '.' +
        "`r`nΠάτησε «Τερματισμός» για άμεσο τερματισμό ή «Άκυρο» για ακύρωση."
    )
}

function Show-BatteryCountdown {
    param([int]$Percent)
    if ($script:countdownForm) { return }
    $s = Get-AwakeHashSettings
    $script:countdownPercent = $Percent
    $script:countdownThreshold = [int]$s.BatteryShutdownPercent
    $script:countdownLeft = [Math]::Max(1, [int]$s.BatteryCountdownMinutes) * 60

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Awake# — προειδοποίηση μπαταρίας'
    $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'
    $f.TopMost = $true
    $f.ShowInTaskbar = $true
    $f.Size = New-Object System.Drawing.Size 400, 210

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.AutoSize = $false
    $lbl.Size = New-Object System.Drawing.Size 365, 100
    $lbl.Location = New-Object System.Drawing.Point 12, 12

    $btnShutdown = New-Object System.Windows.Forms.Button
    $btnShutdown.Text = 'Τερματισμός'
    $btnShutdown.Size = New-Object System.Drawing.Size 115, 32
    $btnShutdown.Location = New-Object System.Drawing.Point 145, 125

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = 'Άκυρο'
    $btnCancel.Size = New-Object System.Drawing.Size 115, 32
    $btnCancel.Location = New-Object System.Drawing.Point 268, 125

    $f.Controls.AddRange(@($lbl, $btnShutdown, $btnCancel))

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 1000

    $script:countdownForm = $f
    $script:countdownLabel = $lbl
    $script:countdownTimer = $timer

    $btnShutdown.Add_Click({
        Close-BatteryCountdown
        Invoke-AwakeHashShutdown
    })
    $btnCancel.Add_Click({
        # Re-ask on the next 5-point drop below the level at cancel time.
        $cur = Get-AwakeHashBatteryPercent
        if ($cur -ge 0) { $script:batterySuppressBelow = $cur - 5 }
        Close-BatteryCountdown
    })
    $timer.Add_Tick({
        $script:countdownLeft--
        if ($script:countdownLeft -le 0) {
            Close-BatteryCountdown
            Invoke-AwakeHashShutdown
        } else {
            Update-BatteryCountdownLabel
        }
    })

    Update-BatteryCountdownLabel
    [System.Media.SystemSounds]::Exclamation.Play()
    $timer.Start()
    $f.Show()
}

function Test-BatteryProtection {
    $s = Get-AwakeHashSettings
    if (-not $s.BatteryProtectionEnabled) { return }
    if ($script:lidState -ne 'closed') { return }
    $power = [System.Windows.Forms.SystemInformation]::PowerStatus
    if ($power.PowerLineStatus -ne [System.Windows.Forms.PowerLineStatus]::Offline) {
        # On AC power: re-arm so the next discharge can warn again.
        $script:batterySuppressBelow = $null
        return
    }
    $pct = Get-AwakeHashBatteryPercent
    if ($pct -lt 0) { return }
    if ($pct -ge [int]$s.BatteryShutdownPercent) { return }
    if ($script:countdownForm) { return }
    if (($null -ne $script:batterySuppressBelow) -and ($pct -gt $script:batterySuppressBelow)) { return }
    Show-BatteryCountdown -Percent $pct
}

function Show-AwakeHashSettings {
    if ($script:settingsForm) { return }
    $s = Get-AwakeHashSettings

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Awake# — Ρυθμίσεις'
    $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'
    $f.ShowInTaskbar = $false
    $f.Size = New-Object System.Drawing.Size 420, 230

    $chk = New-Object System.Windows.Forms.CheckBox
    $chk.Text = 'Προστασία μπαταρίας: τερματισμός με κλειστό καπάκι και χωρίς φόρτιση'
    $chk.AutoSize = $true
    $chk.Location = New-Object System.Drawing.Point 15, 15
    $chk.Checked = [bool]$s.BatteryProtectionEnabled

    $lblP = New-Object System.Windows.Forms.Label
    $lblP.Text = 'Τερματισμός όταν η μπαταρία πέσει κάτω από (%):'
    $lblP.AutoSize = $true
    $lblP.Location = New-Object System.Drawing.Point 15, 55

    $numP = New-Object System.Windows.Forms.NumericUpDown
    $numP.Minimum = 1
    $numP.Maximum = 100
    $numP.Value = [decimal][int]$s.BatteryShutdownPercent
    $numP.Location = New-Object System.Drawing.Point 335, 52

    $lblM = New-Object System.Windows.Forms.Label
    $lblM.Text = 'Αντίστροφη μέτρηση πριν τον αυτόματο τερματισμό (λεπτά):'
    $lblM.AutoSize = $true
    $lblM.Location = New-Object System.Drawing.Point 15, 95

    $numM = New-Object System.Windows.Forms.NumericUpDown
    $numM.Minimum = 1
    $numM.Maximum = 60
    $numM.Value = [decimal][int]$s.BatteryCountdownMinutes
    $numM.Location = New-Object System.Drawing.Point 335, 92

    $btnSave = New-Object System.Windows.Forms.Button
    $btnSave.Text = 'Αποθήκευση'
    $btnSave.Size = New-Object System.Drawing.Size 115, 32
    $btnSave.Location = New-Object System.Drawing.Point 170, 145

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = 'Άκυρο'
    $btnCancel.Size = New-Object System.Drawing.Size 115, 32
    $btnCancel.Location = New-Object System.Drawing.Point 293, 145

    $f.Controls.AddRange(@($chk, $lblP, $numP, $lblM, $numM, $btnSave, $btnCancel))

    $script:settingsForm = $f
    $script:uiChkEnabled = $chk
    $script:uiNumPercent = $numP
    $script:uiNumMinutes = $numM

    $btnSave.Add_Click({
        Save-AwakeHashSettings -Settings @{
            BatteryProtectionEnabled = [bool]$script:uiChkEnabled.Checked
            BatteryShutdownPercent   = [int]$script:uiNumPercent.Value
            BatteryCountdownMinutes  = [int]$script:uiNumMinutes.Value
        }
        $script:settingsForm.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $script:settingsForm.Close()
    })
    $btnCancel.Add_Click({
        $script:settingsForm.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $script:settingsForm.Close()
    })

    [void]$f.ShowDialog()
    $f.Dispose()
    $script:settingsForm = $null
}

$notify.Add_MouseClick({
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        # Left-click opens the same menu as right-click (no state toggle).
        $menu.Show([System.Windows.Forms.Cursor]::Position)
    }
})

# Lid switch watcher: tracks open/closed for battery protection.
$lidWatcher = New-Object LidSwitchWatcher
[void]$lidWatcher.Attach($form)
$lidWatcher.add_LidStateChanged({
    param($sender, $state)
    if ($state -eq 0) { $script:lidState = 'closed' } else { $script:lidState = 'open' }
    Test-BatteryProtection
})

# Battery poll: every 30s (also checked right after each lid close).
$script:batteryTimer = New-Object System.Windows.Forms.Timer
$script:batteryTimer.Interval = 30000
$script:batteryTimer.Add_Tick({ Test-BatteryProtection })
$script:batteryTimer.Start()

Update-LidTrayUi
Start-AwakeHashUpdateCheck
[System.Windows.Forms.Application]::Run()
