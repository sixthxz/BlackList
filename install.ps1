# Vetted installer, run by "Install Vetted.cmd" (next to the Vetted folder in the download).
# Finds WoW (or asks for it), puts the Vetted folder in Interface\AddOns (replacing the one there,
# keeping your settings in the hourly update and data newer than the download's), then installs the
# hourly update of the Mythic+ data and addon.
# Exit codes: 0 installed, 1 failed, 2 cancelled.
param([Parameter(Mandatory = $true)][string]$Source)
$ErrorActionPreference = 'Stop'
$configDir = Join-Path $env:LOCALAPPDATA 'Vetted'
$remember = Join-Path $configDir 'wow-path.txt'

function IsWow($dir) { $dir -and (Test-Path (Join-Path $dir 'Interface\AddOns')) -and (Get-ChildItem $dir -Filter 'Wow*.exe' -ErrorAction SilentlyContinue) }

# Where WoW may be: the one used last time, then the usual folders of the Tauri launcher and of WoW.
function Find-Wow {
    if (Test-Path $remember) {
        $last = (Get-Content $remember -TotalCount 1).Trim()
        if (IsWow $last) { return $last }
    }
    $roots = Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Root }
    $tails = 'Games\TL\Tauri Launcher\Legion', 'TL\Tauri Launcher\Legion', 'Tauri Launcher\Legion', 'Games\Tauri Launcher\Legion',
             'Program Files\Tauri Launcher\Legion', 'Program Files (x86)\Tauri Launcher\Legion',
             'Games\World of Warcraft', 'World of Warcraft', 'Games\Legion', 'Legion'
    foreach ($root in $roots) { foreach ($tail in $tails) { $dir = Join-Path $root $tail; if (IsWow $dir) { return $dir } } }
    return $null
}

function Ask-Wow {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choose your WoW Legion folder (the one with Wow.exe and the Interface folder).'
    while ($true) {
        if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        if (IsWow $dialog.SelectedPath) { return $dialog.SelectedPath }
        Write-Host 'That folder has no Wow.exe and Interface\AddOns. Choose the WoW folder itself.'
    }
}

try {
    if (-not (Test-Path (Join-Path $Source 'Vetted.toc'))) { throw "the Vetted folder is not next to this installer ($Source)" }
    $wow = Find-Wow
    if ($wow) {
        Write-Host "WoW found: $wow"
        $answer = Read-Host 'Install Vetted there? (Y/n)'
        if ($answer -match '^[nN]') { $wow = Ask-Wow }
    } else {
        Write-Host 'WoW was not found by itself. Choose its folder in the window that opens.'
        $wow = Ask-Wow
    }
    if (-not $wow) { Write-Host 'Cancelled: nothing was installed.'; exit 2 }
    if (-not (Test-Path $configDir)) { New-Item -ItemType Directory -Path $configDir | Out-Null }
    Set-Content -Path $remember -Value $wow -Encoding UTF8

    $addons = Join-Path $wow 'Interface\AddOns'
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

    # The addon was called BlackList before: both at once would share its saved data.
    $old = Join-Path $addons 'BlackList\BlackList.toc'
    if ((Test-Path $old) -and -not (Select-String -Path $old -Pattern '^## Title: Vetted' -Quiet)) {
        Write-Host ''
        Write-Host 'Note: the old BlackList addon is still in your AddOns folder. Vetted replaces it'
        Write-Host '(your list carries over): delete the Interface\AddOns\BlackList folder.'
    }
    exit 0
} catch {
    Write-Host "Install failed: $($_.Exception.Message)"
    exit 1
}
