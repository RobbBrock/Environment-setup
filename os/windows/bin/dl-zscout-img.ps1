#!/usr/bin/env pwsh
<#
.SYNOPSIS
  Download the latest published zSCOUT CM5 Lite SD image release.

.DESCRIPTION
  Fetches the newest non-draft GitHub Release from Bulzi-Org/zSCOUT-image-CM5,
  verifies SHA256SUMS, reassembles split zip parts when present, and writes the
  complete image zip to C:\RaspberryPi\.

.NOTES
  Requires: gh (authenticated), PowerShell 7+
  Usage:    dl-zscout-img
            dl-zscout-img.cmd
#>

[CmdletBinding()]
param(
    # Override output directory (default: C:\RaspberryPi)
    [string] $OutDir = 'C:\RaspberryPi',

    # Override repo (org/name)
    [string] $Repo = 'Bulzi-Org/zSCOUT-image-CM5',

    # Keep downloaded parts / work files after success
    [switch] $KeepWork
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Write-Step([string] $Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Assert-Command([string] $Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command not found on PATH: $Name"
    }
}

function Get-LatestReleaseTag {
    param([string] $RepoName)

    # Prefer the release marked latest; fall back to newest published non-draft.
    $viewJson = gh release view --repo $RepoName --json tagName,isDraft,isPrerelease,publishedAt,name 2>$null
    if ($LASTEXITCODE -eq 0 -and $viewJson) {
        $rel = $viewJson | ConvertFrom-Json
        if (-not $rel.isDraft) {
            return [pscustomobject]@{
                Tag         = $rel.tagName
                Name        = $rel.name
                PublishedAt = $rel.publishedAt
                Prerelease  = [bool] $rel.isPrerelease
            }
        }
    }

    $listJson = gh release list --repo $RepoName --limit 20 --json tagName,isDraft,isLatest,isPrerelease,publishedAt,name
    if ($LASTEXITCODE -ne 0) {
        throw "gh release list failed for $RepoName"
    }
    $releases = $listJson | ConvertFrom-Json
    $pick = $releases |
        Where-Object { -not $_.isDraft } |
        Sort-Object {
            if ($_.isLatest) { 0 } else { 1 }
        }, {
            [datetime]$_.publishedAt
        } -Descending |
        Select-Object -First 1

    if (-not $pick) {
        throw "No published (non-draft) releases found for $RepoName"
    }

    return [pscustomobject]@{
        Tag         = $pick.tagName
        Name        = $pick.name
        PublishedAt = $pick.publishedAt
        Prerelease  = [bool] $pick.isPrerelease
    }
}

function Test-GnuSha256Sums {
    param(
        [Parameter(Mandatory)] [string] $SumsPath,
        [Parameter(Mandatory)] [string] $Directory,
        [switch] $IgnoreMissing
    )

    if (-not (Test-Path -LiteralPath $SumsPath)) {
        throw "SHA256SUMS not found: $SumsPath"
    }

    $state = @{ Failed = 0; Checked = 0 }
    Get-Content -LiteralPath $SumsPath | ForEach-Object {
        $line = $_.Trim()
        if (-not $line -or $line.StartsWith('#')) { return }

        # GNU coreutils: "<hash>  <filename>" or "<hash> *<filename>"
        if ($line -notmatch '^(?<hash>[0-9a-fA-F]{64})\s+\*?(?<name>\S+)\s*$') {
            Write-Warning "Skipping unparsable SHA256SUMS line: $line"
            return
        }

        $expect = $Matches.hash.ToLowerInvariant()
        $name = $Matches.name
        $path = Join-Path $Directory $name

        if (-not (Test-Path -LiteralPath $path)) {
            if ($IgnoreMissing) {
                Write-Host "SKIP (missing): $name"
                return
            }
            Write-Host "FAIL (missing): $name" -ForegroundColor Red
            $state.Failed++
            return
        }

        $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLowerInvariant()
        $state.Checked++
        if ($actual -ne $expect) {
            Write-Host "FAIL $name" -ForegroundColor Red
            Write-Host "  expected $expect"
            Write-Host "  actual   $actual"
            $state.Failed++
        }
        else {
            Write-Host "OK   $name" -ForegroundColor Green
        }
    }

    if ($state.Failed -gt 0) {
        throw "SHA256 verification failed for $($state.Failed) file(s) ($($state.Checked) checked)"
    }
    if ($state.Checked -eq 0) {
        throw "SHA256SUMS contained no verifiable entries"
    }
}

function Join-BinaryFiles {
    param(
        [Parameter(Mandatory)] [System.IO.FileInfo[]] $Parts,
        [Parameter(Mandatory)] [string] $Destination
    )

    $ordered = $Parts | Sort-Object Name
    if (-not $ordered -or $ordered.Count -eq 0) {
        throw "No parts to concatenate"
    }

    Write-Host "Reassembling $($ordered.Count) part(s) -> $Destination"
    $destStream = [System.IO.File]::Create($Destination)
    try {
        foreach ($part in $ordered) {
            Write-Host ("  + {0} ({1:N1} MiB)" -f $part.Name, ($part.Length / 1MB))
            $src = [System.IO.File]::OpenRead($part.FullName)
            try {
                $src.CopyTo($destStream)
            }
            finally {
                $src.Dispose()
            }
        }
    }
    finally {
        $destStream.Dispose()
    }
}

# --- main --------------------------------------------------------------------

Assert-Command gh

if (-not (Test-Path -LiteralPath $OutDir)) {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
}

Write-Step "Resolving latest release for $Repo"
$release = Get-LatestReleaseTag -RepoName $Repo
$tag = $release.Tag
Write-Host "Tag:         $tag"
Write-Host "Name:        $($release.Name)"
Write-Host "Published:   $($release.PublishedAt)"
Write-Host "Prerelease:  $($release.Prerelease)"

$work = Join-Path $OutDir ".work\$tag"
if (Test-Path -LiteralPath $work) {
    Remove-Item -LiteralPath $work -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $work | Out-Null

Write-Step "Downloading assets to $work"
Push-Location $work
try {
    gh release download $tag --repo $Repo --clobber --dir $work
    if ($LASTEXITCODE -ne 0) {
        throw "gh release download failed (exit $LASTEXITCODE)"
    }

    Get-ChildItem -LiteralPath $work -File |
        Sort-Object Name |
        Format-Table Name, @{ N = 'MiB'; E = { [math]::Round($_.Length / 1MB, 1) } } -AutoSize |
        Out-Host

    $sums = Join-Path $work 'SHA256SUMS'
    $parts = @(Get-ChildItem -LiteralPath $work -File -Filter 'image_*.zip.part.*' -ErrorAction SilentlyContinue)
    $existingZips = @(Get-ChildItem -LiteralPath $work -File -Filter 'image_*.zip' -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '\.part\.' })

    $zipPath = $null

    if ($parts.Count -gt 0) {
        Write-Step "Verifying part digests (ignore full zip until reassembly)"
        Test-GnuSha256Sums -SumsPath $sums -Directory $work -IgnoreMissing

        # Derive full zip name: image_....zip.part.00 -> image_....zip
        $sample = ($parts | Select-Object -First 1).Name
        if ($sample -notmatch '^(?<base>.+\.zip)\.part\.\d+$') {
            throw "Unexpected part name: $sample"
        }
        $zipName = $Matches.base
        $zipPath = Join-Path $work $zipName

        Write-Step "Reassembling split zip"
        Join-BinaryFiles -Parts $parts -Destination $zipPath

        Write-Step "Verifying full SHA256SUMS (including reassembled zip)"
        Test-GnuSha256Sums -SumsPath $sums -Directory $work
    }
    elseif ($existingZips.Count -gt 0) {
        $zipPath = $existingZips[0].FullName
        Write-Step "Single zip asset present (no split parts)"
        Write-Host $zipPath
        if (Test-Path -LiteralPath $sums) {
            Write-Step "Verifying SHA256SUMS"
            Test-GnuSha256Sums -SumsPath $sums -Directory $work
        }
        else {
            Write-Warning "No SHA256SUMS in release; skipping checksum verification"
        }
    }
    else {
        throw "Release $tag has neither image_*.zip nor image_*.zip.part.* assets"
    }

    $finalZip = Join-Path $OutDir ([System.IO.Path]::GetFileName($zipPath))
    Write-Step "Publishing reassembled zip to $finalZip"
    Copy-Item -LiteralPath $zipPath -Destination $finalZip -Force

    # Also copy companion files useful for flashing / verify
    foreach ($extra in @('SHA256SUMS', '*.bmap')) {
        Get-ChildItem -LiteralPath $work -File -Filter $extra -ErrorAction SilentlyContinue |
            ForEach-Object {
                $dest = Join-Path $OutDir $_.Name
                Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
                Write-Host "Copied $($_.Name) -> $dest"
            }
    }

    $finalHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $finalZip).Hash.ToLowerInvariant()
    $finalItem = Get-Item -LiteralPath $finalZip

    Write-Step "Done"
    Write-Host "Release:  $tag"
    Write-Host "Zip:      $($finalItem.FullName)"
    Write-Host "Size:     $([math]::Round($finalItem.Length / 1GB, 2)) GiB ($($finalItem.Length) bytes)"
    Write-Host "SHA256:   $finalHash"
    Write-Host ""
    Write-Host "Flash with Raspberry Pi Imager -> Use custom -> select the zip above." -ForegroundColor Yellow
}
finally {
    Pop-Location
    if (-not $KeepWork -and (Test-Path -LiteralPath $work)) {
        Write-Step "Cleaning work directory $work"
        Remove-Item -LiteralPath $work -Recurse -Force
    }
    elseif ($KeepWork) {
        Write-Host "Work files kept at $work"
    }
}
