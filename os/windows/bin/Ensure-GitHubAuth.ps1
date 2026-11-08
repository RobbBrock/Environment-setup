<#
.SYNOPSIS
  Ensure GitHub CLI is authenticated for non-interactive agent use.
.DESCRIPTION
  - If gh auth status succeeds, runs gh auth setup-git and exits 0.
  - Else tries GH_TOKEN / GITHUB_TOKEN from the process env or
    %USERPROFILE%\.config\environment-setup\secrets.env
  - Soft mode never throws; prints notes for one-time browser login.
#>
[CmdletBinding()]
param(
    [switch] $Soft
)

$ErrorActionPreference = 'Stop'

function Write-Note([string] $Message) {
    Write-Host "  note: $Message" -ForegroundColor Yellow
}
function Write-Ok([string] $Message) {
    Write-Host "  $Message" -ForegroundColor Green
}

function Import-SecretsEnv {
    $path = Join-Path $HOME '.config\environment-setup\secrets.env'
    if (-not (Test-Path -LiteralPath $path)) { return }
    Get-Content -LiteralPath $path | ForEach-Object {
        $line = $_.Trim()
        if (-not $line -or $line.StartsWith('#')) { return }
        if ($line -match '^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
            $name = $Matches[1]
            $val = $Matches[2].Trim().Trim('"').Trim("'")
            $existing = [Environment]::GetEnvironmentVariable($name, 'Process')
            if ([string]::IsNullOrEmpty($existing)) {
                [Environment]::SetEnvironmentVariable($name, $val, 'Process')
            }
        }
    }
}

function Test-GhAuth {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { return $false }
    & gh auth status -h github.com 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Invoke-GhSetupGit {
    try {
        & gh auth setup-git -h github.com 2>$null | Out-Null
    } catch { }
}

try {
    Import-SecretsEnv

    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        $msg = 'gh not installed; run Ensure-GitHubCli.ps1 first'
        if ($Soft) { Write-Note $msg; exit 1 }
        throw $msg
    }

    if (Test-GhAuth) {
        $login = (& gh api user -q .login 2>$null)
        if ($login) { Write-Ok "gh already authenticated: $login" }
        else { Write-Ok 'gh already authenticated' }
        Invoke-GhSetupGit
        exit 0
    }

    Write-Host '  ensuring gh authentication...' -ForegroundColor Cyan
    $token = $env:GH_TOKEN
    if ([string]::IsNullOrWhiteSpace($token)) { $token = $env:GITHUB_TOKEN }

    if (-not [string]::IsNullOrWhiteSpace($token)) {
        $token | & gh auth login -h github.com --with-token 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0 -and (Test-GhAuth)) {
            Write-Ok 'gh authenticated via GH_TOKEN/GITHUB_TOKEN'
            Invoke-GhSetupGit
            exit 0
        }
        Write-Note 'GH_TOKEN/GITHUB_TOKEN present but gh auth login --with-token failed'
    }

    $msg = 'gh not logged in. One-time: gh auth login -h github.com -p https -w  (or set GH_TOKEN in secrets.env)'
    if ($Soft) { Write-Note $msg; exit 1 }
    throw $msg
}
catch {
    if ($Soft) {
        Write-Note $_.Exception.Message
        exit 1
    }
    throw
}
