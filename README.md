# Environment-setup

Personal developer environment for **RobbBrock**: shell profiles, custom commands, and host notes across:

| Folder | Target |
|--------|--------|
| `os/windows/` | Windows 10/11 (PowerShell 7) |
| `os/ubuntu/` | Ubuntu Desktop/Server and **WSL Ubuntu** |
| `os/macos/` | macOS (bash + zsh starter) |
| `os/raspberry-pi/` | Raspberry Pi OS |

This repo is **not** part of zSCOUT or other product organizations.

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
chmod +x setup.sh os/windows/setup.ps1 2>/dev/null || true
chmod +x os/ubuntu/setup.sh os/macos/setup.sh os/raspberry-pi/setup.sh
./setup.sh
```

Then open a **new** terminal (or `source ~/.bashrc` / reload pwsh).

### Optional secrets

```bash
mkdir -p ~/.config/environment-setup
cp shared/secrets.env.example ~/.config/environment-setup/secrets.env
# edit secrets.env — never commit it
```

## Layout

```text
Environment-setup/
  setup.ps1 / setup.sh          # auto-detect OS and install
  docs/                         # SAC incident, baselines
  shared/                       # secrets example, helpers
  os/
    windows/
      setup.ps1
      profile/                  # PowerShell profiles + oh-my-posh theme
      bin/                      # custom *.ps1 / *.cmd (not large vendor binaries)
    ubuntu/ | macos/ | raspberry-pi/
      setup.sh
      profile/                  # bashrc, profile, …
      bin/                      # custom shell scripts
```

## What gets installed

- Shell startup files (with backup of existing files unless you force)
- Custom scripts into `~/.local/bin` (Windows: `%USERPROFILE%\.local\bin`)
- User PATH entry for `~/.local/bin` (Windows setup)
- Example secrets file under `~/.config/environment-setup/`

## What is **not** vendored

Large third-party binaries are installed by their own installers (documented per OS):

- `uv` / `uvx`
- `oh-my-posh`
- GitHub CLI (`gh`)
- Node/npm, Python, Scoop/Winget packages
- Claude CLI, Warp/Oz, Copilot CLI, etc.

See `os/windows/TOOLS.md` and each `os/*/README.md`.

## Docs

- [Application Control / Smart App Control fixes](docs/application-control-and-tooling.md)
- [Windows baseline](docs/windows-baseline.md)
- [WSL/Ubuntu baseline](docs/wsl-baseline.md)
- [macOS baseline](docs/macos-baseline.md)
- [Raspberry Pi OS baseline](docs/raspberry-pi-baseline.md)
- [Parity matrix](docs/parity-matrix.md)
- [update-packages false-failure resolution](docs/update-packages-resolution.md)

## Canonical clone location (this PC)

```text
S:\GitHub\RobbBrock\Environment-setup
```
