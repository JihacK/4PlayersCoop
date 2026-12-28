@echo off
setlocal
cd /d "%~dp0"
if not exist "scripts\launch-vodka-coop.ps1" (
    echo Missing scripts\launch-vodka-coop.ps1.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\launch-vodka-coop.ps1" %*
set "rc=%ERRORLEVEL%"
if not "%rc%"=="0" (
    echo.
    echo Co-op exited with code %rc%.
    pause
)
exit /b %rc%
