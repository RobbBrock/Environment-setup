# update-packages false-failure resolution

**Date:** 2026-10-28 / 2026-10-29  
**Repo:** `RobbBrock/Environment-setup`

## Symptoms

| Host | Symptom |
|------|---------|
| WSL Ubuntu | Summary showed `FAIL pip` after a successful run; process exit ≠ 0 |
| macOS | Same pip noise; also `FAIL gem` with `Gem::FilePermissionError` |
| Raspberry Pi | Same pip summary issue once fixed script was deployed |

Log line that looked alarming but was intentional:

```text
system python3: skip global pip upgrades (PEP 668 externally-managed). Use uv/pipx/venv.
```

## Root causes

1. **pip** — `shared/update/python.sh` correctly recorded `pip|SKIPPED_SYSTEM` when not in a venv (Debian/Ubuntu/Pi PEP 668 / externally managed CPython). The **summary printers** in `os/*/bin/update-packages` only treated `OK` as success and mapped every other status to **FAIL**.
2. **gem (macOS)** — `shared/update/devtools.sh` always ran `gem update --system` / `gem update`. Homebrew Ruby under `/usr/local/lib/ruby/gems/...` can exist without write access to `plugins` (or related dirs), producing a real permission error that failed the whole script.

## Fixes

| Change | Location |
|--------|----------|
| Summary treats `SKIP*`, `MISSING`, `SKIPPED*` as neutral (`. status`) and does **not** set fail | `os/ubuntu/bin/update-packages`, `os/macos/bin/update-packages`, `os/raspberry-pi/bin/update-packages` (aligned with `shared/update/lib.sh`) |
| gem checks gem-home writability and handles permission errors from update commands as `SKIPPED_NOT_WRITABLE`; other update errors remain failures | `shared/update/devtools.sh` |

## Verification

| Platform | Result |
|----------|--------|
| Windows | Full `update-packages.ps1` — exit 0; pip OK (SAC-safe path) |
| WSL | exit 0; `. pip (SKIPPED_SYSTEM)` |
| Raspberry Pi | exit 0; `. pip (SKIPPED_SYSTEM)`; pipx OK |
| macOS | Bounded live verification on 2026-10-29 returned **exit 0**: pip `SKIPPED_SYSTEM`, cargo `SKIPPED_NO_CARGO_UPDATE`, gem `SKIPPED_NOT_WRITABLE`; npm and VS Code/Copilot/Grok CLIs OK. `brew update` ran, but upgrade/cleanup were excluded to avoid lengthy source builds. The full updater was restored afterward. |

## Expected summary shapes

```text
  OK   APT
  OK   uv tools
  .    pip (SKIPPED_SYSTEM)
  .    gem (SKIPPED_NOT_WRITABLE)   # when applicable
  .    cargo (SKIPPED_NO_CARGO_UPDATE)   # only if cargo-update install failed
  OK   Rust toolchain
  OK   cargo
```

Only lines like `FAIL <name> (...)` should produce a non-zero exit code.

## 2026-11-07 WSL follow-up

Additional failures seen on WSL after the summary/SKIP work:

1. **CRLF in shared loaders** — `shared/update/load-all.sh` (and `dotnet.sh`) had Windows CRLF line endings. Bash then failed with `syntax error near unexpected token $\'do\r\'` and never ran uv/pipx/cargo/.NET modules. Fixed by converting those scripts to LF and expanding `.gitattributes` so `shared/update/*` and Unix `os/*/bin/*` stay LF on checkout.
2. **Warp apt `NO_PUBKEY 5AC01A19A09FA9A6`** — Warp rotated its Linux signing subkey. `os/ubuntu/bin/update-packages` (and the Pi updater) now refresh `https://releases.warp.dev/linux/keys/warp.asc` into the common keyring paths when a Warp apt source is configured, before `apt-get update`.

After pulling, re-run Ubuntu/WSL setup (or copy `os/ubuntu/bin/update-packages` to `~/.local/bin/update-packages`) so the installed command picks up the key refresh.

## 2026-11-08 macOS .NET dual-install / PATH mismatch

Symptoms after `update-packages`:

- `dotnet-install.sh` targeted root-owned `/usr/local/share/dotnet` (from `/etc/paths.d/dotnet`), hit `Permission denied`, then fell back to `~/.dotnet` successfully.
- Summary still printed `OK .NET SDKs`, but `dotnet --list-sdks` kept listing the **stale machine** SDKs because PATH still preferred `/usr/local/share/dotnet`.

Fixes:

| Change | Location |
|--------|----------|
| Choose a writable install dir **before** running `dotnet-install.sh`; activate `DOTNET_ROOT` + PATH after user-location installs; list SDKs from that root | `shared/update/dotnet.sh` |
| Prepend `$HOME/.dotnet` (and `tools`) so the user install wins over `/etc/paths.d/dotnet` | `os/macos/profile/zshrc`, `os/macos/profile/bashrc` |
| Same prepend preference on Ubuntu/Pi profiles | `os/ubuntu/profile/bashrc`, `os/raspberry-pi/profile/bashrc` |

After pull on macOS, re-run setup or copy the updated `zshrc` to `~/.zshrc` and open a new shell.

## 2026-11-09 Windows .NET Preview winget / msstore timeout

Symptoms during `update-packages` .NET section:

```text
Upgrading Microsoft.DotNet.SDK.Preview (preview/RC channel)…
Failed when searching source: msstore
WinHttpSendRequest: 12002: The operation timed out
0x80072ee2 / exit -2147012894
winget upgrade exit …; trying winget install --id Microsoft.DotNet.SDK.Preview
No available upgrade found.
```

Root cause: winget searched **all** sources. `Microsoft.DotNet.SDK.*` packages live in the **winget** community catalog; the parallel **msstore** probe often times out. SDKs were already current (install fallback reported no upgrade), but the timeout looked like a real .NET failure and the summary still printed OK after fallback.

Fix in `os/windows/bin/update-packages.ps1`:

- Pin DotNet `winget upgrade` / `install` to `--source winget` (skip msstore).
- Retry transient network/timeout failures (up to 3 attempts) before install fallback / FAIL.

After pull, re-run Windows setup or copy `os/windows/bin/update-packages.ps1` to the installed `update-packages` location so the next run picks up the fix.

## 2026-12-01 Windows PowerShell winget skip under upgrade --all

Symptoms: `update-packages` ran Winget successfully but **PowerShell stayed on an older build** (or stayed MSIX-only) even though `winget upgrade --id Microsoft.PowerShell` would move it forward.

Root cause: `winget upgrade --all` frequently **skips or no-ops** the `Microsoft.PowerShell` MSIX package without an exact `--id` pass. Store/msstore noise can also mask DotNet-style timeouts when sources are not pinned.

Fix in `os/windows/bin/update-packages.ps1`:

- After the general Winget section, run an explicit **PowerShell (winget)** section.
- `winget upgrade --id Microsoft.PowerShell --exact --source winget` with install fallback, benign exit codes, and transient retries (same pattern as .NET SDKs).
- If `Microsoft.PowerShell.Preview` is installed, upgrade it too (optional; failure does not fail the summary).
- General Winget pass gains `--include-unknown`.

After pull, re-run Windows setup or copy `update-packages.ps1` / `.cmd` into `~/.local/bin`.

## Related docs

- [macos-baseline.md](macos-baseline.md)
- [parity-matrix.md](parity-matrix.md)
- [wsl-baseline.md](wsl-baseline.md)
