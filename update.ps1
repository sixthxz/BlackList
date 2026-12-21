# Vetted updater, run by "Vetted Updater.cmd", "Install Vetted.cmd" and the hourly task.
#   (no switch)  download the newest Mythic+ data (Data\Keys.lua)
#   -Addon       install the newest addon version from GitHub, then the data
#   -Auto        what the hourly task runs: the data, plus the addon when you chose "data and
#                addon" (auto-addon.txt) and WoW is not running
# A download is used only when it matches its published SHA-256, looks like a complete data file
# and is not older than the one you have; otherwise what you have stays. /reload in WoW to load it.
# Exit codes: 0 done (or already up to date), 1 failed, 3 this folder is not writable.
param([switch]$Addon, [switch]$Auto)
$ErrorActionPreference = 'Stop'
$Repo = 'sixthxz/Vetted'
$DataSource = "https://github.com/$Repo/releases/download/data/Keys.lua"
$AddonRelease = "https://api.github.com/repos/$Repo/releases/latest"
# Optional overrides for testing: source.txt (data URL) and release.txt (release API URL).
$override = Join-Path $PSScriptRoot 'source.txt'
if (Test-Path $override) { $DataSource = (Get-Content $override -TotalCount 1).Trim() }
$override = Join-Path $PSScriptRoot 'release.txt'
if (Test-Path $override) { $AddonRelease = (Get-Content $override -TotalCount 1).Trim() }

$dataDir = Join-Path $PSScriptRoot 'Data'
$dataFile = Join-Path $dataDir 'Keys.lua'
# The log lives in your own AppData, so it works even where the addon folder is protected.
$logDir = Join-Path $env:LOCALAPPDATA 'Vetted'
$log = Join-Path $logDir 'update.log'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
function Log($message) {
    Write-Host $message
    try {
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
        if ((Test-Path $log) -and (Get-Item $log).Length -gt 200KB) { Remove-Item $log }
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm')  $message" | Add-Content -Path $log -Encoding UTF8
    } catch { }
}
function FileHash($path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($path))) -replace '-', '').ToLower() } finally { $sha.Dispose() }
}
# When the data was made: "updated=<seconds>" at the start of the file (0 when there is none).
function DataStamp($path) {
    if (-not (Test-Path $path)) { return 0 }
    $head = [IO.File]::ReadAllText($path)
    $m = [regex]::Match($head, 'VettedKeys=\{updated=(\d+)')
    if ($m.Success) { return [long]$m.Groups[1].Value } else { return 0 }
}
function Writable {
    $probe = Join-Path $PSScriptRoot '.vetted-write-test'
    try { [IO.File]::WriteAllText($probe, 'ok'); Remove-Item $probe; return $true } catch { return $false }
}
function TocFile { Get-ChildItem $PSScriptRoot -Filter '*.toc' | Select-Object -First 1 }

function Update-Data {
    $tmp = "$dataFile.download"
    try {
        if (-not (Test-Path $dataDir)) { New-Item -ItemType Directory -Path $dataDir | Out-Null }
        Invoke-WebRequest -Uri $DataSource -OutFile $tmp -UseBasicParsing -TimeoutSec 180
        $published = (Invoke-WebRequest -Uri "$DataSource.sha256" -UseBasicParsing -TimeoutSec 60).Content
        if ($published -is [byte[]]) { $published = [Text.Encoding]::ASCII.GetString($published) }
        $published = ($published.Trim() -split '\s+')[0].ToLower()
        if ((FileHash $tmp) -ne $published) { throw 'the download does not match its published SHA-256 (it may be mid-update; next time)' }
        $text = [IO.File]::ReadAllText($tmp)
        if ($text.Length -lt 500KB -or -not $text.Contains('VettedKeys={updated=') -or -not $text.TrimEnd().EndsWith('}}')) {
            throw 'the download is not a complete data file'
        }
        if ((Test-Path $dataFile) -and (FileHash $tmp) -eq (FileHash $dataFile)) {
            Remove-Item $tmp
            if (-not $Auto) { Log 'Mythic+ data already up to date.' }
            return $true
        }
        if ((DataStamp $tmp) -lt (DataStamp $dataFile)) { throw 'the download is older than the data you have' }
        Move-Item $tmp $dataFile -Force
        $when = [DateTimeOffset]::FromUnixTimeSeconds((DataStamp $dataFile)).LocalDateTime.ToString('MMM d, HH:mm')
        Log "Mythic+ data updated (data from $when). /reload in WoW to load it."
        return $true
    } catch {
        if (Test-Path $tmp) { Remove-Item $tmp -ErrorAction SilentlyContinue }
        Log "Mythic+ data update failed, keeping the current file: $($_.Exception.Message)"
        return $false
    }
}

