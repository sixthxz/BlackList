@echo off
rem Vetted - updater.
rem Keeps the Mythic+ data (Data\Keys.lua) up to date with an hourly Windows scheduled task (and, if
rem you choose, installs new addon versions the same way), and updates by hand. Double-click for the
rem menu, or run with: install / installaddon / update / addon / uninstall
setlocal
cd /d "%~dp0"
rem A newer menu left next to this one (the window was closed before it was swapped in): switch to
rem it and run it instead. This all sits on one line, so cmd has read it before the file changes.
if exist "%~dp0Vetted Updater.cmd.new" (move /y "%~dp0Vetted Updater.cmd.new" "%~f0" >nul & "%~f0" %* & exit /b)
set "TASK=Vetted Data Update"
rem Present when the hourly task also installs new addon versions (read by update.ps1 -Auto).
set "AUTOADDON=%~dp0auto-addon.txt"

if not exist "%~dp0update.ps1" (
  echo This file must stay inside the Vetted addon folder:
  echo   ...\Interface\AddOns\Vetted\
  pause
  exit /b 1
)

if /i "%~1"=="install" (call :install data & exit /b)
if /i "%~1"=="installaddon" (call :install both & exit /b)
if /i "%~1"=="update" goto update
if /i "%~1"=="addon" goto addon
if /i "%~1"=="uninstall" (call :uninstall & exit /b)

:menu
cls
echo  Vetted - updater
echo  ================
echo.
schtasks /Query /TN "%TASK%" >nul 2>&1 && (
  if exist "%AUTOADDON%" (echo  Hourly update: Mythic+ data and addon) else (echo  Hourly update: Mythic+ data only)
) || (echo  Hourly update: not installed)
call :writable || (echo  Note: Windows protects this folder - close this and run it as administrator.)
echo.
echo   1. Hourly update: Mythic+ data and addon (new versions install by themselves)
echo   2. Hourly update: Mythic+ data only
echo   3. Update the Mythic+ data now
echo   4. Update the addon to the newest version now
echo   5. Turn off the hourly update
echo   6. Exit
echo.
choice /C 123456 /N /M " Choose 1-6: "
if errorlevel 6 exit /b 0
if errorlevel 5 (call :uninstall & pause & goto menu)
if errorlevel 4 goto addon
if errorlevel 3 (call :update & pause & goto menu)
if errorlevel 2 (call :install data & pause & goto menu)
call :install both & pause & goto menu

rem :install data   - the hourly task downloads the Mythic+ data
rem :install both   - ... and also installs new addon versions (they load at WoW's next start)
:install
echo.
call :ensurewritable || exit /b 1
echo Downloading the newest Mythic+ data...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1"
if errorlevel 1 (
  echo.
  echo The download did not work, so the hourly update was NOT installed.
  echo Check your internet connection and try again.
  exit /b 1
)
schtasks /Create /TN "%TASK%" /SC HOURLY /F /TR "wscript.exe \"%~dp0update-hidden.vbs\"" >nul
if errorlevel 1 (
  echo Could not create the scheduled task.
  exit /b 1
)
if /i "%~1"=="both" (
  echo Hourly update with new addon versions> "%AUTOADDON%"
) else (
  if exist "%AUTOADDON%" del "%AUTOADDON%" >nul 2>&1
)
echo.
if /i "%~1"=="both" (
  echo Installed. Every hour, while you are logged in to Windows, the Mythic+ data is updated
  echo in the background, and a new version of Vetted is installed when there is one.
  echo A new version loads the next time you start WoW.
) else (
  echo Installed. Every hour, while you are logged in to Windows, the Mythic+ data is
  echo updated in the background. In WoW, /reload or log in to load the newest one.
)
echo To stop it, run this file again and choose 5.
exit /b 0

:update
echo.
call :ensurewritable || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1"
exit /b 0

:addon
echo.
call :ensurewritable || (pause & goto menu)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1" -Addon
rem A new version of this file is saved next to it; swap it in and close in one step, since
rem Windows keeps reading a running .cmd from disk.
if exist "%~dp0Vetted Updater.cmd.new" (echo. & echo Done. Run Vetted Updater.cmd again for the new menu. & pause & move /y "%~dp0Vetted Updater.cmd.new" "%~dp0Vetted Updater.cmd" >nul & exit /b 0)
pause
goto menu

:uninstall
echo.
if exist "%AUTOADDON%" del "%AUTOADDON%" >nul 2>&1
schtasks /Query /TN "%TASK%" >nul 2>&1
if errorlevel 1 (
  echo The hourly update is not installed.
  exit /b 0
)
schtasks /Delete /TN "%TASK%" /F >nul
echo Turned off. The data you have stays; it just no longer updates by itself.
exit /b 0

:writable
copy /y nul "%~dp0.vetted-write-test" >nul 2>&1 || exit /b 1
del "%~dp0.vetted-write-test" >nul 2>&1
exit /b 0

:ensurewritable
call :writable && exit /b 0
echo WoW is installed in a folder Windows protects (for example Program Files), so
echo the updater cannot change the addon files.
echo.
echo Close this window, then right-click "Vetted Updater.cmd" and choose
echo "Run as administrator". You can also move WoW out of Program Files.
exit /b 1
