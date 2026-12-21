@echo off
rem Vetted - installer. Sits next to the Vetted folder in the download: puts Vetted in your WoW
rem AddOns folder (replacing the one there) and turns on the hourly update of its Mythic+ data.
rem Opened straight from the zip (Windows then copies only this file), it downloads Vetted itself.
setlocal
cd /d "%~dp0"
echo  Vetted - installer
echo  ==================
echo.
echo  Tip: have WoW open (the login screen is enough), so the installer finds it.
echo.
set "SRC=%~dp0Vetted"
if exist "%SRC%\install.ps1" goto install
echo Downloading Vetted...
set "SRC=%TEMP%\VettedSetup\Vetted"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; $d = Join-Path $env:TEMP 'VettedSetup'; if (Test-Path $d) { Remove-Item $d -Recurse -Force }; New-Item -ItemType Directory -Path $d | Out-Null; $z = Join-Path $d 'Vetted.zip'; Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/sixthxz/Vetted/releases/latest/download/Vetted.zip' -OutFile $z; Expand-Archive -Path $z -DestinationPath $d"
if errorlevel 1 goto nodownload
if not exist "%SRC%\install.ps1" goto nodownload

:install
powershell -NoProfile -ExecutionPolicy Bypass -File "%SRC%\install.ps1" -Source "%SRC%"
if errorlevel 1 (pause & exit /b 1)
rem The WoW folder install.ps1 chose, read through PowerShell: the file starts with a UTF-8 BOM
rem that cmd would keep as part of the path.
for /f "usebackq delims=" %%p in (`powershell -NoProfile -Command "(Get-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'Vetted\wow-path.txt') -TotalCount 1).Trim()"`) do set "WOW=%%p"
echo.
rem Every hour: the Mythic+ data and, when there is one, a new version of Vetted (it loads at WoW's
rem next start). Running this installer again also installs the newest version.
echo Turning on the hourly update (Mythic+ data and new Vetted versions)...
call "%WOW%\Interface\AddOns\Vetted\Vetted Updater.cmd" installaddon
if exist "%TEMP%\VettedSetup" rd /s /q "%TEMP%\VettedSetup"
echo.
echo Done. Restart WoW (close it and open it again: a new addon loads only at start) and type /vt.
pause
exit /b 0

:nodownload
echo.
echo Vetted could not be downloaded. Check your internet connection, or extract the whole zip
echo (right-click it, Extract All) and run "Install Vetted.cmd" from the extracted folder.
pause
exit /b 1
