<#
.SYNOPSIS
  Install RobbBrock Environment-setup profiles and bin scripts on Windows.
.DESCRIPTION
  Copies PowerShell profiles and custom ~/.local/bin scripts from this repo.
  Ensures ~/.local/bin is on the user PATH. Does not vendor large third-party
  binaries (uv, claude, etc.) — install those separately (see README).
#>
[CmdletBinding()]
param(
    [switch] $SkipPath,
    [switch] $Force
)

$ErrorActionPreference = 'Stop'
# $PSScriptRoot is os/windows — repo root is two levels up
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not (Test-Path (Join-Path $Root 'shared'))) {
    # fallback if layout differs
    $Root = Split-Path -Parent $PSScriptRoot
}

$WinRoot = $PSScriptRoot
$BinSrc = Join-Path $WinRoot 'bin'
$ProfSrc = Join-Path $WinRoot 'profile'

$LocalBin = Join-Path $HOME '.local\bin'
$PsDoc = Join-Path $HOME 'OneDrive\Documents\PowerShell'
if (-not (Test-Path (Join-Path $HOME 'OneDrive\Documents'))) {
    $PsDoc = Join-Path $HOME 'Documents\PowerShell'
}

Write-Host "Environment-setup Windows install" -ForegroundColor Cyan
Write-Host "  repo os/windows/: $WinRoot"
Write-Host "  profiles -> $PsDoc"
Write-Host "  bin      -> $LocalBin"

New-Item -ItemType Directory -Force -Path $LocalBin | Out-Null
New-Item -ItemType Directory -Force -Path $PsDoc | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $HOME '.config\environment-setup') | Out-Null

# Profiles
$profileMap = @{
    'profile.ps1'                        = (Join-Path $PsDoc 'profile.ps1')
    'Microsoft.PowerShell_profile.ps1'   = (Join-Path $PsDoc 'Microsoft.PowerShell_profile.ps1')
    'my-theme.omp.json'                  = (Join-Path $PsDoc 'my-theme.omp.json')
}
foreach ($name in $profileMap.Keys) {
    $src = Join-Path $ProfSrc $name
    if (-not (Test-Path $src)) { continue }
    $dst = $profileMap[$name]
    if ((Test-Path $dst) -and -not $Force) {
        $bak = "$dst.bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
        Copy-Item $dst $bak -Force
        Write-Host "  backup $dst -> $bak" -ForegroundColor DarkGray
    }
    Copy-Item $src $dst -Force
    Write-Host "  profile $name" -ForegroundColor Green
}

# Bin scripts (skip reference dumps unless Force)
Get-ChildItem $BinSrc -File | ForEach-Object {
    if ($_.Name -match '^(path|orig_system_path)\.txt$') { return }
    Copy-Item $_.FullName (Join-Path $LocalBin $_.Name) -Force
    Write-Host "  bin $($_.Name)" -ForegroundColor Green
}

# Shared portable commands (init-repo, ensure-eza helpers, …)
$SharedBin = Join-Path $Root 'shared\bin'
if (Test-Path -LiteralPath $SharedBin) {
    Get-ChildItem $SharedBin -File | ForEach-Object {
        Copy-Item $_.FullName (Join-Path $LocalBin $_.Name) -Force
        Write-Host "  shared-bin $($_.Name)" -ForegroundColor Green
    }
}

# Secrets example
$secExample = Join-Path $Root 'shared\secrets.env.example'
$secDest = Join-Path $HOME '.config\environment-setup\secrets.env.example'
if (Test-Path $secExample) {
    Copy-Item $secExample $secDest -Force
}

if (-not $SkipPath) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($userPath -notlike "*$LocalBin*") {
        [Environment]::SetEnvironmentVariable('Path', "$LocalBin;$userPath", 'User')
        $env:Path = "$LocalBin;$env:Path"
        Write-Host "  added $LocalBin to user PATH" -ForegroundColor Green
    } else {
        Write-Host "  user PATH already contains .local\bin" -ForegroundColor DarkGray
    }
}

