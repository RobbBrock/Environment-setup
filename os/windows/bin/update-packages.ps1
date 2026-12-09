<#
.SYNOPSIS
    Detects and updates all installed package managers and their packages.
.DESCRIPTION
    Checks for: Scoop, Winget, npm, uv, pip, pipx, Chocolatey, cargo, gem, mise,
    PowerShell 7 (Microsoft.PowerShell via winget), .NET SDKs (stable majors + Preview
    via winget when installed), Copilot CLI, Grok Build.
    uv is self-updated first (before tool upgrades) so later uv commands use the newest binary.
    PowerShell: explicit winget upgrade of Microsoft.PowerShell (+ Preview if installed);
    upgrade --all alone often skips or no-ops the MSIX build without an exact --id pass.
    .NET: each stable major via Microsoft.DotNet.SDK.<N>; any installed prerelease also
    refreshes Microsoft.DotNet.SDK.Preview (install fallback for VS/ARP registrations).
    DotNet / PowerShell winget calls pin --source winget (skip flaky msstore) and retry timeouts.
#>

function Write-Section([string]$Name) {
    Write-Host "`n$('─' * 50)" -ForegroundColor DarkGray
    Write-Host "  $Name" -ForegroundColor Cyan
    Write-Host ('─' * 50) -ForegroundColor DarkGray
}

function Get-NpmGlobalVersions {
    $map = [ordered]@{}
    $raw = npm list --global --depth=0 --json 2>$null
    if (-not $raw) { return $map }
    try {
        $json = $raw | ConvertFrom-Json
    } catch {
        return $map
    }
    if ($json.dependencies) {
        foreach ($prop in $json.dependencies.PSObject.Properties) {
            $map[$prop.Name] = [string]$prop.Value.version
        }
    }
    return $map
}

function Test-UvLockError([string]$Text) {
    return $Text -match 'os error 32|cannot access the file because it is being used'
}

$results = [ordered]@{}

# ── uv self-update (before any uv tool upgrades / other managers) ───────────────
if (Get-Command uv -ErrorAction SilentlyContinue) {
    Write-Section 'uv (self-update)'
    $selfUpdateOk = $false
    $maxAttempts = 3
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        $uvSelfOut = & uv self update 2>&1
        $uvSelfOut | ForEach-Object { Write-Host $_ }
        $uvSelfText = ($uvSelfOut | Out-String)
        $uvSelfCode = $LASTEXITCODE

        if ($uvSelfCode -eq 0 -and -not (Test-UvLockError $uvSelfText)) {
            $selfUpdateOk = $true
            break
        }

        if (Test-UvLockError $uvSelfText) {
            if ($attempt -lt $maxAttempts) {
                Write-Warning "uv.exe is locked (attempt $attempt/$maxAttempts). Retrying in 2s..."
                Start-Sleep -Seconds 2
                continue
            }
            Write-Warning "uv self-update failed: uv.exe still locked after $maxAttempts attempts."
        } elseif ($uvSelfCode -ne 0) {
            Write-Warning "uv self-update exited with code $uvSelfCode."
            break
        }
    }
    $results['uv self-update'] = if ($selfUpdateOk) { 'OK' } else { 'FAILED' }
}

# ── Scoop ──────────────────────────────────────────────────────────────────────
if (Get-Command scoop -ErrorAction SilentlyContinue) {
    Write-Section 'Scoop'
    try {
        scoop update
        scoop update *
        scoop cleanup *
        $results['Scoop'] = 'OK'
    } catch { $results['Scoop'] = 'FAILED'; Write-Warning "Scoop: $_" }
}

# ── Winget ─────────────────────────────────────────────────────────────────────
if (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Section 'Winget'
    try {
        winget upgrade --all --include-unknown --accept-package-agreements --accept-source-agreements
        $results['Winget'] = 'OK'
    } catch { $results['Winget'] = 'FAILED'; Write-Warning "Winget: $_" }
}

