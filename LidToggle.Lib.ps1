# Awake# library | lid close on battery
$script:LidSubButtons = '4f971e89-eebd-4455-a8de-9e59040e7347'
$script:LidCloseGuid  = '5ca83367-6e45-459f-a27b-476b1d01c936'

function Get-LidActiveSchemeGuid {
    $line = (powercfg /getactivescheme | Out-String)
    if ($line -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
        return $Matches[1]
    }
    throw 'Active power scheme not found.'
}

function Get-LidBatteryAction {
    $scheme = Get-LidActiveSchemeGuid
    $path = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes\$scheme\$script:LidSubButtons\$script:LidCloseGuid"
    if (Test-Path $path) {
        return [int](Get-ItemProperty -Path $path).DCSettingIndex
    }
    $def = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$script:LidSubButtons\$script:LidCloseGuid\DefaultPowerSchemeValues\$scheme"
    if (Test-Path $def) {
        return [int](Get-ItemProperty -Path $def).DCSettingIndex
    }
    return 2
}

function Set-LidBatteryAction {
    param([Parameter(Mandatory)][ValidateSet(0,1,2,3)][int]$Action)
    powercfg /SETDCVALUEINDEX SCHEME_CURRENT $script:LidSubButtons $script:LidCloseGuid $Action | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "powercfg SETDCVALUEINDEX failed ($LASTEXITCODE)" }
    powercfg /SETACTIVE SCHEME_CURRENT | Out-Null
}

function Get-LidActionLabel {
    param([int]$Action)
    switch ($Action) {
        0 { 'Καμία ενέργεια' }
        1 { 'Αναστολή λειτουργίας' }
        2 { 'Αδρανοποίηση' }
        3 { 'Τερματισμός' }
        default { "Άγνωστο ($Action)" }
    }
}

function Get-AwakeHashStartupPath {
    Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\Awake#.lnk'
}

function Test-AwakeHashStartsWithWindows {
    Test-Path -LiteralPath (Get-AwakeHashStartupPath)
}

function Set-AwakeHashStartsWithWindows {
    param([Parameter(Mandatory)][bool]$Enabled)
    $lnkPath = Get-AwakeHashStartupPath
    $dir = Split-Path -Parent $PSCommandPath
    if (-not $dir) { $dir = Join-Path $env:LOCALAPPDATA 'LidToggle' }
    $vbs = Join-Path $dir 'Start-LidTray.vbs'
    $ico = Join-Path $dir 'AwakeHash.ico'

    if ($Enabled) {
        $w = New-Object -ComObject WScript.Shell
        $s = $w.CreateShortcut($lnkPath)
        $s.TargetPath = 'wscript.exe'
        $s.Arguments = '"' + $vbs + '"'
        $s.WorkingDirectory = $dir
        $s.Description = 'Awake# — start with Windows'
        if (Test-Path -LiteralPath $ico) { $s.IconLocation = "$ico,0" }
        $s.Save()
    } else {
        if (Test-Path -LiteralPath $lnkPath) {
            Remove-Item -LiteralPath $lnkPath -Force
        }
    }
}

# --- Version / update check ---
# Bump this when releasing; keep in sync with the VERSION file and the git tag (vX.Y.Z).
$script:AwakeHashVersion = '1.2.0'
$script:AwakeHashRepo = 'sun74/awake-hash'

function Get-AwakeHashVersion {
    return $script:AwakeHashVersion
}

function Get-AwakeHashReleasesPage {
    return ('https://github.com/' + $script:AwakeHashRepo + '/releases/latest')
}

