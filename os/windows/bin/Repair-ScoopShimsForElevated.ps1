<#
.SYNOPSIS
  Make Scoop shims work under elevated Windows OpenSSH sessions.

.DESCRIPTION
  Admin SSH sessions run at High integrity. Scoop "current" junctions created at
  Medium integrity are treated as untrusted mount points, so elevated processes
  cannot traverse them and shims fail with:
    Shim: Could not create process with command '"...\apps\<app>\current\..."'

  This script rewrites every Scoop *.shim under ~/scoop/shims to point at the
  real versioned path (…\apps\<app>\<version>\…) instead of …\current\….

  Optionally (-ResetJunctionsElevated) recreates "current" junctions while
  elevated so traversal works again for tools that still use current.

.PARAMETER App
  Limit rewrite to one app name (e.g. lsd). Default: all shims.

.PARAMETER ResetJunctionsElevated
  Also run `scoop reset *` (must be elevated) to recreate current junctions.

.EXAMPLE
  # Non-elevated is enough for shim path rewrite:
  pwsh -File .\os\windows\bin\Repair-ScoopShimsForElevated.ps1

.EXAMPLE
  # Elevated: rewrite shims + reset junctions
  pwsh -File .\Repair-ScoopShimsForElevated.ps1 -ResetJunctionsElevated
#>
[CmdletBinding()]
param(
    [string] $App,
    [switch] $ResetJunctionsElevated
)

$ErrorActionPreference = 'Stop'

function Test-IsAdministrator {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = [Security.Principal.WindowsPrincipal]::new($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$shimDir = Join-Path $env:USERPROFILE 'scoop\shims'
$appsDir = Join-Path $env:USERPROFILE 'scoop\apps'
if (-not (Test-Path -LiteralPath $shimDir)) {
    throw "Scoop shims not found: $shimDir"
}

function Resolve-VersionedExe {
    param(
        [Parameter(Mandatory)][string] $CurrentPath
    )
    # Map ...\apps\<name>\current\<rest> -> ...\apps\<name>\<latestVersion>\<rest>
    if ($CurrentPath -notmatch '(?i)[\\/]apps[\\/]([^\\/]+)[\\/]current[\\/](.+)$') {
        return $null
    }
    $name = $Matches[1]
    $rest = $Matches[2]
    $appRoot = Join-Path $appsDir $name
    if (-not (Test-Path -LiteralPath $appRoot)) { return $null }
    $verDir = Get-ChildItem -LiteralPath $appRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d' -and $_.Name -ne 'current' } |
        Sort-Object {
            $n = $_.Name
            try { [version]($n -replace '[^\d.].*', '') } catch { [version]'0.0' }
        } -Descending |
        Select-Object -First 1
    if (-not $verDir) { return $null }
    $candidate = Join-Path $verDir.FullName $rest
    if (Test-Path -LiteralPath $candidate) { return $candidate }
    return $null
}

$shimFiles = Get-ChildItem -LiteralPath $shimDir -Filter '*.shim' -File
if ($App) {
    $shimFiles = $shimFiles | Where-Object { $_.BaseName -ieq $App -or $_.Name -like "$App*" }
}

$changed = 0
$skipped = 0
foreach ($shim in $shimFiles) {
    $raw = (Get-Content -LiteralPath $shim.FullName -Raw).Trim()
    if ($raw -notmatch '(?im)^path\s*=\s*"?([^"\r\n]+)"?') {
        $skipped++
        continue
    }
    $path = $Matches[1].Trim()
    if ($path -notmatch '(?i)[\\/]current[\\/]') {
        $skipped++
        continue
    }
    $resolved = Resolve-VersionedExe -CurrentPath $path
    if (-not $resolved) {
        Write-Warning "could not resolve versioned path for $($shim.Name): $path"
        $skipped++
        continue
    }
    if ($resolved -eq $path) {
        $skipped++
        continue
    }
    Set-Content -LiteralPath $shim.FullName -Value "path = `"$resolved`"" -Encoding ascii
    Write-Host "  $($shim.Name) -> $resolved" -ForegroundColor Green
    $changed++
}

Write-Host "Shim rewrite: changed=$changed skipped=$skipped" -ForegroundColor Cyan

if ($ResetJunctionsElevated) {
    if (-not (Test-IsAdministrator)) {
        throw '-ResetJunctionsElevated requires an elevated PowerShell.'
    }
    $env:PATH = "$shimDir;$env:PATH"
    if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
        throw 'scoop not found on PATH'
    }
    Write-Host 'Running scoop reset * (recreate current junctions as elevated)...' -ForegroundColor Cyan
    cmd /c "scoop reset * 2>&1" | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkGray }
    # scoop reset rewrites shims back to current — re-apply versioned paths
    Write-Host 'Re-applying versioned shim paths after scoop reset...' -ForegroundColor Cyan
    if ($App) { & $PSCommandPath -App $App } else { & $PSCommandPath }
}

# Spot-check lsd if present
$lsdShim = Join-Path $shimDir 'lsd.exe'
if (Test-Path -LiteralPath $lsdShim) {
    try {
        $ver = & $lsdShim --version 2>&1 | Out-String
        Write-Host "lsd check: $($ver.Trim())" -ForegroundColor Cyan
    } catch {
        Write-Warning "lsd still failed: $($_.Exception.Message)"
    }
}

Write-Host 'Done. Re-test from elevated SSH: lsd --version ; lsdl' -ForegroundColor Cyan