$envCfg = Join-Path $HOME '.config\environment-setup'
New-Item -ItemType Directory -Force -Path $envCfg | Out-Null
"ENV_SETUP_ROOT=$Root" | Set-Content -Path (Join-Path $envCfg 'env.ps1') -Encoding utf8
Write-Host "  wrote env.ps1 (ENV_SETUP_ROOT)" -ForegroundColor Green

# Shared Oh My Posh theme (quick-term) — keep profile theme + config path in sync
$sharedOmp = Join-Path $Root 'shared\oh-my-posh\quick-term.omp.json'
if (Test-Path -LiteralPath $sharedOmp) {
    $ompCfgDir = Join-Path $HOME '.config\oh-my-posh'
    New-Item -ItemType Directory -Force -Path $ompCfgDir | Out-Null
    Copy-Item $sharedOmp (Join-Path $ompCfgDir 'quick-term.omp.json') -Force
    Copy-Item $sharedOmp (Join-Path $ompCfgDir 'config.omp.json') -Force
    Copy-Item $sharedOmp (Join-Path $PsDoc 'my-theme.omp.json') -Force
    Write-Host "  oh-my-posh quick-term theme" -ForegroundColor Green
}

# eza (modern ls) for e / ea / et aliases in PowerShell profile
if (-not (Get-Command eza -ErrorAction SilentlyContinue)) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "  ensuring eza via winget..." -ForegroundColor Cyan
        try {
            winget install --id eza-community.eza -e --accept-package-agreements --accept-source-agreements --disable-interactivity
        } catch {
            Write-Host "  note: winget install eza failed: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  note: install eza with: winget install eza-community.eza" -ForegroundColor Yellow
    }
} else {
    Write-Host "  eza already installed" -ForegroundColor DarkGray
}

# Oh My Posh — stable Process.Start-safe binary + clear stale init cache
$ensureOmp = Join-Path $LocalBin 'Ensure-OhMyPosh.ps1'
if (-not (Test-Path -LiteralPath $ensureOmp)) {
    $ensureOmp = Join-Path $BinSrc 'Ensure-OhMyPosh.ps1'
}
if (Test-Path -LiteralPath $ensureOmp) {
    try {
        & $ensureOmp -Soft
    } catch {
        Write-Host "  note: Ensure-OhMyPosh failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }
} else {
    Write-Host "  note: install oh-my-posh with: winget install --id JanDeDobbeleer.OhMyPosh -e" -ForegroundColor Yellow
}

# GitHub CLI (gh) — required for PR workflow / agent identities
$ensureGh = Join-Path $LocalBin 'Ensure-GitHubCli.ps1'
if (-not (Test-Path -LiteralPath $ensureGh)) {
    $ensureGh = Join-Path $BinSrc 'Ensure-GitHubCli.ps1'
}
if (Test-Path -LiteralPath $ensureGh) {
    try {
        & $ensureGh -Soft
    } catch {
        Write-Host "  note: Ensure-GitHubCli failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }
} else {
    Write-Host "  note: install gh with: winget install --id GitHub.cli -e" -ForegroundColor Yellow
}

# gh authentication for non-interactive agents
$ensureGhAuth = Join-Path $LocalBin 'Ensure-GitHubAuth.ps1'
if (-not (Test-Path -LiteralPath $ensureGhAuth)) {
    $ensureGhAuth = Join-Path $BinSrc 'Ensure-GitHubAuth.ps1'
}
if (Test-Path -LiteralPath $ensureGhAuth) {
    try {
        & $ensureGhAuth -Soft
    } catch {
        Write-Host "  note: Ensure-GitHubAuth failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "Done. Open a new pwsh session to load profiles (do not re-source `$PROFILE inside Warp)." -ForegroundColor Cyan
Write-Host "Optional: copy secrets.env.example to secrets.env and fill values (GH_TOKEN for agents)." -ForegroundColor DarkGray
Write-Host "Third-party tools (install separately if missing): uv, oh-my-posh, git, python, scoop/winget packages." -ForegroundColor DarkGray
Write-Host "Repair helpers: Ensure-OhMyPosh.ps1, Ensure-GitHubCli.ps1, Ensure-GitHubAuth.ps1, ensure-eza, ensure-gh, ensure-gh-auth, ensure-agent-sudo." -ForegroundColor DarkGray
