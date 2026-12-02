<#
.SYNOPSIS
  Install/configure Windows OpenSSH Server for Mac/Linux clients alongside WSL.

.DESCRIPTION
  WSL often owns TCP 22. This script configures Windows sshd on port 2022 (override
  with -Port), enables the service, opens the firewall, sets DefaultShell to pwsh,
  and merges public keys into administrators_authorized_keys when the target user
  is in Administrators (required by stock OpenSSH Match Group administrators).

  Run elevated (Administrator). Safe to re-run.

.PARAMETER Port
  Listen port for Windows OpenSSH (default 2022).

.PARAMETER PubKeyFiles
  Optional .pub files to authorize for the current user / administrators_authorized_keys.

.PARAMETER DefaultShell
  Full path to default shell. Default: PowerShell 7 pwsh.exe.

.EXAMPLE
  pwsh -File .\os\windows\bin\Install-OpenSshServer.ps1

.EXAMPLE
  pwsh -File .\Install-OpenSshServer.ps1 -PubKeyFiles @("$env:USERPROFILE\.ssh\id_ed25519.pub", "C:\temp\mac.pub")
#>
[CmdletBinding()]
param(
    [int] $Port = 2022,
    [string[]] $PubKeyFiles = @(),
    [string] $DefaultShell = 'C:\Program Files\PowerShell\7\pwsh.exe'
)

$ErrorActionPreference = 'Stop'

function Test-IsAdministrator {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = [Security.Principal.WindowsPrincipal]::new($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdministrator)) {
    throw 'Install-OpenSshServer.ps1 must run elevated (Run as administrator).'
}

$sshdPath = 'C:\Windows\System32\OpenSSH\sshd.exe'
if (-not (Test-Path -LiteralPath $sshdPath)) {
    Write-Host 'Installing OpenSSH.Server capability...' -ForegroundColor Cyan
    Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' | Out-Null
}
if (-not (Test-Path -LiteralPath $sshdPath)) {
    throw "sshd.exe not found at $sshdPath after capability install."
}

$cfgDir = 'C:\ProgramData\ssh'
New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
$cfg = Join-Path $cfgDir 'sshd_config'
$defaultCfg = 'C:\Windows\System32\OpenSSH\sshd_config_default'
if (-not (Test-Path -LiteralPath $cfg) -and (Test-Path -LiteralPath $defaultCfg)) {
    Copy-Item $defaultCfg $cfg -Force
}

# Host keys
& 'C:\Windows\System32\OpenSSH\ssh-keygen.exe' -A 2>$null | Out-Null
foreach ($k in @('ssh_host_rsa_key', 'ssh_host_ecdsa_key', 'ssh_host_ed25519_key')) {
    $path = Join-Path $cfgDir $k
    if (Test-Path -LiteralPath $path) {
        icacls $path /inheritance:r | Out-Null
        icacls $path /grant 'NT AUTHORITY\SYSTEM:(F)' | Out-Null
        icacls $path /grant 'BUILTIN\Administrators:(F)' | Out-Null
    }
}

# Rewrite Port + HostKey + PubkeyAuthentication (preserve Match block)
$lines = Get-Content -LiteralPath $cfg
$kept = foreach ($line in $lines) {
    if ($line -match '^\s*#?\s*Port\s+') { continue }
    if ($line -match '^\s*Port\s+') { continue }
    if ($line -match '^\s*#?\s*HostKey\s+') { continue }
    if ($line -match '^\s*HostKey\s+') { continue }
    if ($line -match '^\s*#?\s*PubkeyAuthentication\s+') { continue }
    $line
}
$out = [System.Collections.Generic.List[string]]::new()
$inserted = $false
foreach ($line in $kept) {
    if (-not $inserted -and $line -match '^\s*#Port\s+') {
        [void]$out.Add("Port $Port")
        [void]$out.Add('HostKey C:/ProgramData/ssh/ssh_host_rsa_key')
        [void]$out.Add('HostKey C:/ProgramData/ssh/ssh_host_ecdsa_key')
        [void]$out.Add('HostKey C:/ProgramData/ssh/ssh_host_ed25519_key')
        [void]$out.Add('PubkeyAuthentication yes')
        $inserted = $true
    }
    [void]$out.Add($line)
}
if (-not $inserted) {
    $out.Insert(0, 'PubkeyAuthentication yes')
    $out.Insert(0, 'HostKey C:/ProgramData/ssh/ssh_host_ed25519_key')
    $out.Insert(0, 'HostKey C:/ProgramData/ssh/ssh_host_ecdsa_key')
    $out.Insert(0, 'HostKey C:/ProgramData/ssh/ssh_host_rsa_key')
    $out.Insert(0, "Port $Port")
}
# Ensure Match Group administrators block exists
$cfgText = ($out -join "`r`n")
if ($cfgText -notmatch '(?m)^Match Group administrators') {
    $out.Add('')
    $out.Add('Match Group administrators')
    $out.Add('       AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys')
}
Set-Content -LiteralPath $cfg -Value ($out -join "`r`n") -Encoding ascii
Add-Content -LiteralPath $cfg -Value '' -Encoding ascii
& $sshdPath -t -f $cfg
if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    throw "sshd -t failed with exit $LASTEXITCODE"
}

