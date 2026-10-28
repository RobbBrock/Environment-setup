#Requires -Version 5.1
<#
.SYNOPSIS
  Pull the latest OmniRoute image and recreate the container (keeps omniroute-data).

.DESCRIPTION
  Matches a typical docker run install:
    diegosouzapw/omniroute:latest
    -p 20128:20128
    -v omniroute-data:/app/data
    --restart unless-stopped
    --stop-timeout 40

.PARAMETER Image
  Image reference to pull/run. Default: diegosouzapw/omniroute:latest

.PARAMETER Name
  Container name. Default: omniroute

.PARAMETER WhatIf
  Show steps without changing anything.

.EXAMPLE
  update-omniroute

.EXAMPLE
  update-omniroute -Image diegosouzapw/omniroute:latest-web
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Image = 'diegosouzapw/omniroute:latest',
    [string]$Name = 'omniroute',
    [string]$Volume = 'omniroute-data',
    [string]$HostPort = '20128',
    [string]$ContainerPort = '20128',
    [int]$StopTimeout = 40
)

$ErrorActionPreference = 'Stop'

function Test-DockerReady {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw 'docker was not found on PATH. Start Docker Desktop and try again.'
    }
    docker info 1>$null 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw 'Docker daemon is not reachable. Start Docker Desktop and try again.'
    }
}

function Invoke-Docker {
    param([Parameter(Mandatory)][string[]]$DockerArgs)
    Write-Host ("+ docker " + ($DockerArgs -join ' ')) -ForegroundColor DarkGray
    & docker @DockerArgs
    if ($LASTEXITCODE -ne 0) {
        throw "docker $($DockerArgs[0]) failed with exit code $LASTEXITCODE"
    }
}

Test-DockerReady

Write-Host "Updating container '$Name' from image '$Image'..." -ForegroundColor Cyan

if ($PSCmdlet.ShouldProcess($Image, 'docker pull')) {
    Invoke-Docker -DockerArgs @('pull', $Image)
}

$existing = docker ps -a --filter "name=^/${Name}$" --format '{{.Names}}' 2>$null
if ($existing -eq $Name) {
    if ($PSCmdlet.ShouldProcess($Name, "docker stop -t $StopTimeout")) {
        # Prefer explicit -t; ignore failure if already stopped
        & docker stop -t $StopTimeout $Name 1>$null 2>$null
    }
    if ($PSCmdlet.ShouldProcess($Name, 'docker rm')) {
        Invoke-Docker -DockerArgs @('rm', $Name)
    }
} else {
    Write-Host "No existing container named '$Name'; will create a new one." -ForegroundColor Yellow
}

$runArgs = @(
    'run', '-d',
    '--name', $Name,
    '--restart', 'unless-stopped',
    '--stop-timeout', "$StopTimeout",
    '-p', "${HostPort}:${ContainerPort}",
    '-v', "${Volume}:/app/data",
    $Image
)

if ($PSCmdlet.ShouldProcess($Name, 'docker run (recreate)')) {
    Invoke-Docker -DockerArgs $runArgs
}

Write-Host ''
Write-Host 'Status:' -ForegroundColor Cyan
& docker ps --filter "name=^/${Name}$" --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
Write-Host ''
Write-Host 'Recent logs:' -ForegroundColor Cyan
& docker logs $Name --tail 30
Write-Host ''
Write-Host "Done. Dashboard: http://localhost:${HostPort}" -ForegroundColor Green
