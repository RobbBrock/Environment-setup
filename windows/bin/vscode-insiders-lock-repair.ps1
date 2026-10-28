# VS Code Insiders updater-lock repair + reinstall
# Run in PowerShell as your normal user (not Admin)

$ErrorActionPreference = "Stop"

Write-Host "1) Stopping VS Code Insiders processes..."
$names = @(
  "Code - Insiders",
  "Code - Insiders Helper",
  "Code - Insiders - Updater"
)
foreach ($n in $names) {
  Get-Process -Name $n -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}

$installDir   = Join-Path $env:LOCALAPPDATA "Programs\Microsoft VS Code Insiders"
$updaterState = Join-Path $env:LOCALAPPDATA "Code - Insiders-updater"

Write-Host "2) Cleaning updater cache/temp..."
if (Test-Path $updaterState) {
  Remove-Item $updaterState -Recurse -Force -ErrorAction SilentlyContinue
}
Get-ChildItem $env:TEMP -Filter "vscode-insiders*" -ErrorAction SilentlyContinue |
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "3) Repairing permissions and attributes..."
if (Test-Path $installDir) {
  cmd /c "attrib -R `"$installDir`" /S /D" | Out-Null
  cmd /c "icacls `"$installDir`" /inheritance:e" | Out-Null
  cmd /c "icacls `"$installDir`" /grant `"$env:USERNAME`":(OI)(CI)F /T" | Out-Null
}

Write-Host "4) Uninstalling existing Insiders (if present)..."
$unins = Join-Path $installDir "unins000.exe"
if (Test-Path $unins) {
  Start-Process -FilePath $unins -ArgumentList "/VERYSILENT", "/NORESTART", "/SUPPRESSMSGBOXES" -Wait
}

Write-Host "5) Removing leftover install folder..."
if (Test-Path $installDir) {
  Remove-Item $installDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "6) Downloading latest Insiders User Installer..."
$installer = Join-Path $env:TEMP "VSCodeUserSetup-Insiders-x64.exe"
Invoke-WebRequest `
  -Uri "https://update.code.visualstudio.com/latest/win32-x64-user/insider" `
  -OutFile $installer

Write-Host "7) Installing Insiders silently..."
Start-Process -FilePath $installer `
  -ArgumentList "/VERYSILENT", "/NORESTART", "/SUPPRESSMSGBOXES", "/SP-" `
  -Wait

Write-Host "8) Launching Insiders..."
$exe = Join-Path $installDir "Code - Insiders.exe"
if (Test-Path $exe) {
  Start-Process -FilePath $exe
  Write-Host "`nDone. If you still get the updater error, disable/allow Controlled Folder Access for Insiders executables."
} else {
  Write-Host "`nInstall completed but executable not found in expected path."
}