# ── PowerShell 7 (explicit winget id — MSIX often missed by upgrade --all) ──────
if (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Section 'PowerShell (winget)'
    try {
        # Same benign / transient codes as the .NET winget block below.
        $pwshWingetBenignCodes = @(-1978335189, -1978335212)
        $pwshWingetTransientCodes = @(-2147012894) # ERROR_INTERNET_TIMEOUT (0x80072EE2)

        function Test-PwshWingetAlreadyCurrent([string]$Text) {
            return $Text -match '(?i)no available upgrade|no applicable upgrade|no newer package|already (installed|up[- ]to[- ]date)'
        }

        function Test-PwshWingetNotRegistered([string]$Text) {
            return $Text -match '(?i)no installed package found matching input criteria'
        }

        function Test-PwshWingetTransientFailure([int]$Code, [string]$Text) {
            if ($pwshWingetTransientCodes -contains $Code) { return $true }
            return $Text -match '(?i)operation timed out|WinHttpSendRequest:\s*12002|0x80072ee2|failed when searching source|the server name or address could not be resolved|internet timeout'
        }

        function Test-PwshWingetPackagePresent([string]$PackageId) {
            $listOut = & winget list --id $PackageId --exact --source winget 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) { return $false }
            if ($listOut -match '(?i)no installed package found') { return $false }
            # Header-only output still contains the id string in the command echo on some builds;
            # require a data row: id appears after the dashed separator line.
            return $listOut -match [regex]::Escape($PackageId)
        }

        function Update-WingetPowerShell([string]$PackageId, [string]$Label) {
            Write-Host "  Upgrading $PackageId ($Label)…" -ForegroundColor Cyan
            $maxAttempts = 3

            for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
                $upgradeOut = & winget upgrade --id $PackageId --exact --source winget --accept-package-agreements --accept-source-agreements 2>&1
                $upgradeOut | ForEach-Object { Write-Host $_ }
                $upgradeCode = $LASTEXITCODE
                $upgradeText = ($upgradeOut | Out-String)
                $notRegistered = Test-PwshWingetNotRegistered $upgradeText

                if ((($upgradeCode -eq 0) -or (Test-PwshWingetAlreadyCurrent $upgradeText) -or ($pwshWingetBenignCodes -contains $upgradeCode)) -and -not $notRegistered) {
                    return $true
                }
                if ($notRegistered) {
                    Write-Host "  $PackageId not registered with winget; trying install…" -ForegroundColor Yellow
                    break
                }

                if (Test-PwshWingetTransientFailure -Code $upgradeCode -Text $upgradeText) {
                    if ($attempt -lt $maxAttempts) {
                        Write-Warning "Transient winget error for $PackageId (attempt $attempt/$maxAttempts, exit $upgradeCode). Retrying in 3s…"
                        Start-Sleep -Seconds 3
                        continue
                    }
                    Write-Warning "winget upgrade still transient-failing after $maxAttempts attempts (exit $upgradeCode); trying install fallback."
                    break
                }

                break
            }

            Write-Host "  winget upgrade exit $upgradeCode; trying winget install --id $PackageId --source winget" -ForegroundColor Yellow
            for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
                $installOut = & winget install --id $PackageId --exact --source winget --accept-package-agreements --accept-source-agreements 2>&1
                $installOut | ForEach-Object { Write-Host $_ }
                $installCode = $LASTEXITCODE
                $installText = ($installOut | Out-String)
                $installOk = ($installCode -eq 0) -or (
                    $pwshWingetBenignCodes -contains $installCode
                ) -or (
                    Test-PwshWingetAlreadyCurrent $installText
                ) -or (
                    $installText -match '(?i)successfully installed'
                )
                if ($installOk) { return $true }

                if (Test-PwshWingetTransientFailure -Code $installCode -Text $installText) {
                    if ($attempt -lt $maxAttempts) {
                        Write-Warning "Transient winget install error for $PackageId (attempt $attempt/$maxAttempts, exit $installCode). Retrying in 3s…"
                        Start-Sleep -Seconds 3
                        continue
                    }
                }
                Write-Warning "Failed to upgrade/install $PackageId (exit $installCode)."
                return $false
            }
            Write-Warning "Failed to upgrade/install $PackageId after retries."
            return $false
        }

        $pwshPackages = [System.Collections.Generic.List[object]]::new()
        # Always ensure stable PowerShell is current (install if missing).
        [void]$pwshPackages.Add([pscustomobject]@{ Id = 'Microsoft.PowerShell'; Label = 'stable'; Required = $true })
        if (Test-PwshWingetPackagePresent 'Microsoft.PowerShell.Preview') {
            [void]$pwshPackages.Add([pscustomobject]@{ Id = 'Microsoft.PowerShell.Preview'; Label = 'preview'; Required = $false })
        }

        $allPwshOk = $true
        foreach ($pkg in $pwshPackages) {
            if (-not (Update-WingetPowerShell -PackageId $pkg.Id -Label $pkg.Label)) {
                if ($pkg.Required) { $allPwshOk = $false }
                else { Write-Warning "Optional $($pkg.Id) upgrade failed; continuing." }
            }
        }

        # Report resolved pwsh path for operators (OpenSSH DefaultShell / PATH checks).
        $pwshCmd = Get-Command pwsh -ErrorAction SilentlyContinue
        if ($pwshCmd) {
            Write-Host "  pwsh on PATH: $($pwshCmd.Source)" -ForegroundColor Green
            try {
                $ver = & pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>$null
                if ($ver) { Write-Host "  pwsh version: $ver" -ForegroundColor Green }
            } catch { }
        } else {
            Write-Host '  note: pwsh not on PATH after winget pass (open a new shell or check App execution aliases).' -ForegroundColor Yellow
        }

        $results['PowerShell'] = if ($allPwshOk) { 'OK' } else { 'FAILED' }
    } catch {
        $results['PowerShell'] = 'FAILED'
        Write-Warning "PowerShell: $_"
    }
}

