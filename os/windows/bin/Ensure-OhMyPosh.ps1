<#
.SYNOPSIS
  Ensure Oh My Posh has a real, Process.Start-safe binary and a fresh init cache.
.DESCRIPTION
  Best-effort helper used by os/windows/setup.ps1 and for manual repair.

  Oh My Posh from the Microsoft Store / winget AppX path often exposes only a
  0-byte WindowsApps execution alias. `oh-my-posh init pwsh` bakes the resolved
  executable path into Documents\PowerShell\oh-my-posh.init.ps1. If that path
  later disappears (e.g. a former ~/.local/bin copy), prompt load fails with:

    cannot find .../.local/bin/oh-my-posh.exe
    The term 'Set-PoshContext' is not recognized

  This script:
  - Prefers an existing non-zero oh-my-posh.exe on PATH
  - Else copies the real binary from the ohmyposh.cli AppX package into ~/.local/bin
  - Else tries winget install JanDeDobbeleer.OhMyPosh
  - Ensures ~/.local/bin is early on the user PATH
  - Deletes the cached oh-my-posh.init.ps1 so the next profile load regenerates it
.NOTES
  Never throws hard enough to fail setup when -Soft is used (default for setup).
#>
[CmdletBinding()]
param(
    # When set, failures write a yellow note and exit 1 instead of throwing.
    [switch] $Soft,
    # Skip deleting Documents\PowerShell\oh-my-posh.init.ps1
    [switch] $KeepInitCache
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

function Get-PowerShellDocumentsDir {
    $oneDrive = Join-Path $HOME 'OneDrive\Documents\PowerShell'
    if (Test-Path -LiteralPath (Join-Path $HOME 'OneDrive\Documents')) {
        return $oneDrive
    }
    return (Join-Path $HOME 'Documents\PowerShell')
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

function Test-RealOhMyPoshBinary {
    param([Parameter(Mandatory)][string] $Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        # WindowsApps execution aliases are 0-byte reparse points; Process.Start
        # cannot use those paths as FileName. Require a real file payload.
        if ($item.Length -le 0) {
            return $false
        }
        return $true
    } catch {
        return $false
    }
}

function Get-OhMyPoshCommandCandidates {
    $list = [System.Collections.Generic.List[string]]::new()
    foreach ($c in @(Get-Command oh-my-posh -All -ErrorAction SilentlyContinue)) {
        if ($c.Source) {
            [void]$list.Add($c.Source)
        }
    }
    foreach ($p in @(
            (Join-Path $HOME '.local\bin\oh-my-posh.exe')
            (Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin\oh-my-posh.exe')
            (Join-Path ${env:ProgramFiles} 'oh-my-posh\bin\oh-my-posh.exe')
        )) {
        if ($p) {
            [void]$list.Add($p)
        }
    }
    return $list
}

function Find-RealOhMyPoshBinary {
    foreach ($candidate in (Get-OhMyPoshCommandCandidates)) {
        if (Test-RealOhMyPoshBinary -Path $candidate) {
            return $candidate
        }
    }
    return $null
}

function Find-AppxOhMyPoshBinary {
    $pkg = Get-AppxPackage -Name 'ohmyposh.cli' -ErrorAction SilentlyContinue |
        Sort-Object { [version]$_.Version } -Descending |
        Select-Object -First 1
    if (-not $pkg -or [string]::IsNullOrWhiteSpace($pkg.InstallLocation)) {
        return $null
    }
    $exe = Join-Path $pkg.InstallLocation 'oh-my-posh.exe'
    if (Test-RealOhMyPoshBinary -Path $exe) {
        return $exe
    }
    return $null
}

function Install-OhMyPoshViaWinget {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        return $false
    }
    Write-Info 'ensuring Oh My Posh via winget JanDeDobbeleer.OhMyPosh...'
    $wingetArgs = @(
        'install'
        '--id', 'JanDeDobbeleer.OhMyPosh'
        '-e'
        '--accept-package-agreements'
        '--accept-source-agreements'
        '--disable-interactivity'
    )
    & winget @wingetArgs
    $wingetExit = $LASTEXITCODE
    # 0 = ok; -1978335189 often already installed
    if ($wingetExit -ne 0 -and $wingetExit -ne -1978335189) {
        Write-Note "winget install JanDeDobbeleer.OhMyPosh exit $wingetExit"
        return $false
    }
    Refresh-ProcessPath
    return $true
}

function Clear-OhMyPoshInitCache {
    $psDoc = Get-PowerShellDocumentsDir
    $cache = Join-Path $psDoc 'oh-my-posh.init.ps1'
    if (Test-Path -LiteralPath $cache) {
        Remove-Item -LiteralPath $cache -Force -ErrorAction SilentlyContinue
        Write-Ok "cleared Oh My Posh init cache ($cache)"
        return $true
    }
    return $false
}

function Ensure-StableLocalOhMyPosh {
    param([Parameter(Mandatory)][string] $SourceExe)

    $localBin = Join-Path $HOME '.local\bin'
    New-Item -ItemType Directory -Force -Path $localBin | Out-Null
    $dst = Join-Path $localBin 'oh-my-posh.exe'

    $needsCopy = $true
    if (Test-RealOhMyPoshBinary -Path $dst) {
        try {
            $srcInfo = Get-Item -LiteralPath $SourceExe -Force
            $dstInfo = Get-Item -LiteralPath $dst -Force
            if ($srcInfo.Length -eq $dstInfo.Length -and $srcInfo.LastWriteTimeUtc -le $dstInfo.LastWriteTimeUtc) {
                $needsCopy = $false
            }
        } catch {
            $needsCopy = $true
        }
    }

    if ($needsCopy) {
        # Source may already be the stable local path.
        if (-not $SourceExe.Equals($dst, [StringComparison]::OrdinalIgnoreCase)) {
            Copy-Item -LiteralPath $SourceExe -Destination $dst -Force
            Write-Ok "installed stable oh-my-posh.exe -> $dst"
        }
    } else {
        Write-Ok "stable oh-my-posh already present: $dst"
    }

    if (Ensure-UserPathEntry -Directory $localBin) {
        Write-Ok "added $localBin to user PATH"
    }
    Refresh-ProcessPath
    # Prefer local bin for this process when regenerating caches.
    $env:Path = "$localBin;$env:Path"
    return $dst
}

try {
    Refresh-ProcessPath

    $real = Find-RealOhMyPoshBinary
    if (-not $real) {
        $appx = Find-AppxOhMyPoshBinary
        if ($appx) {
            $real = Ensure-StableLocalOhMyPosh -SourceExe $appx
        }
    }

    if (-not $real) {
        [void](Install-OhMyPoshViaWinget)
        $real = Find-RealOhMyPoshBinary
        if (-not $real) {
            $appx = Find-AppxOhMyPoshBinary
            if ($appx) {
                $real = Ensure-StableLocalOhMyPosh -SourceExe $appx
            }
        }
    }

    if (-not $real) {
        $msg = 'oh-my-posh binary not found; install with: winget install --id JanDeDobbeleer.OhMyPosh -e'
        if ($Soft) {
            Write-Note $msg
            exit 1
        }
        throw $msg
    }

    # Always materialize a stable ~/.local/bin copy when the only real binary is AppX/WindowsApps.
    $localBinExe = Join-Path $HOME '.local\bin\oh-my-posh.exe'
    $isLocal = $real.Equals($localBinExe, [StringComparison]::OrdinalIgnoreCase)
    $isAppxTree = $real -like '*\WindowsApps\*'
    if (-not $isLocal) {
        $real = Ensure-StableLocalOhMyPosh -SourceExe $real
    } elseif ($isAppxTree) {
        $real = Ensure-StableLocalOhMyPosh -SourceExe $real
    } else {
        if (Ensure-UserPathEntry -Directory (Join-Path $HOME '.local\bin')) {
            Write-Ok "added $(Join-Path $HOME '.local\bin') to user PATH"
        }
        Refresh-ProcessPath
        $env:Path = "$(Join-Path $HOME '.local\bin');$env:Path"
    }

    try {
        $ver = & $real version 2>$null
        Write-Ok "oh-my-posh ready: $real ($ver)"
    } catch {
        Write-Ok "oh-my-posh ready: $real"
    }

    if (-not $KeepInitCache) {
        [void](Clear-OhMyPoshInitCache)
    }

    exit 0
}
catch {
    if ($Soft) {
        Write-Note $_.Exception.Message
        exit 1
    }
    throw
}
