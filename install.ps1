# Vetted installer, run by "Install Vetted.cmd" (next to the Vetted folder in the download).
# Finds WoW (the one open, or asks to open it, or lets the player choose it), puts the Vetted folder in Interface\AddOns (replacing the one there,
# keeping your settings in the hourly update and data newer than the download's), then installs the
# hourly update of the Mythic+ data and addon.
# Exit codes: 0 installed, 1 failed, 2 cancelled.
param([Parameter(Mandatory = $true)][string]$Source)
$ErrorActionPreference = 'Stop'
$configDir = Join-Path $env:LOCALAPPDATA 'Vetted'
$remember = Join-Path $configDir 'wow-path.txt'

# A WoW folder: the one with Wow.exe (Interface\AddOns is made when it is missing).
function IsWow($dir) { $dir -and (Test-Path -LiteralPath $dir) -and (Get-ChildItem -LiteralPath $dir -Filter 'Wow*.exe' -ErrorAction SilentlyContinue) }

# The folders of the WoW games open right now: the surest way to find the one the player uses,
# wherever it is and however many they have.
function Running-Wow {
    @(Get-CimInstance Win32_Process -Filter "Name LIKE 'Wow%.exe'" -ErrorAction SilentlyContinue |
        ForEach-Object { $_.ExecutablePath } | Where-Object { $_ } |
        ForEach-Object { Split-Path $_ } | Select-Object -Unique | Where-Object { IsWow $_ })
}

# The folder chosen by hand. Choosing Interface or AddOns (or a folder inside WoW) is fine too:
# it goes up to the folder with Wow.exe.
function Ask-Wow {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choose your WoW Legion folder (the one with Wow.exe).'
    while ($true) {
        if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        $dir = $dialog.SelectedPath
        for ($i = 0; $i -lt 4 -and $dir; $i++) {
            if (IsWow $dir) { return $dir }
            $dir = Split-Path $dir
        }
        Write-Host 'That folder has no Wow.exe. Choose the WoW folder itself.'
    }
}

# Which WoW: the one open now (asked to open it when none is), or the one installed to last time.
function Find-Wow {
    while ($true) {
        $open = @(Running-Wow)
        if ($open.Count -eq 1) {
            Write-Host "WoW is open: $($open[0])"
            return $open[0]
        }
        if ($open.Count -gt 1) {
            Write-Host 'More than one WoW is open:'
            for ($i = 0; $i -lt $open.Count; $i++) { Write-Host ("  {0}. {1}" -f ($i + 1), $open[$i]) }
            $n = Read-Host 'Install Vetted in which one? (number)'
            if ($n -match '^\d+$' -and [int]$n -ge 1 -and [int]$n -le $open.Count) { return $open[[int]$n - 1] }
            continue
        }
        if (Test-Path $remember) {
            $last = (Get-Content $remember -TotalCount 1).Trim()
            if (IsWow $last) {
                Write-Host "Vetted was installed here before: $last"
                return $last
            }
        }
        Write-Host ''
        Write-Host 'Open WoW (the login screen is enough) so Vetted can find it, then press Enter.'
        $answer = Read-Host 'Or type B and Enter to choose the WoW folder yourself'
        if ($answer -match '^[bB]') { return Ask-Wow }
    }
}

try {
    if (-not (Test-Path (Join-Path $Source 'Vetted.toc'))) { throw "the Vetted folder is not next to this installer ($Source)" }
    $wow = Find-Wow
    if ($wow) {
        $answer = Read-Host 'Install Vetted there? (Y/n)'
        if ($answer -match '^[nN]') { $wow = Ask-Wow }
    }
    if (-not $wow) { Write-Host 'Cancelled: nothing was installed.'; exit 2 }
    if (-not (Test-Path $configDir)) { New-Item -ItemType Directory -Path $configDir | Out-Null }
    Set-Content -Path $remember -Value $wow -Encoding UTF8

    $addons = Join-Path $wow 'Interface\AddOns'
    if (-not (Test-Path $addons)) { New-Item -ItemType Directory -Path $addons -Force | Out-Null }
    $target = Join-Path $addons 'Vetted'
    $probe = Join-Path $addons '.vetted-write-test'
    try { [IO.File]::WriteAllText($probe, 'ok'); Remove-Item $probe } catch {
        throw 'Windows protects the WoW folder. Right-click "Install Vetted.cmd" and choose Run as administrator.'
    }

    # Replace the folder, but keep what the old one had that the download does not: your choice
    # of hourly update (auto-addon.txt) and data newer than the download's.
    $keep = @{}
    if (Test-Path $target) {
        foreach ($name in 'auto-addon.txt', 'Data\Keys.lua') {
            $file = Join-Path $target $name
            if (Test-Path $file) { $keep[$name] = [IO.File]::ReadAllBytes($file) }
        }
        Remove-Item $target -Recurse -Force
        Write-Host 'Replaced the Vetted folder that was there.'
    }
    Copy-Item $Source $target -Recurse -Force
    function Stamp([byte[]]$bytes) {
        $m = [regex]::Match([Text.Encoding]::UTF8.GetString($bytes, 0, [Math]::Min($bytes.Length, 4096)), 'VettedKeys=\{updated=(\d+)')
        if ($m.Success) { [long]$m.Groups[1].Value } else { 0 }
    }
    foreach ($name in $keep.Keys) {
        $file = Join-Path $target $name
        if ($name -eq 'Data\Keys.lua' -and (Test-Path $file) -and (Stamp $keep[$name]) -lt (Stamp ([IO.File]::ReadAllBytes($file)))) { continue }
        $dir = Split-Path $file
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        [IO.File]::WriteAllBytes($file, $keep[$name])
    }
    Write-Host "Vetted installed in $target"

    # The addon was called BlackList before, and the game keeps an addon's saved data under its
    # folder's name: each account's BlackList.lua becomes its Vetted.lua (blocks and settings),
    # unless that account has Vetted data already.
    $moved = 0
    $accounts = Join-Path $wow 'WTF\Account'
    if (Test-Path $accounts) {
        foreach ($sv in Get-ChildItem -Path $accounts -Directory | ForEach-Object { Join-Path $_.FullName 'SavedVariables' }) {
            $from = Join-Path $sv 'BlackList.lua'
            $to = Join-Path $sv 'Vetted.lua'
            if ((Test-Path $from) -and -not (Test-Path $to)) { Copy-Item $from $to; $moved++ }
        }
    }
    if ($moved -gt 0) { Write-Host "Your BlackList carried over to Vetted ($moved account(s))." }
    $old = Join-Path $addons 'BlackList\BlackList.toc'
    if (Test-Path $old) {
        Write-Host ''
        Write-Host 'Note: the old BlackList addon is still in your AddOns folder. Vetted replaces it:'
        Write-Host 'delete the Interface\AddOns\BlackList folder.'
    }
    exit 0
} catch {
    Write-Host "Install failed: $($_.Exception.Message)"
    exit 1
}
