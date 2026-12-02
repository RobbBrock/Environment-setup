# Mac → Windows OpenSSH (and Scoop under elevated SSH)

Verified on **ROBB-LAPTOP-STUDIO** (Windows 11 + WSL + NetBird) from **Robbs-MacBook-Pro**.

## Problem summary

| Issue | Cause | Fix |
|-------|--------|-----|
| Port 22 bind fails on Windows `sshd` | **WSL** already listens on `0.0.0.0:22` | Run Windows OpenSSH on **2022** |
| Interactive SSH lands in `cmd` / bash scripts blow up | No `HKLM\SOFTWARE\OpenSSH\DefaultShell` | Set DefaultShell to **pwsh** |
| Admin key auth ignored | User in Administrators → `Match Group administrators` | Keys in `C:\ProgramData\ssh\administrators_authorized_keys` |
| Warp SSH injects bash into Windows pwsh | Warpify SSH is Linux/macOS + bash/zsh only | Use `command ssh` / zshrc bypass for laptop hosts |
| `lsdl` / Scoop shim fails over SSH only | Admin SSH is **elevated**; Scoop `current` junctions are **untrusted mount points** | Point shims at versioned paths (`Repair-ScoopShimsForElevated.ps1`) |

## Windows OpenSSH (port 2022)

Elevated:

```powershell
pwsh -File .\os\windows\bin\Install-OpenSshServer.ps1 `
  -Port 2022 `
  -PubKeyFiles @("$env:USERPROFILE\.ssh\id_ed25519.pub", "C:\path\to\mac.pub")
```

What it does:

- Ensures OpenSSH Server + host keys + ACLs
- `sshd_config`: `Port 2022`, absolute `HostKey` paths, `PubkeyAuthentication yes`
- Firewall inbound TCP 2022
- Service **Automatic** + start
- `DefaultShell` = `C:\Program Files\PowerShell\7\pwsh.exe`
- Merges pubs into user `authorized_keys` **and** `administrators_authorized_keys`

### Elevation is by design

If the Windows account is in **Administrators**, OpenSSH sessions are **always elevated** (High integrity). There is no stock “SSH as limited admin then `sudo -s`” path (no UAC over SSH). Options:

- Accept elevation (and repair Scoop shims), or
- SSH as a **non-admin** local user, or
- SSH into **WSL** on port 22 for a normal Linux session.

## Scoop tools under elevated SSH

Symptom:

```text
Shim: Could not create process with command '"C:\Users\...\scoop\apps\lsd\current\lsd.exe" ...'
```

Elevated processes cannot traverse Medium-integrity `current` junctions (`untrusted mount point`). Local medium shells work; elevated SSH does not.

Repair (non-elevated is enough for shim rewrite):

```powershell
pwsh -File .\os\windows\bin\Repair-ScoopShimsForElevated.ps1
# optional, elevated: also recreate junctions then re-apply shims
pwsh -File .\os\windows\bin\Repair-ScoopShimsForElevated.ps1 -ResetJunctionsElevated
```

Re-run after `scoop install` / `scoop update` if shims again point at `current`.

The PowerShell profile also resolves Scoop apps via `Get-ScoopAppExecutable` so `lsdl`/`lsda` prefer a versioned binary when `current` is blocked.

## Mac client

### Keys

- Laptop private key on Mac as `~/.ssh/id_ed25519_laptop` (do not overwrite Mac’s own `id_ed25519` unless intentional).
- Matching `.pub` authorized on Windows (admin path if admin user).

### `~/.ssh/config` (example)

See [`os/macos/ssh/config.d/robb-laptop-studio`](../os/macos/ssh/config.d/robb-laptop-studio). Install snippet:

```bash
mkdir -p ~/.ssh/config.d
cp /path/to/Environment-setup/os/macos/ssh/config.d/robb-laptop-studio ~/.ssh/config.d/
# ensure ~/.ssh/config contains:
#   Include config.d/*
```

Or append the Host blocks manually. Defaults used here:

- `Host robb-laptop-studio robb-laptop-studio.local` → LAN `192.168.7.12`, user `robb_`, **Port 2022**, `IdentityFile ~/.ssh/id_ed25519_laptop`
- `Host robb-laptop-studio-nb` → NetBird `100.110.80.239`, same user/port/key

### Warp SSH wrapper

Warp’s SSH/Warpify path injects **bash** bootstrap. Windows DefaultShell is **pwsh**, so bare Warpified `ssh` can `ParserError` and drop the session.

`os/macos/profile/zshrc` installs an `ssh()` function that uses **`command ssh`** for Windows OpenSSH host names/IPs (laptop + brocksfcbk1) so sessions stay plain OpenSSH.

Also see `os/macos/ssh/config.d/brocksfcbk1`.

Manual bypass anytime:

```bash
command ssh robb-laptop-studio
```

Optional UI: Warp **Settings → Warpify → SSH hosts denylist** for those hosts (Windows remotes are not supported by the SSH extension).

## Verify

From Mac:

```bash
ssh -o BatchMode=yes robb-laptop-studio "hostname; whoami; lsd --version"
ssh robb-laptop-studio   # interactive pwsh prompt
# inside session:
lsdl
```

Expect: `ROBB-LAPTOP-STUDIO`, `...\robb_`, `lsd 1.x`, listing without shim errors.

## Related scripts

| Script | Role |
|--------|------|
| `os/windows/bin/Install-OpenSshServer.ps1` | Windows sshd :2022 + DefaultShell + keys |
| `os/windows/bin/Repair-ScoopShimsForElevated.ps1` | Versioned Scoop shim paths |
| `os/macos/profile/zshrc` | Warp bypass for laptop hosts |
| `os/macos/ssh/config.d/robb-laptop-studio` | Sample SSH config fragment |
