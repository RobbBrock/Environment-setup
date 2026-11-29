# Application Control and tooling (resolved)

**Date resolved:** 2026-10-28  
**Host:** Windows 11 with **Smart App Control (SAC) = On**  
**Symptoms surface:** `update-packages` (Windows) failures in Scoop, uv tools, and pip

## What broke

`update-packages` reported failures similar to:

```text
error: LoadLibraryExW() failed with: An Application Control policy has blocked this file.?
fatal: Unsupported SSL backend 'openssl'. Supported SSL backends:
        schannel
fatal: remote helper 'https' aborted session
```

and:

```text
Program 'pip.exe' failed to run: An Application Control policy has blocked this file.
```

### Affected flows

| Flow | Failure mode |
|------|----------------|
| Scoop `scoop update` | Git HTTPS fetch blocked |
| `uv tool upgrade --all` (git-sourced tools, e.g. specify-cli) | Git fetch into uv cache failed |
| Direct `pip` / `pip list` | `Scripts\pip.exe` blocked at launch |

## Root cause

Code Integrity / Smart App Control enforced **enterprise signing** requirements.

Event log: `Microsoft-Windows-CodeIntegrity/Operational`  
Relevant IDs: **3077**, **3033**  
Policy ID observed: `{0283ac0f-fff1-49ae-ada1-8a933130cad6}`

### Blocked artifacts

| Path | Signature | Loader / context |
|------|-----------|------------------|
| `C:\Program Files\Git\ucrt64\libexec\git-core\libcurl-openssl-4.dll` | **Not signed** | `git-remote-https.exe` when `http.sslBackend=openssl` |
| `C:\Users\robb_\AppData\Local\Programs\Python\Python314\Scripts\pip.exe` | **Not signed** | setuptools-style console launcher |
| `python.exe` (same Python install) | **Valid** (Python Software Foundation) | Preferred entry point |

Git for Windows system config had:

```ini
[http]
        sslBackend = openssl
        sslCAInfo = C:/Program Files/Git/ucrt64/etc/ssl/certs/ca-bundle.crt
```

So every HTTPS remote helper load pulled the unsigned OpenSSL curl DLL and SAC blocked it. Git then reported only **schannel** as a usable SSL backend.

## Fixes applied (durable workarounds)

SAC remains **On**. These changes avoid blocked binaries rather than disabling policy.

### 1. Git → Windows schannel

```powershell
git config --system --unset http.sslcainfo   # optional; CA bundle is OpenSSL-oriented
git config --system http.sslBackend schannel
```

**Resulting system config:**

```ini
[http]
        sslBackend = schannel
```

**Verify:**

```powershell
git config --system --get http.sslBackend   # schannel
git ls-remote https://github.com/github/spec-kit.git HEAD
```

### 2. Replace unsigned pip.exe with CMD shims

Under:

`C:\Users\robb_\AppData\Local\Programs\Python\Python314\Scripts\`

| Action | Files |
|--------|--------|
| Renamed | `pip.exe`, `pip3.exe`, `pip3.14.exe` → `*.exe.sac-blocked` |
| Added | `pip.cmd`, `pip3.cmd`, `pip3.14.cmd` |

Shim content:

```bat
@echo off
"%~dp0..\python.exe" -m pip %*
```

**Verify:**

```powershell
Get-Command pip | Select-Object Source    # ...\Scripts\pip.cmd
pip --version
python -m pip --version
```

### 3. Harden Windows `update-packages.ps1`

Repo source: `os/windows/bin/update-packages.ps1`  
Installed copy: `C:\Users\robb_\.local\bin\update-packages.ps1`

- Prefer **`python -m pip`** for upgrade/list/install (never rely on blocked `pip.exe`).
- After `python -m pip install --upgrade pip`, detect recreated unsigned `Scripts\pip*.exe` launchers, rename them to `*.exe.sac-blocked`, and rewrite the `.cmd` shims.

### 4. WSL pip (separate from SAC)

WSL system Python had no pip module. Installed:

```bash
sudo apt-get install -y python3-pip python3-venv
```

Ubuntu **PEP 668** still blocks global `pip install` into system Python (`externally-managed-environment`). Use venv or `uv pip` for project packages.

## Verification checklist

### Windows (pwsh)

```powershell
git --version
git config --system --get http.sslBackend          # expect: schannel
git ls-remote https://github.com/github/spec-kit.git HEAD

pip --version
python -m pip --version
python -m pip check

uv --version
uv tool list
uv tool upgrade --all

scoop status
(Get-MpComputerStatus).SmartAppControlState        # may still be On
```

### WSL (bash)

```bash
git ls-remote https://github.com/github/spec-kit.git HEAD
python3 --version
pip3 --version
python3 -m pip --version
python3 -m pip check
uv --version
uv tool list
```

### 5. Scoop `less` blocked → `lsdl` / `lsda` / `rgb` pager fails

**Symptom:**

```text
Shim: Could not create process with command '"C:\Users\...\scoop\apps\less\current\less.exe"  -RFX'.
```

**Cause:** SAC blocks the Scoop-installed `less.exe` PE. The Scoop shim cannot start it, so `bat --pager "less -RFX"` (used by `lsdl` / `lsda` / `rgb`) fails.

**Fix (in profile):** `os/windows/profile/Microsoft.PowerShell_profile.ps1` resolves a **working** `less.exe` (prefer Git for Windows `usr\bin\less.exe`, then winget), sets `BAT_PAGER`, writes `~\.local\bin\less.cmd` pointing at that binary, and passes the quoted path to `bat --pager`.

**Optional cleanup:** `scoop uninstall less` if you no longer need the blocked package; keep Git for Windows (or `winget install jftuga.less`) as the pager provider.

## What not to do

- Do **not** flip SAC off lightly; enforcement mode is effectively one-way for many setups.
- Do **not** point Git back at `http.sslBackend=openssl` while SAC is On unless Git ships signed OpenSSL curl DLLs.
- Do **not** expect Defender “exclusions” alone to whitelist SAC-blocked unsigned PE files.
- Prefer `python -m <module>` for other unsigned `Scripts\*.exe` launchers (`idna.exe`, `normalizer.exe`, etc.) if they start failing the same way.

## Related local paths

| Item | Path |
|------|------|
| Windows update script (installed) | `C:\Users\robb_\.local\bin\update-packages.ps1` |
| Windows update script (repo source) | `os/windows/bin/update-packages.ps1` |
| Windows update launcher | `C:\Users\robb_\.local\bin\update-packages.cmd` |
| Python 3.14 Scripts | `C:\Users\robb_\AppData\Local\Programs\Python\Python314\Scripts\` |
| Git system config | `C:\Program Files\Git\etc\gitconfig` |
| This documentation project | `S:\GitHub\RobbBrock\Environment-setup\` |

## Incident timeline (summary)

1. Windows `update-packages` — uv self-update OK; Scoop git HTTPS fail; Winget/npm OK; uv tools git fail; pip.exe blocked.
2. Confirmed SAC On + CodeIntegrity 3077/3033 on `libcurl-openssl-4.dll` and `pip.exe`.
3. Switched Git system SSL backend to schannel; Scoop/uv git paths recovered.
4. Replaced pip launchers with shims; hardened `update-packages.ps1`.
5. Verified git/pip/uv on Windows; installed pip on WSL for parity.
