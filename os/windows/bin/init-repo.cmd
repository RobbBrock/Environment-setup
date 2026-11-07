@echo off
setlocal
set "PS1="
if defined ENV_SETUP_ROOT if exist "%ENV_SETUP_ROOT%\shared\bin\init-repo.ps1" set "PS1=%ENV_SETUP_ROOT%\shared\bin\init-repo.ps1"
if not defined PS1 if exist "%USERPROFILE%\.local\bin\init-repo.ps1" set "PS1=%USERPROFILE%\.local\bin\init-repo.ps1"
if not defined PS1 if exist "S:\GitHub\RobbBrock\Environment-setup\shared\bin\init-repo.ps1" set "PS1=S:\GitHub\RobbBrock\Environment-setup\shared\bin\init-repo.ps1"
if not defined PS1 (
  echo init-repo: cannot find init-repo.ps1. Run Environment-setup setup.ps1 first.
  exit /b 1
)
pwsh -NoLogo -NoProfile -File "%PS1%" %*