function Update-Addon {
    $work = Join-Path ([IO.Path]::GetTempPath()) ("vetted-update-" + [guid]::NewGuid())
    try {
        $toc = Get-Content (TocFile).FullName | Where-Object { $_ -match '^## Version:' } | Select-Object -First 1
        $current = ($toc -replace '^## Version:\s*', '').Trim()
        Write-Host "Checking for a new version (you have $current)..."
        $release = Invoke-RestMethod -Uri $AddonRelease -Headers @{ 'User-Agent' = 'Vetted-Updater' } -TimeoutSec 60
        $latest = $release.tag_name.TrimStart('v')
        if ([version]$latest -le [version]$current) {
            if (-not $Auto) { Log "You already have the newest version ($current)." }
            return $true
        }
        $asset = $release.assets | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
        if (-not $asset) { throw "release $latest has no zip" }
        Write-Host "Downloading Vetted $latest..."
        New-Item -ItemType Directory -Path $work | Out-Null
        $zip = Join-Path $work 'addon.zip'
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -TimeoutSec 300
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $work 'unpacked'))
        $source = Join-Path $work 'unpacked\Vetted'
        if (-not (Test-Path (Join-Path $source 'Vetted.toc'))) { throw 'the download does not contain the Vetted addon' }
        # Copy the new version over this folder. The data file is kept when yours is newer.
        # "Vetted Updater.cmd" may be open (the menu), so its new version is saved next to it and
        # the .cmd swaps it in once it is safe.
        foreach ($file in Get-ChildItem $source -File -Recurse) {
            $rel = $file.FullName.Substring($source.Length + 1)
            $target = Join-Path $PSScriptRoot $rel
            if ($rel -eq 'Data\Keys.lua' -and (DataStamp $target) -ge (DataStamp $file.FullName)) { continue }
            if ($rel -eq 'Vetted Updater.cmd' -and -not $Auto) { $target = "$target.new" }
            $dir = Split-Path $target
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
            Copy-Item $file.FullName $target -Force
        }
        Log "Vetted updated from $current to $latest. Restart WoW to load it."
        return $true
    } catch {
        Log "Addon update failed: $($_.Exception.Message)"
        return $false
    } finally {
        if (Test-Path $work) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

if (-not (Writable)) {
    Log "Cannot write to $PSScriptRoot (Windows protects this folder). Right-click Vetted Updater.cmd and choose Run as administrator."
    exit 3
}
# New addon versions only while WoW is closed: WoW reads the addon when it starts, and a version
# that adds a file needs a full restart anyway.
function WowRunning {
    $wow = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($wow, [StringComparison]::OrdinalIgnoreCase) })
}
if ($Auto -and (Test-Path (Join-Path $PSScriptRoot 'auto-addon.txt')) -and -not (WowRunning)) { $Addon = $true }
# A new menu saved as "Vetted Updater.cmd.new" while the old one was open: the hourly task puts it
# in place, unless the menu is open now.
function Install-NewMenu {
    $new = Join-Path $PSScriptRoot 'Vetted Updater.cmd.new'
    if (-not (Test-Path $new)) { return }
    $open = Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like '*Vetted Updater.cmd*' }
    if ($open) { return }
    try { Move-Item $new (Join-Path $PSScriptRoot 'Vetted Updater.cmd') -Force; Log 'Installed the new Vetted Updater.cmd menu.' } catch { }
}
if ($Auto) { Install-NewMenu }
if ($Addon) { $ok = Update-Addon; if ($ok) { $ok = Update-Data } } else { $ok = Update-Data }
if ($ok) { exit 0 } else { exit 1 }
