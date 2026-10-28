<#
.SYNOPSIS
    Self-elevates and empties common Windows Temp folders and SoftwareDistribution\Download.
.DESCRIPTION
    Clears user and system temp locations safely (contents only; folders kept).
    Also clears C:\Windows\SoftwareDistribution\Download (Windows Update download cache).
#>

# ── Self-elevate ──────────────────────────────────────────────────────────────
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    $scriptPath = $MyInvocation.MyCommand.Path
    if (-not $scriptPath) { $scriptPath = $PSCommandPath }
    $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue)?.Source
    if (-not $pwsh) { $pwsh = (Get-Command powershell -ErrorAction SilentlyContinue).Source }
    $args = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scriptPath)
    Start-Process -FilePath $pwsh -Verb RunAs -ArgumentList $args -Wait
    exit $LASTEXITCODE
}

function Write-Section([string]$Name) {
    Write-Host "`n$('─' * 50)" -ForegroundColor DarkGray
    Write-Host "  $Name" -ForegroundColor Cyan
    Write-Host ('─' * 50) -ForegroundColor DarkGray
}

function Clear-FolderContents {
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Label
    )
    if (-not $Label) { $Label = $Path }

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Host "  skip (missing): $Label" -ForegroundColor DarkYellow
        return [pscustomobject]@{ Path = $Label; Status = 'MISSING'; FreedBytes = 0; Errors = 0 }
    }

    $before = 0L
    try {
        $before = [long]((Get-ChildItem -LiteralPath $Path -Force -Recurse -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum).Sum)
    } catch { $before = 0L }

    $errors = 0
    Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
        } catch {
            $errors++
            # In-use files are expected; continue
        }
    }

    $after = 0L
    try {
        $after = [long]((Get-ChildItem -LiteralPath $Path -Force -Recurse -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum).Sum)
    } catch { $after = 0L }

    $freed = [math]::Max(0L, $before - $after)
    $status = if ($errors -eq 0) { 'OK' } else { 'PARTIAL' }
    $color = if ($status -eq 'OK') { 'Green' } else { 'Yellow' }
    $mb = [math]::Round($freed / 1MB, 2)
    Write-Host ("  {0}: {1}  (freed ~{2} MB, errors={3})" -f $status, $Label, $mb, $errors) -ForegroundColor $color
    return [pscustomobject]@{ Path = $Label; Status = $status; FreedBytes = $freed; Errors = $errors }
}

Write-Host "clean-temp (elevated)" -ForegroundColor White
Write-Host "Started: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor DarkGray

# Optional: stop wuauserv briefly so SoftwareDistribution\Download is less locked
$wuStopped = $false
$wu = Get-Service wuauserv -ErrorAction SilentlyContinue
if ($wu -and $wu.Status -eq 'Running') {
    Write-Section 'Windows Update service'
    try {
        Stop-Service wuauserv -Force -ErrorAction Stop
        $wuStopped = $true
        Write-Host '  Stopped wuauserv for download cache cleanup' -ForegroundColor DarkGray
    } catch {
        Write-Host "  Could not stop wuauserv (continuing): $_" -ForegroundColor Yellow
    }
}

$targets = [System.Collections.Generic.List[string]]::new()

# Current user temp env vars
foreach ($p in @($env:TEMP, $env:TMP)) {
    if ($p) { [void]$targets.Add($p) }
}

# Known current-user locations
[void]$targets.Add((Join-Path $env:LOCALAPPDATA 'Temp'))
[void]$targets.Add((Join-Path $env:USERPROFILE 'AppData\Local\Temp'))

# System / Windows temps
[void]$targets.Add($env:SystemRoot + '\Temp')
[void]$targets.Add('C:\Windows\Temp')
[void]$targets.Add('C:\Temp')
[void]$targets.Add('C:\Windows\SoftwareDistribution\Download')

# .NET / IIS / other common machine temps when present
[void]$targets.Add('C:\Windows\Microsoft.NET\Framework\v4.0.30319\Temporary ASP.NET Files')
[void]$targets.Add('C:\Windows\Microsoft.NET\Framework64\v4.0.30319\Temporary ASP.NET Files')
[void]$targets.Add('C:\Windows\ServiceProfiles\NetworkService\AppData\Local\Temp')
[void]$targets.Add('C:\Windows\ServiceProfiles\LocalService\AppData\Local\Temp')
[void]$targets.Add('C:\Windows\SystemTemp')

# All local user profile Temps (requires elevation)
Get-ChildItem 'C:\Users' -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
    $userTemp = Join-Path $_.FullName 'AppData\Local\Temp'
    [void]$targets.Add($userTemp)
}

# Prefetch is NOT cleared (can hurt boot performance); browser caches intentionally omitted

# Deduplicate (case-insensitive, resolve where possible)
$resolved = foreach ($t in $targets) {
    if (-not $t) { continue }
    try {
        if (Test-Path -LiteralPath $t) {
            (Resolve-Path -LiteralPath $t -ErrorAction Stop).Path
        } else {
            $t
        }
    } catch { $t }
}
$unique = $resolved | Sort-Object -Unique

Write-Section 'Targets'
$unique | ForEach-Object { Write-Host "  - $_" -ForegroundColor Gray }

Write-Section 'Cleaning'
$results = foreach ($dir in $unique) {
    Clear-FolderContents -Path $dir
}

if ($wuStopped) {
    Write-Section 'Windows Update service'
    try {
        Start-Service wuauserv -ErrorAction Stop
        Write-Host '  Restarted wuauserv' -ForegroundColor DarkGray
    } catch {
        Write-Host "  Failed to restart wuauserv: $_" -ForegroundColor Yellow
    }
}

Write-Host "`n$('═' * 50)" -ForegroundColor DarkGray
Write-Host '  Summary' -ForegroundColor White
Write-Host ('═' * 50) -ForegroundColor DarkGray
$totalFreed = ($results | Measure-Object -Property FreedBytes -Sum).Sum
$ok = @($results | Where-Object Status -eq 'OK').Count
$partial = @($results | Where-Object Status -eq 'PARTIAL').Count
$missing = @($results | Where-Object Status -eq 'MISSING').Count
Write-Host ("  OK={0}  PARTIAL={1}  MISSING={2}" -f $ok, $partial, $missing)
Write-Host ("  Approx freed: {0} MB" -f ([math]::Round($totalFreed / 1MB, 2))) -ForegroundColor Green
Write-Host ('─' * 50 + "`n") -ForegroundColor DarkGray