# ── npm ────────────────────────────────────────────────────────────────────────
if (Get-Command npm -ErrorAction SilentlyContinue) {
    Write-Section 'npm (global)'
    try {
        $npmVersionBefore = ([string](npm --version 2>$null)).Trim()
        $npmBefore = Get-NpmGlobalVersions

        npm install --global --no-fund npm@latest
        npm update --global --no-fund

        $npmVersionAfter = ([string](npm --version 2>$null)).Trim()
        $npmAfter = Get-NpmGlobalVersions

        $npmChanges = [System.Collections.Generic.List[string]]::new()
        if ($npmVersionBefore -and $npmVersionAfter -and $npmVersionBefore -ne $npmVersionAfter) {
            $npmChanges.Add("npm (cli) $npmVersionBefore -> $npmVersionAfter")
        }

        foreach ($name in $npmAfter.Keys) {
            if (-not $npmBefore.Contains($name)) {
                $npmChanges.Add("$name (new) $($npmAfter[$name])")
            } elseif ($npmBefore[$name] -ne $npmAfter[$name]) {
                $npmChanges.Add("$name $($npmBefore[$name]) -> $($npmAfter[$name])")
            }
        }
        foreach ($name in $npmBefore.Keys) {
            if (-not $npmAfter.Contains($name)) {
                $npmChanges.Add("$name (removed) $($npmBefore[$name])")
            }
        }

        if ($npmChanges.Count -gt 0) {
            Write-Host '  Updated packages:' -ForegroundColor Green
            foreach ($change in $npmChanges) {
                Write-Host "    • $change"
            }
        } else {
            Write-Host '  All global packages up to date.' -ForegroundColor Green
        }

        $results['npm'] = 'OK'
    } catch { $results['npm'] = 'FAILED'; Write-Warning "npm: $_" }
}

# ── uv tools (after self-update so upgrades run on the newest uv) ──────────────
if (Get-Command uv -ErrorAction SilentlyContinue) {
    Write-Section 'uv (tools)'
    try {
        & uv tool upgrade --all
        if ($LASTEXITCODE -ne 0) { throw "uv tool upgrade --all exited with code $LASTEXITCODE" }
        $results['uv tools'] = 'OK'
    } catch { $results['uv tools'] = 'FAILED'; Write-Warning "uv tools: $_" }
}

