@echo off
setlocal
set "PS1="
if exist "%~dp0Update-GitHub-Repos.ps1" set "PS1=%~dp0Update-GitHub-Repos.ps1"
if not defined PS1 if exist "%USERPROFILE%\.local\bin\Update-GitHub-Repos.ps1" set "PS1=%USERPROFILE%\.local\bin\Update-GitHub-Repos.ps1"
if not defined PS1 if defined ENV_SETUP_ROOT if exist "%ENV_SETUP_ROOT%\os\windows\bin\Update-GitHub-Repos.ps1" set "PS1=%ENV_SETUP_ROOT%\os\windows\bin\Update-GitHub-Repos.ps1"
if not defined PS1 if exist "S:\GitHub\RobbBrock\Environment-setup\os\windows\bin\Update-GitHub-Repos.ps1" set "PS1=S:\GitHub\RobbBrock\Environment-setup\os\windows\bin\Update-GitHub-Repos.ps1"
if not defined PS1 (
  echo Update-GitHub-Repos: cannot find Update-GitHub-Repos.ps1. Run Environment-setup os\windows\setup.ps1 first.
  exit /b 1
)
pwsh.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
