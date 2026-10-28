# Auto-generated wrapper so `download-zscout` works without loading $PROFILE
function download-zscout {
    <#
    .SYNOPSIS
      Download the latest (or a given) zSCOUT-image-CM5 release into C:\RaspberryPi and reassemble the multi-part zip.
    .PARAMETER Tag
      Release tag (e.g. v20260916-b589e59). Default: latest.
    .PARAMETER OutDir
      Destination directory. Default: C:\RaspberryPi
    .PARAMETER SkipAssemble
      Only download assets; do not join .part.* into a single zip.
    .EXAMPLE
      download-zscout
    .EXAMPLE
      download-zscout v20260916-b589e59
    .EXAMPLE
      download-zscout -OutDir D:\Images
    #>
    param(
        [Parameter(Position = 0)]
        [string] $Tag = '',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string] $OutDir = 'C:\RaspberryPi',

        [Parameter()]
        [switch] $SkipAssemble
    )

    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        Write-Error 'gh CLI not found on PATH. Install GitHub CLI and auth with: gh auth login'
        return
    }

    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

    if ([string]::IsNullOrWhiteSpace($Tag)) {
        $Tag = gh release view --repo Bulzi-Org/zSCOUT-image-CM5 --json tagName -q .tagName
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($Tag)) {
            Write-Error 'Could not resolve latest release tag for Bulzi-Org/zSCOUT-image-CM5'
            return
        }
    }

    Write-Host "Downloading Bulzi-Org/zSCOUT-image-CM5 $Tag -> $OutDir ..." -ForegroundColor Cyan
    gh release download $Tag --repo Bulzi-Org/zSCOUT-image-CM5 --dir $OutDir --clobber
    if ($LASTEXITCODE -ne 0) {
        Write-Error "gh release download failed (exit $LASTEXITCODE)"
        return
    }

    if ($SkipAssemble) {
        Write-Host "Download finished (SkipAssemble). Files in $OutDir" -ForegroundColor Green
        Get-ChildItem $OutDir -Filter '*zSCOUT-CM5*' | Sort-Object Name | Format-Table Name, Length -AutoSize
        return
    }

    # Only assemble parts for THIS release. Never glob all image_*.part.* in the
    # folder — leftover parts from older tags would be concatenated into a corrupt zip.
    # Prefer stem from downloaded part files that match the release tag hash/date,
    # else from SHA256SUMS zip line, else newest single stem with a complete part set.
    $tagStem = $null
    if ($Tag -match 'v?(\d{8})-([0-9a-fA-F]+)') {
        $tagStem = "$($Matches[1])-$($Matches[2])"
    }

    $allParts = @(Get-ChildItem -Path $OutDir -Filter 'image_*-zSCOUT-CM5-lite.zip.part.*' -File -ErrorAction SilentlyContinue)
    $stem = $null
    if ($tagStem) {
        $tagged = @($allParts | Where-Object { $_.Name -like "image_$tagStem-zSCOUT-CM5-lite.zip.part.*" })
        if ($tagged.Count -gt 0) {
            $stem = "image_$tagStem-zSCOUT-CM5-lite.zip"
        }
    }
    if (-not $stem) {
        $sumsProbe = Join-Path $OutDir 'SHA256SUMS'
        if (Test-Path $sumsProbe) {
            $zipLine = Get-Content $sumsProbe | Where-Object { $_ -match 'image_\S+-zSCOUT-CM5-lite\.zip(\s|$)' -and $_ -notmatch '\.part\.' } | Select-Object -First 1
            if ($zipLine -match '(image_\S+-zSCOUT-CM5-lite\.zip)') {
                $stem = $Matches[1]
            }
        }
    }
    if (-not $stem -and $allParts.Count -gt 0) {
        # Group by stem; pick the stem with the highest part count / newest mtime
        $groups = $allParts | ForEach-Object {
            [pscustomobject]@{
                Part = $_
                Stem = ($_.Name -replace '\.part\.\d+$', '')
            }
        } | Group-Object Stem
        $stem = ($groups | Sort-Object @{e = { $_.Count }; desc = $true }, @{e = { ($_.Group | Measure-Object LastWriteTime -Maximum).Maximum }; desc = $true } | Select-Object -First 1).Name
        Write-Host "Warning: could not bind parts to tag '$Tag'; using stem '$stem'" -ForegroundColor Yellow
    }

    $parts = @()
    if ($stem) {
        $parts = @($allParts |
            Where-Object { $_.Name -like "$stem.part.*" } |
            Sort-Object { if ($_.Name -match '\.part\.(\d+)$') { [int]$Matches[1] } else { 0 } })
    }

    if ($parts.Count -eq 0) {
        $zip = Get-ChildItem -Path $OutDir -Filter 'image_*-zSCOUT-CM5-lite.zip' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '\.part\.' } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($zip) {
            Write-Host "Download finished: $($zip.FullName)" -ForegroundColor Green
        } else {
            Write-Host "Download finished. No zip parts found to assemble in $OutDir" -ForegroundColor Yellow
            Get-ChildItem $OutDir | Sort-Object Name | Format-Table Name, Length -AutoSize
        }
        return
    }

    $outZipName = $stem
    $outZip = Join-Path $OutDir $outZipName

    Write-Host "Assembling $($parts.Count) part(s) for $outZipName only (ignoring other release leftovers)..." -ForegroundColor Cyan
    $dest = [System.IO.File]::Create($outZip)
    try {
        foreach ($p in $parts) {
            Write-Host "  + $($p.Name) ($([math]::Round($p.Length / 1MB, 1)) MiB)" -ForegroundColor DarkGray
            $src = [System.IO.File]::OpenRead($p.FullName)
            try {
                $src.CopyTo($dest)
            } finally {
                $src.Dispose()
            }
        }
    } finally {
        $dest.Dispose()
    }

    $sums = Join-Path $OutDir 'SHA256SUMS'
    if (Test-Path $sums) {
        Write-Host 'Verifying SHA256 (zip line in SHA256SUMS)...' -ForegroundColor Cyan
        $line = Get-Content $sums | Where-Object { $_ -match [regex]::Escape($outZipName) -and $_ -notmatch '\.part\.' } | Select-Object -First 1
        if ($line -match '^([A-Fa-f0-9]{64})\s+(\S+)') {
            $expect = $Matches[1].ToLowerInvariant()
            $hash = (Get-FileHash -Algorithm SHA256 -Path $outZip).Hash.ToLowerInvariant()
            if ($hash -eq $expect) {
                Write-Host "SHA256 OK: $outZipName" -ForegroundColor Green
            } else {
                Write-Error "SHA256 MISMATCH for $outZipName`n  expected $expect`n  got      $hash`n  (delete mixed leftover .part.* files in $OutDir and re-run)"
                return
            }
        } else {
            Write-Host 'No matching SHA256SUMS line for assembled zip; skipped verify.' -ForegroundColor Yellow
        }
    }

    Write-Host "Done: $outZip" -ForegroundColor Green
    Write-Host "Next: expand the zip, then flash the .img (Raspberry Pi Imager / Win32DiskImager)." -ForegroundColor DarkGray
}
download-zscout @args