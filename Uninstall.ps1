# Awake# Uninstall — stops the tray, removes shortcuts and the install folder,
# and restores the lid-close-on-battery power setting to the power plan default.
# Usage: Uninstall.ps1 [-DryRun] [-Force]
#   -DryRun : report what would happen, change nothing
#   -Force  : no dialogs (for scripted use)
param(
    [switch]$DryRun,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

# --- Paths (kept in sync with Install.ps1) ---
$installDir   = Join-Path $env:LOCALAPPDATA 'LidToggle'
$startMenuDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$startupDir   = Join-Path $startMenuDir 'Startup'
$desktopDir   = [Environment]::GetFolderPath('Desktop')
$shortcuts    = @(
    (Join-Path $startMenuDir 'Awake#.lnk'),
    (Join-Path $startMenuDir 'Awake# Toggle.lnk'),
    (Join-Path $startupDir 'Awake#.lnk'),
    (Join-Path $desktopDir 'Awake#.lnk')
)

# --- Lid-close power setting GUIDs (kept in sync with LidToggle.Lib.ps1) ---
$LidSubButtons = '4f971e89-eebd-4455-a8de-9e59040e7347'
$LidCloseGuid  = '5ca83367-6e45-459f-a27b-476b1d01c936'

function Write-UninstallStep {
    param([string]$Message)
    if ($DryRun) { Write-Host ('[DryRun] ' + $Message) } else { Write-Host $Message }
}

function Get-ActiveSchemeGuid {
    $line = (powercfg /getactivescheme | Out-String)
    if ($line -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
        return $Matches[1]
    }
    return $null
}

function Get-LidDefaultAction {
    # Default DC (on battery) lid-close value of the active power plan; fallback: 2 = Hibernate.
    $scheme = Get-ActiveSchemeGuid
    if ($scheme) {
        $def = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$LidSubButtons\$LidCloseGuid\DefaultPowerSchemeValues\$scheme"
        if (Test-Path $def) {
            try { return [int](Get-ItemProperty -Path $def).DCSettingIndex } catch {}
        }
    }
    return 2
}

# --- Confirmation (skipped with -DryRun / -Force) ---
if (-not $DryRun -and -not $Force) {
    $ans = [System.Windows.Forms.MessageBox]::Show(
        "Θέλεις σίγουρα να απεγκατασταθεί το Awake#;`n`n" +
        'Θα τερματιστεί η εφαρμογή και θα αφαιρεθούν:' + "`n" +
        '- οι συντομεύσεις (Desktop, Start menu, Έναρξη με τα Windows)' + "`n" +
        ('- ο φάκελος ' + $installDir) + "`n`n" +
        'Η ρύθμιση «Όταν κλείνω το καπάκι (με μπαταρία)» θα επανέλθει στην προεπιλογή του σχεδίου ισχύος.',
        'Awake# — Απεγκατάσταση',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) {
        Write-Host 'Η απεγκατάσταση ακυρώθηκε.'
        exit 0
    }
}

# Make sure the current directory is not inside the install folder (its deletion would fail).
Set-Location -LiteralPath $env:TEMP

# --- 1) Remove shortcuts (Desktop, Start menu, Startup / hotkey Ctrl+Alt+L) ---
foreach ($lnk in $shortcuts) {
    if (Test-Path -LiteralPath $lnk) {
        Write-UninstallStep ('Αφαίρεση συντόμευσης: ' + $lnk)
        if (-not $DryRun) { Remove-Item -LiteralPath $lnk -Force }
    }
}

# --- 2) Stop the running tray (powershell ... LidTray.ps1) and its launcher ---
$procs = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' or Name = 'wscript.exe'" |
    Where-Object { $_.CommandLine -and (($_.CommandLine -like '*LidTray.ps1*') -or ($_.CommandLine -like '*Start-LidTray.vbs*')) })
foreach ($p in $procs) {
    Write-UninstallStep ('Τερματισμός διεργασίας: ' + $p.Name + ' (PID ' + $p.ProcessId + ')')
    if (-not $DryRun) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
}

# --- 3) Restore the lid-close-on-battery setting to the power plan default ---
$default = Get-LidDefaultAction
Write-UninstallStep ('Επαναφορά ρύθμισης «κλείσιμο καπακιού (με μπαταρία)» στην προεπιλογή σχεδίου ισχύος: ' + $default)
if (-not $DryRun) {
    powercfg /SETDCVALUEINDEX SCHEME_CURRENT $LidSubButtons $LidCloseGuid $default | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "powercfg SETDCVALUEINDEX failed ($LASTEXITCODE)" }
    powercfg /SETACTIVE SCHEME_CURRENT | Out-Null
}

# --- 4) Remove the install folder (code, settings.json, update_notified.txt) ---
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($scriptDir) { $scriptDir = $scriptDir.TrimEnd('\') }
$installDirTrim = $installDir.TrimEnd('\')

function Remove-InstallFolderDelayed {
    # The folder cannot always be deleted in place (e.g. this script running from there):
    # a detached batch removes it shortly after this process exits.
    $tmpBat = Join-Path $env:TEMP ('awakehash-uninstall-' + [Guid]::NewGuid().ToString('N') + '.bat')
    @(
        '@echo off',
        'ping -n 3 127.0.0.1 >nul',
        ('rd /s /q "' + $installDir + '"'),
        ('del /f /q "' + $tmpBat + '"')
    ) | Set-Content -LiteralPath $tmpBat -Encoding ASCII
    Start-Process -FilePath $tmpBat -WindowStyle Hidden
    Write-Host 'Ο φάκελος θα διαγραφεί με μικρή καθυστέρηση.'
}

if (Test-Path -LiteralPath $installDir) {
    Write-UninstallStep ('Διαγραφή φακέλου εγκατάστασης: ' + $installDir)
    if (-not $DryRun) {
        if ($scriptDir -eq $installDirTrim) {
            # Deleting in place would also delete the running Uninstall.bat / Uninstall.ps1.
            Remove-InstallFolderDelayed
        } else {
            try {
                Remove-Item -LiteralPath $installDir -Recurse -Force
            } catch {
                Remove-InstallFolderDelayed
            }
        }
    }
} else {
    Write-UninstallStep ('Δεν υπάρχει φάκελος εγκατάστασης: ' + $installDir)
}

# The script folder is left alone when it is not the install folder (e.g. running from a repo clone).
if ($scriptDir -and ($scriptDir -ne $installDirTrim)) {
    Write-UninstallStep ('Ο φάκελος του script παραμένει: ' + $scriptDir)
}

if ($DryRun) {
    Write-Host 'DryRun ολοκληρώθηκε — δεν έγινε καμία αλλαγή.'
} elseif (-not $Force) {
    [void][System.Windows.Forms.MessageBox]::Show(
        'Η απεγκατάσταση του Awake# ολοκληρώθηκε.',
        'Awake#',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}
