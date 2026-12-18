# Windows baseline

Primary shell: **PowerShell 7** (`pwsh`) at `C:\Users\robb_`.

## Key tools

| Tool | Typical location / notes |
|------|--------------------------|
| Git for Windows | `C:\Program Files\Git\` — system `http.sslBackend=schannel` |
| Python 3.14 | `C:\Users\robb_\AppData\Local\Programs\Python\Python314\` |
| pip | CMD shims in `Scripts\` → `python -m pip` (see application-control doc) |
| uv | `C:\Users\robb_\.local\bin\uv.exe` (and shims) |
| Scoop / Winget | Used by `update-packages` |
| GitHub CLI (`gh`) | `C:\Program Files\GitHub CLI\gh.exe` — ensured by `os/windows/setup.ps1` / `Ensure-GitHubCli.ps1` |
| npm (global) | Updated via npm section of `update-packages` |
| User bin scripts | `C:\Users\robb_\.local\bin\` |

## update-packages (Windows)

Repo source: `os/windows/bin/update-packages.ps1` (installed copy under `~/.local/bin`).

| File | Role |
|------|------|
| `C:\Users\robb_\.local\bin\update-packages.cmd` | Launcher |
| `C:\Users\robb_\.local\bin\update-packages.ps1` | Implementation |

Typical managers touched (when present):

1. uv self-update  
2. Scoop  
3. Winget (`upgrade --all --include-unknown`)  
4. **PowerShell 7** — explicit `winget upgrade --id Microsoft.PowerShell` (and Preview if installed); install fallback. Needed because MSIX PowerShell is often skipped or no-ops under plain `upgrade --all`  
5. npm (global)  
6. uv tools (`uv tool upgrade --all`)  
7. pip (via `python -m pip`, with SAC shim repair)  
8. pipx, Chocolatey; **Rust** (`rustup update` if present) + **cargo** (auto-install `cargo-update`, then `cargo install-update --all`); gem, mise (if installed)  
9. .NET SDKs — each installed **stable** major via `winget` (`Microsoft.DotNet.SDK.<N>`); if any prerelease/RC SDK is installed, also refresh `Microsoft.DotNet.SDK.Preview` (install fallback for VS/ARP)  
10. Copilot CLI, Grok Build  

### pip section behavior (post–SAC fix)

- Detect non-venv `python` on PATH.
- `python -m pip install --upgrade pip`
- Re-assert `pip*.cmd` shims if unsigned `pip*.exe` reappear.
- List/upgrade outdated packages only through `python -m pip`.

## PATH preferences

- Prefer Windows PowerShell at the machine root for general host maintenance (not WSL), unless the task is Linux-specific.
- Prefer `python -m pip` over bare `pip.exe` for reliability under SAC.

## Related doc

- [application-control-and-tooling.md](application-control-and-tooling.md)
