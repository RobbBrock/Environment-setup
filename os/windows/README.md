# Windows

```powershell
# from this directory
.\setup.ps1
# or from repo root
.\setup.ps1
# or
.\os\windows\setup.ps1
```

Installs:

- `Documents\PowerShell\profile.ps1`
- `Documents\PowerShell\Microsoft.PowerShell_profile.ps1` (Oh My Posh, aliases, zSCOUT helpers)
- `Documents\PowerShell\my-theme.omp.json` (copy of shared quick-term theme)
- `~/.config/oh-my-posh/quick-term.omp.json` (+ `config.omp.json`)
- Custom scripts → `%USERPROFILE%\.local\bin`

Prompt theme source of truth: [`shared/oh-my-posh/quick-term.omp.json`](../../shared/oh-my-posh/quick-term.omp.json).  
After setup or theme changes, open a **new** Warp/terminal tab (do not `. $PROFILE` inside Warp to refresh Oh My Posh). See the root [README Oh My Posh section](../../README.md#oh-my-posh-unified-prompt).

Setup also runs `Ensure-OhMyPosh.ps1`, which keeps a real `oh-my-posh.exe` under `~/.local/bin` (AppX/WindowsApps aliases are 0-byte and break the cached init script) and clears a stale `oh-my-posh.init.ps1` when needed.

See [TOOLS.md](TOOLS.md) for uv, oh-my-posh, git, `Update-GitHub-Repos`, etc.