# ── pip (via python -m pip; avoids SAC-blocked unsigned pip.exe launchers) ────
# Smart App Control blocks setuptools-generated Scripts\pip.exe (unsigned).
# Always invoke through the signed python.exe. Prefer a non-venv python on PATH.
if (Get-Command python -ErrorAction SilentlyContinue) {
    $pySrc = (Get-Command python).Source
    if ($pySrc -notmatch '\\(?:venv|\.venv|penv|\.env)\\') {
        Write-Section 'pip'
        try {
            python -m pip install --upgrade pip
            # Re-assert CMD shims if pip recreated unsigned *.exe launchers
            $pyHome = Split-Path (Resolve-Path $pySrc).Path -Parent
            $scriptsDir = Join-Path $pyHome 'Scripts'
            if (Test-Path $scriptsDir) {
                $pyVer = (& python -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>$null)
                $shimNames = @('pip', 'pip3')
                if ($pyVer) { $shimNames += "pip$pyVer" }
                foreach ($name in $shimNames) {
                    $exe = Join-Path $scriptsDir "$name.exe"
                    if (Test-Path $exe) {
                        $sig = Get-AuthenticodeSignature $exe -ErrorAction SilentlyContinue
                        if ($null -eq $sig -or $sig.Status -ne 'Valid') {
                            $bak = Join-Path $scriptsDir "$name.exe.sac-blocked"
                            if (Test-Path $bak) { Remove-Item $bak -Force -ErrorAction SilentlyContinue }
                            Rename-Item $exe $bak -Force -ErrorAction SilentlyContinue
                            $cmdPath = Join-Path $scriptsDir "$name.cmd"
                            "@echo off`r`n""%~dp0..\python.exe"" -m pip %*" | Set-Content -Path $cmdPath -Encoding ASCII
                        }
                    }
                }
            }
            $outdatedJson = python -m pip list --outdated --format=json 2>$null
            $outdated = if ($outdatedJson) { $outdatedJson | ConvertFrom-Json } else { @() }
            if (@($outdated).Count -gt 0) {
                $outdated | ForEach-Object { python -m pip install --upgrade $_.name }
            } else {
                Write-Host '  All packages up to date.' -ForegroundColor Green
            }
            $results['pip'] = 'OK'
        } catch { $results['pip'] = 'FAILED'; Write-Warning "pip: $_" }
    }
}

# ── pipx ───────────────────────────────────────────────────────────────────────
if (Get-Command pipx -ErrorAction SilentlyContinue) {
    Write-Section 'pipx'
    try {
        pipx upgrade-all
        $results['pipx'] = 'OK'
    } catch { $results['pipx'] = 'FAILED'; Write-Warning "pipx: $_" }
}

# ── Chocolatey ─────────────────────────────────────────────────────────────────
if (Get-Command choco -ErrorAction SilentlyContinue) {
    Write-Section 'Chocolatey'
    try {
        choco upgrade all -y
        $results['Chocolatey'] = 'OK'
    } catch { $results['Chocolatey'] = 'FAILED'; Write-Warning "Chocolatey: $_" }
}

# ── cargo ──────────────────────────────────────────────────────────────────────
if (Get-Command cargo -ErrorAction SilentlyContinue) {
    Write-Section 'cargo'
    try {
        if (Get-Command cargo-install-update -ErrorAction SilentlyContinue) {
            cargo install-update --all
        } else {
            Write-Host '  Tip: run "cargo install cargo-update" to enable cargo package updates.' -ForegroundColor Yellow
        }
        $results['cargo'] = 'OK'
    } catch { $results['cargo'] = 'FAILED'; Write-Warning "cargo: $_" }
}

# ── gem (Ruby) ─────────────────────────────────────────────────────────────────
if (Get-Command gem -ErrorAction SilentlyContinue) {
    Write-Section 'gem (Ruby)'
    try {
        gem update --system
        gem update
        gem cleanup
        $results['gem'] = 'OK'
    } catch { $results['gem'] = 'FAILED'; Write-Warning "gem: $_" }
}

# ── mise ───────────────────────────────────────────────────────────────────────
if (Get-Command mise -ErrorAction SilentlyContinue) {
    Write-Section 'mise'
    try {
        mise self-update --yes
        mise upgrade
        $results['mise'] = 'OK'
    } catch { $results['mise'] = 'FAILED'; Write-Warning "mise: $_" }
}

