[CmdletBinding()]
param([string]$BusId = '2-6')

# Re-attach the Pi serial USB-UART adapter to WSL via usbipd-win.
# attach/detach do NOT need admin; the one-time 'usbipd bind' does.

if (-not (Get-Command usbipd -ErrorAction SilentlyContinue)) {
    Write-Host "usbipd not found. Install it with: winget install usbipd" -ForegroundColor Red
    exit 1
}

Write-Host "==> Current usbipd state:" -ForegroundColor Cyan
usbipd list

Write-Host "`n==> Detaching $BusId (if attached)..." -ForegroundColor Cyan
usbipd detach --busid $BusId 2>$null
Start-Sleep -Milliseconds 700

Write-Host "==> Attaching $BusId to WSL..." -ForegroundColor Cyan
usbipd attach --wsl --busid $BusId
if ($LASTEXITCODE -ne 0) {
    Write-Host "Attach failed (exit $LASTEXITCODE)." -ForegroundColor Yellow
    Write-Host "If it says the device is not shared/bound, run ONCE in an elevated PowerShell:" -ForegroundColor Yellow
    Write-Host "    usbipd bind --busid $BusId" -ForegroundColor Yellow
    exit $LASTEXITCODE
}

Write-Host "`n==> Done. New state:" -ForegroundColor Green
usbipd list
Write-Host "`nIn WSL, verify with:  ls -l /dev/ttyUSB*" -ForegroundColor Green
