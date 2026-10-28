# cleanup-winget-duplicates.ps1
# Removes identified redundant older versions of packages while preserving
# the latest version (and its architecture pair) for each package.

$removals = @(
    # Oh My Posh — keep 29.14.0, remove old
    @{ Id = "JanDeDobbeleer.OhMyPosh"; Version = "26.24.1" }

    # WindowsAppRuntime.1.7 — keep 1.7.9 (x86+x64), remove older
    @{ Id = "Microsoft.WindowsAppRuntime.1.7"; Version = "1.7.8" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.7"; Version = "1.7.7" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.7"; Version = "1.7.6" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.7"; Version = "1.7.5" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.7"; Version = "1.7.4" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.7"; Version = "1.7.3" }

    # WindowsAppRuntime.1.8 — keep 8000.859.21.0 (x86+x64), remove older
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.836.2153.0" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.806.2252.0" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.770.947.0" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.731.1532.0" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.675.1142.0" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.642.119.0" }
    @{ Id = "Microsoft.WindowsAppRuntime.1.8"; Version = "8000.625.330.0" }
)

$success = 0
$failed  = 0
$skipped = 0

foreach ($pkg in $removals) {
    $label = "$($pkg.Id) v$($pkg.Version)"
    Write-Host "`n--- Removing $label ---" -ForegroundColor Cyan

    $result = winget uninstall --id $pkg.Id --version $pkg.Version --silent --accept-source-agreements 2>&1
    $exitCode = $LASTEXITCODE

    if ($exitCode -eq 0) {
        Write-Host "  OK: $label removed." -ForegroundColor Green
        $success++
    }
    elseif ($result -match "did not find|no installed package") {
        Write-Host "  SKIP: $label not found (already removed or version mismatch)." -ForegroundColor Yellow
        $skipped++
    }
    else {
        Write-Host "  FAIL: $label could not be removed (exit $exitCode)." -ForegroundColor Red
        Write-Host "        $result" -ForegroundColor DarkGray
        $failed++
    }
}

Write-Host "`n========== Summary ==========" -ForegroundColor White
Write-Host "  Removed : $success"
Write-Host "  Skipped : $skipped"
Write-Host "  Failed  : $failed"
Write-Host "=============================" -ForegroundColor White
