@echo off
setlocal
REM Launcher for dl-zscout-img (PowerShell 7+)
REM Downloads the latest zSCOUT CM5 image zip into C:\RaspberryPi\

set "SCRIPT=%~dp0dl-zscout-img.ps1"

where pwsh >nul 2>&1
if errorlevel 1 (
  echo error: pwsh not found on PATH. Install PowerShell 7+.
  exit /b 1
)

pwsh -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
exit /b %ERRORLEVEL%
