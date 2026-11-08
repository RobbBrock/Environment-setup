<#
.SYNOPSIS
  Ensure GitHub CLI (gh) is installed and available on PATH.
.DESCRIPTION
  Best-effort helper used by os/windows/setup.ps1 and for manual repair.
  - If gh is already resolvable, prints its path and exits 0.
  - Otherwise installs GitHub.cli via winget when available.
  - Adds common GitHub CLI install dirs to the user PATH when missing.
  - Refreshes the current process PATH from Machine + User env.
.NOTES
  Never throws hard enough to fail setup when -Soft is used (default for setup).
#>
[CmdletBinding()]
param(
    # When set, failures write a yellow note and exit 1 instead of throwing.
    [switch] $Soft
)

$ErrorActionPreference = 'Stop'

function Write-Note {
    param([string] $Message, [string] $Color = 'Yellow')
    Write-Host "  note: $Message" -ForegroundColor $Color
}

function Write-Ok {
    param([string] $Message)
    Write-Host "  $Message" -ForegroundColor Green
}

function Write-Info {
    param([string] $Message)
    Write-Host "  $Message" -ForegroundColor Cyan
}

function Get-GhCommand {
    Get-Command gh -ErrorAction SilentlyContinue
}

function Get-GitHubCliInstallDirs {
    @(
        (Join-Path ${env:ProgramFiles} 'GitHub CLI')
        (Join-Path ${env:LOCALAPPDATA} 'Programs\GitHub CLI')
        (Join-Path $HOME 'scoop\shims')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
}

function Refresh-ProcessPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @()
    foreach ($chunk in @($machine, $user)) {
        if (-not [string]::IsNullOrWhiteSpace($chunk)) {
            $parts += $chunk
        }
    }
    if ($parts.Count -gt 0) {
        $env:Path = ($parts -join ';')
    }
}

function Ensure-UserPathEntry {
    param([Parameter(Mandatory)][string] $Directory)

    if (-not (Test-Path -LiteralPath $Directory)) {
        return $false
    }

    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ([string]::IsNullOrWhiteSpace($userPath)) {
        $userPath = ''
    }

    $existing = $userPath -split ';' | ForEach-Object { $_.Trim().Trim('"') } | Where-Object { $_ }
    $already = $existing | Where-Object { $_.Equals($Directory, [StringComparison]::OrdinalIgnoreCase) }
    if ($already) {
        return $false
    }

    $newPath = if ([string]::IsNullOrWhiteSpace($userPath)) {
        $Directory
    } else {
        "$Directory;$userPath"
    }
    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    return $true
}

function Ensure-GhOnPath {
    Refresh-ProcessPath
    $cmd = Get-GhCommand
    if ($cmd) {
        return $cmd
    }

    $changed = $false
    foreach ($dir in (Get-GitHubCliInstallDirs)) {
        $ghExe = Join-Path $dir 'gh.exe'
        if (-not (Test-Path -LiteralPath $ghExe)) { continue }
        if (Ensure-UserPathEntry -Directory $dir) {
            Write-Ok "added $dir to user PATH"
            $changed = $true
        }
    }

    if ($changed) {
        Refresh-ProcessPath
    }

    return (Get-GhCommand)
}

try {
    $existing = Ensure-GhOnPath
    if ($existing) {
        Write-Ok "gh already installed: $($existing.Source)"
        exit 0
    }

    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        $msg = 'winget not found; install GitHub CLI from https://cli.github.com/ or: winget install --id GitHub.cli -e'
        if ($Soft) {
            Write-Note $msg
            exit 1
        }
        throw $msg
    }

    Write-Info 'ensuring GitHub CLI (gh) via winget GitHub.cli...'
    $wingetArgs = @(
        'install'
        '--id', 'GitHub.cli'
        '-e'
        '--accept-package-agreements'
        '--accept-source-agreements'
        '--disable-interactivity'
    )
    & winget @wingetArgs
    $wingetExit = $LASTEXITCODE

    # winget exit 0 = installed/updated; -1978335189 (0x8A15002B) often means already installed
    if ($wingetExit -ne 0 -and $wingetExit -ne -1978335189) {
        $msg = "winget install GitHub.cli failed with exit code $wingetExit"
        if ($Soft) {
            Write-Note $msg
            exit 1
        }
        throw $msg
    }

    $cmd = Ensure-GhOnPath
    if (-not $cmd) {
        # Last resort: known default install path even if dir listing was empty mid-install
        $fallback = Join-Path ${env:ProgramFiles} 'GitHub CLI'
        if (Ensure-UserPathEntry -Directory $fallback) {
            Write-Ok "added $fallback to user PATH"
        }
        Refresh-ProcessPath
        $cmd = Get-GhCommand
    }

    if ($cmd) {
        Write-Ok "gh installed: $($cmd.Source)"
        try {
            $ver = & gh --version 2>$null | Select-Object -First 1
            if ($ver) { Write-Host "  $ver" -ForegroundColor DarkGray }
        } catch { }
        exit 0
    }

    $msg = 'gh still not on PATH after install; open a new terminal or add "C:\Program Files\GitHub CLI" to user PATH'
    if ($Soft) {
        Write-Note $msg
        exit 1
    }
    throw $msg
}
catch {
    if ($Soft) {
        Write-Note $_.Exception.Message
        exit 1
    }
    throw
}
