<#
.SYNOPSIS
  Bootstrap Environment-setup on this machine (auto-detect OS folder).
.EXAMPLE
  git clone https://github.com/RobbBrock/Environment-setup.git
  cd Environment-setup
  .\setup.ps1
#>
[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Windows', 'Ubuntu', 'macOS', 'RaspberryPiOS')]
    [string] $OS = 'Auto',
    [switch] $Force
)

$ErrorActionPreference = 'Stop'
$RepoRoot = $PSScriptRoot

function Get-TargetOS {
    if ($OS -ne 'Auto') { return $OS }
    if ($IsWindows -or $env:OS -match 'Windows') { return 'Windows' }
    if ($IsMacOS) { return 'macOS' }
    if (Test-Path '/etc/rpi-issue') { return 'RaspberryPiOS' }
    if (Test-Path '/etc/os-release') {
        $rel = Get-Content '/etc/os-release' -Raw
        if ($rel -match 'Raspberry Pi') { return 'RaspberryPiOS' }
        if ($rel -match 'Ubuntu|Debian') { return 'Ubuntu' }
    }
    return 'Ubuntu'
}

$target = Get-TargetOS
Write-Host "Environment-setup bootstrap -> $target" -ForegroundColor Cyan

switch ($target) {
    'Windows' {
        $script = Join-Path $RepoRoot 'os\windows\setup.ps1'
        if ($Force) { & $script -Force } else { & $script }
    }
    'macOS' {
        $sh = Join-Path $RepoRoot 'os/macos/setup.sh'
        if ($Force) { $env:FORCE = '1' }
        bash $sh
    }
    'RaspberryPiOS' {
        $sh = Join-Path $RepoRoot 'os/raspberry-pi/setup.sh'
        if ($Force) { $env:FORCE = '1' }
        bash $sh
    }
    default {
        $sh = Join-Path $RepoRoot 'os/ubuntu/setup.sh'
        if ($Force) { $env:FORCE = '1' }
        bash $sh
    }
}