# DefaultShell -> pwsh
if (-not (Test-Path -LiteralPath $DefaultShell)) {
    Write-Warning "DefaultShell not found: $DefaultShell (leaving registry unchanged)"
} else {
    New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
    New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name 'DefaultShell' -Value $DefaultShell -PropertyType String -Force | Out-Null
    Remove-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name 'DefaultShellCommandOption' -ErrorAction SilentlyContinue
    Write-Host "DefaultShell = $DefaultShell" -ForegroundColor Green
}

# Collect pubs
$pubs = [System.Collections.Generic.List[string]]::new()
$defaultPub = Join-Path $env:USERPROFILE '.ssh\id_ed25519.pub'
foreach ($f in (@($defaultPub) + $PubKeyFiles | Select-Object -Unique)) {
    if (-not $f) { continue }
    if (-not (Test-Path -LiteralPath $f)) { Write-Warning "pub missing: $f"; continue }
    $line = ((Get-Content -LiteralPath $f -Raw) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1).Trim()
    if ($line -match '^ssh-') {
        if (-not $pubs.Contains($line)) { [void]$pubs.Add($line) }
    }
}

function Merge-AuthorizedKeys([string]$Path, [string[]]$Keys) {
    $existing = @()
    if (Test-Path -LiteralPath $Path) {
        $existing = Get-Content -LiteralPath $Path | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    }
    $merged = [System.Collections.Generic.List[string]]::new()
    foreach ($e in $existing) { if (-not $merged.Contains($e)) { [void]$merged.Add($e) } }
    foreach ($k in $Keys) { if (-not $merged.Contains($k)) { [void]$merged.Add($k) } }
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Set-Content -LiteralPath $Path -Value ($merged -join "`n") -Encoding ascii
    Add-Content -LiteralPath $Path -Value '' -Encoding ascii
}

if ($pubs.Count -gt 0) {
    $userAk = Join-Path $env:USERPROFILE '.ssh\authorized_keys'
    Merge-AuthorizedKeys $userAk $pubs.ToArray()
    icacls $userAk /inheritance:r | Out-Null
    icacls $userAk /grant:r "$env:USERNAME:(R)" | Out-Null
    icacls $userAk /grant:r 'SYSTEM:(F)' | Out-Null

    $adminAk = Join-Path $cfgDir 'administrators_authorized_keys'
    Merge-AuthorizedKeys $adminAk $pubs.ToArray()
    icacls $adminAk /inheritance:r | Out-Null
    icacls $adminAk /grant 'SYSTEM:(F)' | Out-Null
    icacls $adminAk /grant 'BUILTIN\Administrators:(F)' | Out-Null
    Write-Host "authorized_keys merged ($($pubs.Count) pub(s))" -ForegroundColor Green
}

# Firewall
$ruleName = "OpenSSH-Server-In-TCP-$Port"
if (-not (Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name $ruleName -DisplayName "OpenSSH SSH Server (sshd) port $Port" `
        -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort $Port | Out-Null
} else {
    Enable-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
}

# Service
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
    & $sshdPath install
}
Set-Service sshd -StartupType Automatic
Restart-Service sshd -Force
Start-Sleep -Seconds 1
$svc = Get-Service sshd
if ($svc.Status -ne 'Running') {
    throw "sshd failed to start (status=$($svc.Status)). If port $Port is in use, choose another -Port."
}
$listen = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if (-not $listen) {
    throw "sshd running but not listening on $Port"
}

Write-Host "OpenSSH Server OK on port $Port (Automatic)." -ForegroundColor Cyan
Write-Host "Note: admin accounts are always elevated over Windows OpenSSH (by design)." -ForegroundColor DarkGray
Write-Host "After setup, run Repair-ScoopShimsForElevated.ps1 so scoop tools work in elevated SSH." -ForegroundColor DarkGray