# ── .NET SDKs (stable majors + Preview via winget) ──────────────────────────────
# Stable majors → Microsoft.DotNet.SDK.<N>. Any installed prerelease/RC also refreshes
# Microsoft.DotNet.SDK.Preview (install fallback when only VS/ARP-registered).
if (Get-Command dotnet -ErrorAction SilentlyContinue) {
    Write-Section '.NET SDKs'
    try {
        $sdkLines = @(dotnet --list-sdks 2>$null)
        if (-not $sdkLines -or $sdkLines.Count -eq 0) {
            Write-Host '  No SDKs reported by dotnet --list-sdks.' -ForegroundColor Yellow
            $results['.NET SDKs'] = 'OK'
        } elseif (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            Write-Warning 'winget not found; cannot upgrade .NET SDKs via package manager.'
            $results['.NET SDKs'] = 'FAILED'
        } else {
            Write-Host '  Installed SDKs:' -ForegroundColor Green
            foreach ($line in $sdkLines) {
                Write-Host "    • $line"
            }

            $stableMajors = [System.Collections.Generic.SortedSet[int]]::new()
            $previewMajors = [System.Collections.Generic.SortedSet[int]]::new()
            $hasPreview = $false
            foreach ($line in $sdkLines) {
                $trim = ([string]$line).Trim()
                if ([string]::IsNullOrWhiteSpace($trim)) { continue }
                # Stable: "9.0.320 [path]" — patch digits then whitespace (no '-' prerelease).
                if ($trim -match '^(\d+)\.\d+\.\d+\s') {
                    [void]$stableMajors.Add([int]$Matches[1])
                } elseif ($trim -match '^(\d+)\.\d+\.\d+-') {
                    [void]$previewMajors.Add([int]$Matches[1])
                    $hasPreview = $true
                }
            }

            if ($stableMajors.Count -gt 0) {
                Write-Host ("  Stable majors: " + (($stableMajors | ForEach-Object { $_ }) -join ', ')) -ForegroundColor Green
            }
            if ($hasPreview) {
                $prevList = ($previewMajors | ForEach-Object { $_ }) -join ', '
                Write-Host "  Preview/RC majors present (will refresh Microsoft.DotNet.SDK.Preview): $prevList" -ForegroundColor Cyan
            }

            if ($stableMajors.Count -eq 0 -and -not $hasPreview) {
                Write-Host '  No recognizable SDK majors; nothing to upgrade.' -ForegroundColor Yellow
                $results['.NET SDKs'] = 'OK'
            } else {
                # winget: 0 = success. Same numeric codes are reused for "already current"
                # and "not installed under this id", so always inspect stdout/stderr text.
                # Pin --source winget: DotNet SDK ids live in the community catalog. Querying
                # all sources also hits msstore, which often times out (WinHttp 12002 /
                # 0x80072ee2 / exit -2147012894) and produces false scare noise.
                $wingetBenignCodes = @(-1978335189, -1978335212)
                $wingetTransientCodes = @(-2147012894) # ERROR_INTERNET_TIMEOUT (0x80072EE2)
                $allOk = $true

                function Test-WingetAlreadyCurrent([string]$Text) {
                    return $Text -match '(?i)no available upgrade|no applicable upgrade|no newer package|already (installed|up[- ]to[- ]date)'
                }

                function Test-WingetNotRegistered([string]$Text) {
                    return $Text -match '(?i)no installed package found matching input criteria'
                }

                function Test-WingetTransientFailure([int]$Code, [string]$Text) {
                    if ($wingetTransientCodes -contains $Code) { return $true }
                    return $Text -match '(?i)operation timed out|WinHttpSendRequest:\s*12002|0x80072ee2|failed when searching source|the server name or address could not be resolved|internet timeout'
                }

                function Update-WingetDotNetSdk([string]$PackageId, [string]$Label) {
                    Write-Host "  Upgrading $PackageId ($Label)…" -ForegroundColor Cyan
                    $maxAttempts = 3
                    $upgradeCode = -1
                    $upgradeText = ''
                    $notRegistered = $false

                    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
                        $upgradeOut = & winget upgrade --id $PackageId --exact --source winget --accept-package-agreements --accept-source-agreements 2>&1
                        $upgradeOut | ForEach-Object { Write-Host $_ }
                        $upgradeCode = $LASTEXITCODE
                        $upgradeText = ($upgradeOut | Out-String)
                        $notRegistered = Test-WingetNotRegistered $upgradeText

                        if ((($upgradeCode -eq 0) -or (Test-WingetAlreadyCurrent $upgradeText)) -and -not $notRegistered) {
                            return $true
                        }
                        if ($notRegistered) { break }

                        if (Test-WingetTransientFailure -Code $upgradeCode -Text $upgradeText) {
                            if ($attempt -lt $maxAttempts) {
                                Write-Warning "Transient winget error for $PackageId (attempt $attempt/$maxAttempts, exit $upgradeCode). Retrying in 3s…"
                                Start-Sleep -Seconds 3
                                continue
                            }
                            Write-Warning "winget upgrade still transient-failing after $maxAttempts attempts (exit $upgradeCode); trying install fallback."
                            break
                        }

                        break
                    }

                    Write-Host "  winget upgrade exit $upgradeCode; trying winget install --id $PackageId --source winget" -ForegroundColor Yellow
                    $installOk = $false
                    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
                        $installOut = & winget install --id $PackageId --exact --source winget --accept-package-agreements --accept-source-agreements 2>&1
                        $installOut | ForEach-Object { Write-Host $_ }
                        $installCode = $LASTEXITCODE
                        $installText = ($installOut | Out-String)
                        $installOk = ($installCode -eq 0) -or (
                            $wingetBenignCodes -contains $installCode
                        ) -or (
                            Test-WingetAlreadyCurrent $installText
                        ) -or (
                            $installText -match '(?i)successfully installed'
                        )
                        if ($installOk) { return $true }

                        if (Test-WingetTransientFailure -Code $installCode -Text $installText) {
                            if ($attempt -lt $maxAttempts) {
                                Write-Warning "Transient winget install error for $PackageId (attempt $attempt/$maxAttempts, exit $installCode). Retrying in 3s…"
                                Start-Sleep -Seconds 3
                                continue
                            }
                        }
                        Write-Warning "Failed to upgrade/install $PackageId (exit $installCode)."
                        return $false
                    }
                    Write-Warning "Failed to upgrade/install $PackageId after retries."
                    return $false
                }

                foreach ($major in $stableMajors) {
                    $packageId = if ($major -eq 3) {
                        'Microsoft.DotNet.SDK.3_1'
                    } else {
                        "Microsoft.DotNet.SDK.$major"
                    }
                    if (-not (Update-WingetDotNetSdk -PackageId $packageId -Label "stable major $major")) {
                        $allOk = $false
                    }
                }

                if ($hasPreview) {
                    if (-not (Update-WingetDotNetSdk -PackageId 'Microsoft.DotNet.SDK.Preview' -Label 'preview/RC channel')) {
                        $allOk = $false
                    }
                }

                Write-Host '  SDKs after update:' -ForegroundColor Green
                foreach ($line in @(dotnet --list-sdks 2>$null)) {
                    Write-Host "    • $line"
                }

                $results['.NET SDKs'] = if ($allOk) { 'OK' } else { 'FAILED' }
            }
        }
    } catch {
        $results['.NET SDKs'] = 'FAILED'
        Write-Warning ".NET SDKs: $_"
    }
}

