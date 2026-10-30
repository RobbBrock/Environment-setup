# Environment-setup

Personal developer environment for **RobbBrock**: shell profiles, custom commands, host baselines, and `update-packages` across Windows, Ubuntu/WSL, macOS, and Raspberry Pi OS.

This repo is **not** part of zSCOUT or other product organizations.

| Folder | Target |
|--------|--------|
| `os/windows/` | Windows 10/11 (PowerShell 7) |
| `os/ubuntu/` | Ubuntu Desktop/Server and **WSL Ubuntu** |
| `os/macos/` | macOS (bash + zsh) |
| `os/raspberry-pi/` | Raspberry Pi OS |

## Quick start (new machine)

```bash
git clone https://github.com/RobbBrock/Environment-setup.git
cd Environment-setup
```

**Windows (PowerShell 7):**

```powershell
.\setup.ps1
# or
.\os\windows\setup.ps1
```

**Ubuntu / WSL / Raspberry Pi OS / macOS:**

```bash
chmod +x setup.sh os/*/setup.sh shared/bin/* scripts/*.sh 2>/dev/null || true
./setup.sh
```

Then open a **new** terminal (or `source ~/.bashrc` / new `pwsh`).

### Optional secrets

```bash
mkdir -p ~/.config/environment-setup
cp shared/secrets.env.example ~/.config/environment-setup/secrets.env
# edit secrets.env — never commit real secrets
```

## Layout

```text
Environment-setup/
  setup.ps1 / setup.sh     # auto-detect OS → os/<platform>/setup
  docs/                    # baselines, parity, incident notes
  scripts/                 # drift checks
  shared/
    bin/                   # portable helpers (download-zscout, …)
    update/                # uv / python / gem / dotnet modules for Unix updaters
    secrets.env.example
  os/
    windows/               # setup.ps1, profile/, bin/
    ubuntu/                # setup.sh, profile/ (+ WSL overlays), bin/
    macos/
    raspberry-pi/
```

## update-packages

After setup, `update-packages` is installed to `~/.local/bin` (Windows: also `update-packages.ps1`).

| Platform | Source |
|----------|--------|
| Windows | `os/windows/bin/update-packages.ps1` |
| Ubuntu/WSL | `os/ubuntu/bin/update-packages` + `shared/update/*` |
| macOS | `os/macos/bin/update-packages` + `shared/update/*` |
| Raspberry Pi | `os/raspberry-pi/bin/update-packages` + `shared/update/*` |

Summary legend: **OK** = success, **`.` SKIP\*** = intentional skip (not a failure), **FAIL** = real error (non-zero exit).

See [update-packages false-failure resolution](docs/update-packages-resolution.md).

### macOS Homebrew helpers

```bash
update-packages --help                 # full help: options + related commands
update-packages                        # bottles + casks only; lists deferred compiles
brew-classify-outdated                 # bottles / casks / source-quick / source-large
update-packages-brew-source --quick    # compile small/quick deferred formulae
update-packages-brew-source --all      # compile all deferred formulae
update-packages-brew-source nmap gh    # compile specific formulae only
brew outdated                          # list outdated formulae + casks
```

Details: [macOS Homebrew management](docs/macos-brew-management.md), [os/macos/TOOLS.md](os/macos/TOOLS.md).

## What gets installed

- Shell startup files (existing files backed up unless forced)
- Custom scripts → `~/.local/bin` (Windows: `%USERPROFILE%\.local\bin`)
- User PATH entry for `~/.local/bin` (Windows setup)
- `~/.config/environment-setup/` (secrets example, `env.sh` / `env.ps1`, overlays)

## What is not vendored

Install separately (see each `os/*/TOOLS.md`):

- `uv` / `uvx`, oh-my-posh, GitHub CLI (`gh`)
- Node/npm, Python, Scoop/Winget/Homebrew packages
- Claude CLI, Warp/Oz, Copilot CLI, etc.

## Documentation

| Doc | Description |
|-----|-------------|
| [Application Control / SAC](docs/application-control-and-tooling.md) | Windows Smart App Control blocks on Git/pip and workarounds |
| [Windows baseline](docs/windows-baseline.md) | Tools and Windows `update-packages` |
| [WSL/Ubuntu baseline](docs/wsl-baseline.md) | pip/PEP 668, WSL updater |
| [macOS baseline](docs/macos-baseline.md) | Homebrew updater, gem/pip skips, verification |
| [Raspberry Pi baseline](docs/raspberry-pi-baseline.md) | APT-first Pi updater |
| [Parity matrix](docs/parity-matrix.md) | Feature matrix across OSes |
| [update-packages resolution](docs/update-packages-resolution.md) | pip/gem false-FAIL root cause and fix |

## Canonical clone location (this PC)

```text
S:\GitHub\RobbBrock\Environment-setup
```

Remote: https://github.com/RobbBrock/Environment-setup
