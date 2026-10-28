@echo off
setlocal EnableExtensions
set "SCRIPT=%USERPROFILE%\.local\bin\update-omniroute.ps1"
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" (
  "%ProgramFiles%\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
) else (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
)
exit /b %ERRORLEVEL%