# ── GitHub Copilot CLI ────────────────────────────────────────────────────────
if (Get-Command copilot -ErrorAction SilentlyContinue) {
    Write-Section 'GitHub Copilot CLI'
    try {
        copilot update
        $results['Copilot CLI'] = 'OK'
    } catch { $results['Copilot CLI'] = 'FAILED'; Write-Warning "Copilot CLI: $_" }
}

# ── Grok Build ────────────────────────────────────────────────────────────────
if (Get-Command grok -ErrorAction SilentlyContinue) {
    Write-Section 'Grok Build'
    try {
        $grokOk = $false
        $grokMaxAttempts = 5
        $grokDl = Join-Path $env:USERPROFILE '.grok\downloads'

        function Install-GrokFromDownloads {
            if (-not (Test-Path $grokDl)) { return $false }
            $candidate = Get-ChildItem $grokDl -File -ErrorAction SilentlyContinue |
                Where-Object {
                    $_.Name -match '^agent-host-.*-windows-x86_64\.exe$' -or
                    $_.Name -match '^agent-host-.*-windows-x86_64\.exe\.[^.]+\.tmp\.exe$'
                } |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
            if (-not $candidate) { return $false }

            $finalName = if ($candidate.Name -match '^(agent-host-.*?-windows-x86_64\.exe)') { $Matches[1] } else { $null }
            if (-not $finalName) { return $false }
            $finalPath = Join-Path $grokDl $finalName

            if ($candidate.FullName -ne $finalPath) {
                $renamed = $false
                for ($r = 1; $r -le 15; $r++) {
                    try {
                        if (Test-Path $finalPath) {
                            Remove-Item -LiteralPath $finalPath -Force -ErrorAction Stop
                        }
                        Move-Item -LiteralPath $candidate.FullName -Destination $finalPath -Force -ErrorAction Stop
                        $renamed = $true
                        break
                    } catch {
                        Start-Sleep -Seconds 2
                    }
                }
                if (-not $renamed) {
                    Write-Warning "Grok Build: could not finalize download $($candidate.Name) (file lock)."
                    return $false
                }
            }

            $verOut = & $finalPath --version 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0 -and $verOut -notmatch 'grok\s+\d') {
                Write-Warning "Grok Build: downloaded binary failed --version check."
                return $false
            }

            $binDir = Join-Path $env:USERPROFILE '.grok\bin'
            foreach ($name in @('grok.exe', 'agent.exe')) {
                $target = Join-Path $binDir $name
                $copied = $false
                for ($c = 1; $c -le 10; $c++) {
                    try {
                        Copy-Item -LiteralPath $finalPath -Destination $target -Force -ErrorAction Stop
                        $copied = $true
                        break
                    } catch {
                        Start-Sleep -Seconds 1
                    }
                }
                if (-not $copied) {
                    Write-Warning "Grok Build: could not replace $name (file lock)."
                    return $false
                }
            }

            # Best-effort metadata sync from the binary version string.
            if ($verOut -match 'public\s+(\d+\.\d+\.\d+)') {
                $pub = $Matches[1]
                $meta = @{
                    version        = $pub
                    stable_version = $pub
                    checked_at     = (Get-Date).ToUniversalTime().ToString('o')
                } | ConvertTo-Json
                Set-Content -Path (Join-Path $env:USERPROFILE '.grok\version.json') -Value $meta -Encoding utf8
                Set-Content -Path (Join-Path $env:USERPROFILE '.grok\.metadata_version') -Value $pub -Encoding utf8 -NoNewline
            }

            Write-Host "  Installed from download: $finalName" -ForegroundColor Green
            & (Join-Path $binDir 'grok.exe') --version 2>&1 | ForEach-Object { Write-Host "  $_" }
            return $true
        }

        for ($attempt = 1; $attempt -le $grokMaxAttempts; $attempt++) {
            $grokOut = & grok update 2>&1
            $grokOut | ForEach-Object { Write-Host $_ }
            $grokCode = $LASTEXITCODE
            $grokText = ($grokOut | Out-String)

            if ($grokCode -eq 0) {
                $grokOk = $true
                break
            }

            $isLock = $grokText -match '(?i)cannot access the file because it is being used by another process|os error 32'
            if ($isLock) {
                Write-Warning "Grok Build update hit a file lock (attempt $attempt/$grokMaxAttempts). Waiting for AV/indexer…"
                Start-Sleep -Seconds (3 * $attempt)
                if (Install-GrokFromDownloads) {
                    $grokOk = $true
                    break
                }
                continue
            }

            Write-Warning "Grok Build update failed (exit $grokCode)."
            break
        }

        if (-not $grokOk) {
            Write-Warning 'Grok Build: trying manual install from leftover downloads…'
            $grokOk = Install-GrokFromDownloads
        }

        $results['Grok Build'] = if ($grokOk) { 'OK' } else { 'FAILED' }
        if (-not $grokOk) {
            Write-Warning 'Grok Build: update failed. Close any running grok/agent processes and retry, or exclude %USERPROFILE%\.grok from real-time AV scanning.'
        }
    } catch {
        $results['Grok Build'] = 'FAILED'
        Write-Warning "Grok Build: $_"
    }
}

# ── Summary ────────────────────────────────────────────────────────────────────
Write-Host "`n$('═' * 50)" -ForegroundColor DarkGray
Write-Host '  Summary' -ForegroundColor White
Write-Host ('═' * 50) -ForegroundColor DarkGray
if ($results.Count -eq 0) {
    Write-Host '  No supported package managers detected.' -ForegroundColor Yellow
} else {
    foreach ($k in $results.Keys) {
        $ok    = $results[$k] -eq 'OK'
        $icon  = if ($ok) { '✓' } else { '✗' }
        $color = if ($ok) { 'Green' } else { 'Red' }
        Write-Host "  $icon $k" -ForegroundColor $color
    }
}
Write-Host ('─' * 50 + "`n") -ForegroundColor DarkGray