function Compare-AwakeHashVersion {
    # Returns -1 if Reference is older, 0 if same, 1 if Reference is newer.
    param([Parameter(Mandatory)][string]$Reference, [Parameter(Mandatory)][string]$Difference)
    $parse = {
        param([string]$v)
        $v = $v.Trim().TrimStart('v', 'V')
        $parts = $v -split '-', 2
        $nums = @($parts[0] -split '\.' | ForEach-Object {
            $n = 0
            [void][int]::TryParse($_, [ref]$n)
            $n
        })
        return @{ Nums = $nums; Pre = $(if ($parts.Count -gt 1) { $parts[1] } else { '' }) }
    }
    $a = & $parse $Reference
    $b = & $parse $Difference
    $len = [Math]::Max($a.Nums.Count, $b.Nums.Count)
    for ($i = 0; $i -lt $len; $i++) {
        $an = if ($i -lt $a.Nums.Count) { $a.Nums[$i] } else { 0 }
        $bn = if ($i -lt $b.Nums.Count) { $b.Nums[$i] } else { 0 }
        if ($an -lt $bn) { return -1 }
        if ($an -gt $bn) { return 1 }
    }
    # Same core version: a pre-release is older than the final release.
    if ($a.Pre -and -not $b.Pre) { return -1 }
    if ($b.Pre -and -not $a.Pre) { return 1 }
    return [Math]::Sign([string]::CompareOrdinal($a.Pre, $b.Pre))
}

function Get-AwakeHashUpdateSources {
    # Ordered: GitHub releases API first, plain VERSION file as fallback.
    return @(
        @{ Key = 'github-api';   Url = ('https://api.github.com/repos/' + $script:AwakeHashRepo + '/releases/latest') },
        @{ Key = 'version-file'; Url = ('https://raw.githubusercontent.com/' + $script:AwakeHashRepo + '/main/VERSION') }
    )
}

function ConvertFrom-AwakeHashReleaseText {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][ValidateSet('github-api', 'version-file')][string]$Source
    )
    if ($Source -eq 'github-api') {
        try { $j = $Text | ConvertFrom-Json } catch { return $null }
        if (-not $j -or -not $j.tag_name) { return $null }
        $ver = ([string]$j.tag_name).Trim().TrimStart('v', 'V')
        if (-not $ver) { return $null }
        $url = if ($j.html_url) { [string]$j.html_url } else { Get-AwakeHashReleasesPage }
        return @{ Version = $ver; Url = $url }
    }
    $line = ($Text -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
    if (-not $line) { return $null }
    $ver = $line.Trim().TrimStart('v', 'V')
    if (-not $ver) { return $null }
    return @{ Version = $ver; Url = (Get-AwakeHashReleasesPage) }
}

function Initialize-AwakeHashTls {
    # Windows PowerShell 5.1 may default to TLS 1.0; GitHub requires TLS 1.2.
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch {}
}

function Get-AwakeHashNotifiedPath {
    Join-Path (Join-Path $env:LOCALAPPDATA 'LidToggle') 'update_notified.txt'
}

function Get-AwakeHashNotifiedVersion {
    # Last version we already showed the "new version" balloon for (avoid nagging every start).
    $p = Get-AwakeHashNotifiedPath
    if (Test-Path -LiteralPath $p) {
        return (Get-Content -LiteralPath $p -TotalCount 1 -ErrorAction SilentlyContinue)
    }
    return $null
}

function Set-AwakeHashNotifiedVersion {
    param([Parameter(Mandatory)][string]$Version)
    $p = Get-AwakeHashNotifiedPath
    $dir = Split-Path -Parent $p
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Set-Content -LiteralPath $p -Value $Version -Encoding ASCII
}

# --- Battery protection settings ---
function Get-AwakeHashSettingsPath {
    Join-Path (Join-Path $env:LOCALAPPDATA 'LidToggle') 'settings.json'
}

function Get-AwakeHashSettings {
    # Defaults: protection on, shutdown countdown at 10% battery, 2 minutes to act.
    $s = @{
        BatteryProtectionEnabled = $true
        BatteryShutdownPercent   = 10
        BatteryCountdownMinutes  = 2
    }
    $p = Get-AwakeHashSettingsPath
    if (Test-Path -LiteralPath $p) {
        try {
            $j = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($k in @($s.Keys)) {
                if ($null -ne $j.$k) { $s[$k] = $j.$k }
            }
        } catch {}
    }
    return $s
}

function Save-AwakeHashSettings {
    param([Parameter(Mandatory)][hashtable]$Settings)
    $p = Get-AwakeHashSettingsPath
    $dir = Split-Path -Parent $p
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    ($Settings | ConvertTo-Json) | Set-Content -LiteralPath $p -Encoding UTF8
}
