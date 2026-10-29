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
  .    cargo (SKIPPED_NO_CARGO_UPDATE)
```

Only lines like `FAIL <name> (...)` should produce a non-zero exit code.

## Related docs

- [macos-baseline.md](macos-baseline.md)
- [parity-matrix.md](parity-matrix.md)
- [wsl-baseline.md](wsl-baseline.md)
