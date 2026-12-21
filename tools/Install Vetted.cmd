@echo off
rem Vetted - installer. Sits next to the Vetted folder in the download: puts Vetted in your WoW
rem AddOns folder (replacing the one there) and turns on the hourly update of its Mythic+ data.
setlocal
cd /d "%~dp0"
echo  Vetted - installer
echo  ==================
echo.
if not exist "%~dp0Vetted\install.ps1" (
  echo The Vetted folder must be next to this file. Extract the whole zip first.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Vetted\install.ps1" -Source "%~dp0Vetted"
if errorlevel 1 (pause & exit /b 1)
for /f "usebackq delims=" %%p in ("%LOCALAPPDATA%\Vetted\wow-path.txt") do set "WOW=%%p"
echo.
echo Turning on the hourly update (Mythic+ data and new Vetted versions)...
call "%WOW%\Interface\AddOns\Vetted\Vetted Updater.cmd" installaddon
echo.
echo Done. Start WoW (or /reload) and type /vt.
pause
