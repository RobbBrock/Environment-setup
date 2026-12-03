# Environment-setup

Personal developer environment for **RobbBrock**: shell profiles, custom commands, host baselines, and `update-packages` across Windows, Ubuntu/WSL, macOS, Raspberry Pi OS, and Synology DSM (prompt docs).

This repo is **not** part of zSCOUT or other product organizations.

| Folder | Target |
|--------|--------|
| `os/windows/` | Windows 10/11 (PowerShell 7) |
| `os/ubuntu/` | Ubuntu Desktop/Server and **WSL Ubuntu** |
| `os/macos/` | macOS (bash + zsh) |
| `os/raspberry-pi/` | Raspberry Pi OS |
| `os/synology/` | Synology DSM (manual Oh My Posh + zsh; see docs) |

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

Then open a **new** terminal tab/window so Oh My Posh and profiles load cleanly (see [Oh My Posh](#oh-my-posh-unified-prompt) — prefer a new session over re-sourcing inside Warp).

### Optional secrets

```bash
mkdir -p ~/.config/environment-setup
cp shared/secrets.env.example ~/.config/environment-setup/secrets.env
# edit secrets.env — never commit real secrets
```

### Agent-friendly sudo + gh (one-time)

Agents should not stop for passwords on every command. After setup (or anytime):

```bash
# WSL/Ubuntu/Pi/macOS — installs sudoers drop-in (one password prompt)
ensure-agent-sudo
# default on WSL: passwordless sudo for your user
# elsewhere: long sudo timestamp (ENV_SETUP_SUDO_TIMEOUT minutes, default 480)
# ENV_SETUP_SUDO_MODE=timeout|nopasswd|skip|auto

# GitHub CLI auth for this OS (imports Windows token on WSL when possible)
ensure-gh-auth
# or: gh auth login -h github.com -p https -w
# or: GH_TOKEN=... in ~/.config/environment-setup/secrets.env
```

Windows: `Ensure-GitHubAuth.ps1` (also run by `os/windows/setup.ps1`).

Details: [docs/agent-auth.md](docs/agent-auth.md).

## Layout

```text
Environment-setup/
  setup.ps1 / setup.sh     # auto-detect OS → os/<platform>/setup
  AGENTS.md                # Warp/project agent rules (branch + PR required)
  .agents/skills/          # project skills (git-pr-workflow, init-repo)
  .github/agent-identities.yml
  docs/                    # baselines, parity, incident notes
  scripts/                 # drift checks
  shared/
    bin/                   # portable helpers (init-repo, download-zscout, …)
    agent-bootstrap/       # templates for init-repo
    oh-my-posh/            # quick-term theme + root/sudo init helpers
    update/                # uv / python / gem / dotnet modules for Unix updaters
    secrets.env.example
  os/
    windows/               # setup.ps1, profile/, bin/
    ubuntu/                # setup.sh, profile/ (+ WSL overlays), bin/
    macos/
    raspberry-pi/
    synology/              # DSM templates + docs (no setup.sh yet)
  worktrees/               # git worktrees for parallel agents (contents gitignored)
```

## Agents and new repos

Project rules live in [`AGENTS.md`](AGENTS.md) (Warp `/init` / project rules). **Do not push feature work straight to `main`** — use a branch or `worktrees/` worktree and open a PR.

### `init-repo` — scaffold a greenfield repo

After setup, `init-repo` is on `~/.local/bin`. It writes `AGENTS.md`, identities, the PR-workflow skill, and optionally Spec Kit + Awesome Copilot **before** app code:

```powershell
init-repo              # usage: path defaults + options
init-repo --help
init-repo MyApp -Owner RobbBrock -Private -SpecKit -AwesomeCopilot
init-repo -Here -Force -SpecKit   # current directory
```

Details: [`shared/agent-bootstrap/README.md`](shared/agent-bootstrap/README.md).

## Oh My Posh (unified prompt)

All platforms use the same **quick-term** theme so Windows PowerShell, WSL/Ubuntu, macOS, and Raspberry Pi show the same two-line prompt.

**Synology DSM** (e.g. brockstation): Warp SSH needs **user-local zsh** + Oh My Posh **`rprompt`** — bash right-align breaks under Warp. Full steps: [docs/synology-nas-oh-my-posh.md](docs/synology-nas-oh-my-posh.md). Templates: [`os/synology/`](os/synology/).

**OS icon · hostname · [Elevated] · user · path · git** · (right: duration · clock), then `$` / `#`.

The **hostname** chip is always shown after the OS icon (full machine name, purple chip, no glyph). The **Elevated** chip is an Oh My Posh `root` segment between hostname and username. It appears only when the session is elevated (Windows admin) or root (Linux/macOS `sudo -s` / uid 0).

### Canonical theme

| Item | Path |
|------|------|
| Source of truth | [`shared/oh-my-posh/quick-term.omp.json`](shared/oh-my-posh/quick-term.omp.json) |
| Windows profile copy | `os/windows/profile/my-theme.omp.json` (kept in sync with shared) |
| Interactive init (user + root) | [`shared/oh-my-posh/init-interactive.sh`](shared/oh-my-posh/init-interactive.sh) |
| Root/`sudo -s` installer | [`shared/oh-my-posh/install-root-prompt.sh`](shared/oh-my-posh/install-root-prompt.sh) |

OS icons come from the theme’s `os` segment (Windows / macOS / Linux / Ubuntu / Raspbian, etc.).

### What setup installs

Each `os/*/setup` copies the shared theme to:

- `~/.config/oh-my-posh/quick-term.omp.json` (preferred)
- `~/.config/oh-my-posh/config.omp.json` (legacy path some machines already used)

**Windows** also writes:

- `%USERPROFILE%\OneDrive\Documents\PowerShell\my-theme.omp.json`  
  (or `Documents\PowerShell\…` if OneDrive is absent)

**Unix setups** also try to run `install-root-prompt.sh` with `sudo` so **`sudo -s` keeps Oh My Posh** (see below).

Install **oh-my-posh itself** separately (winget / Homebrew / curl installer). See each `os/*/TOOLS.md`.

### How shells load the theme

User profiles prefer the shared init script when present:

`/usr/local/share/environment-setup/oh-my-posh-init-interactive.sh`

Otherwise they search configs in this order, then fall back to bare `oh-my-posh init`:

1. `~/.config/oh-my-posh/quick-term.omp.json`
2. `~/.config/oh-my-posh/config.omp.json`
3. `$ENV_SETUP_ROOT/shared/oh-my-posh/quick-term.omp.json` (when `env.sh` / setup set `ENV_SETUP_ROOT`)
4. `/etc/oh-my-posh/quick-term.omp.json` (system copy for root)
5. `~/.cache/oh-my-posh/themes/quick-term.omp.json` (stock cache, if present)

| Shell | Profile |
|-------|---------|
| PowerShell 7 | `os/windows/profile/Microsoft.PowerShell_profile.ps1` → live `Microsoft.PowerShell_profile.ps1` |
| bash (Ubuntu/WSL/Pi/macOS) | `os/*/profile/bashrc` → `~/.bashrc` |
| zsh (macOS) | `os/macos/profile/zshrc` → `~/.zshrc` |
| zsh (Synology DSM) | `os/synology/profile/zshrc` (+ bash/sh handoff) — see [Synology OMP doc](docs/synology-nas-oh-my-posh.md) |

**Windows note:** the profile caches `oh-my-posh init pwsh` to `oh-my-posh.init.ps1` next to the theme and loads Oh My Posh **once per process** (`$global:__EnvironmentSetupOmpLoaded`). That avoids Warp treating a mid-session re-init as a nested shell.

### Root shells and `sudo -s`

`sudo -s` starts a shell as **root** with root’s home (`/root` or macOS `/var/root`). It does **not** load your user `~/.bashrc` / `~/.zshrc`, so without extra wiring you get a stock `#` prompt and never see **Elevated**.

`install-root-prompt.sh` (run by Unix setup when passwordless sudo works, or manually) installs:

- Shared init → `/usr/local/share/environment-setup/oh-my-posh-init-interactive.sh`
- Symlink → `/usr/local/bin/oh-my-posh` (if needed)
- Theme → `/etc/oh-my-posh/` plus root home config (`/root` on Linux, `/var/root` on macOS — never hardcode Linux `/root` on Darwin sealed volumes)
- Snippets in root `.bashrc`, `/etc/bash.bashrc`, `/etc/profile.d/zz-environment-setup-omp.sh` (Linux)
- On macOS also `/etc/zshrc` and `/var/root/.zshrc` / `/var/root/.bashrc`

```bash
# From repo root (needs sudo)
sudo ./shared/oh-my-posh/install-root-prompt.sh

# Verify
sudo -s
# expect quick-term + hostname + Elevated between OS icon and name; id -u → 0
```

Non-interactive check (portable path):

```bash
sudo bash --noprofile -i -c 'oh-my-posh print primary --config /etc/oh-my-posh/quick-term.omp.json --plain' | grep Elevated
```

### Apply after clone or theme edits

1. Run the OS setup script (or copy the shared JSON into the paths above).
2. Open a **new** terminal tab/window.

**Warp (especially PowerShell):** do **not** rely on `. $PROFILE` / `source ~/.bashrc` inside an existing Warp session to refresh the prompt. Re-sourcing can nest blocks. Prefer a new tab.

Windows helper after updating the theme file only:

```powershell
Update-OhMyPoshTheme   # clears init cache; then open a new tab
```

### Manual deploy (already-set-up host)

```bash
# Unix — from repo root
mkdir -p ~/.config/oh-my-posh
cp -f shared/oh-my-posh/quick-term.omp.json ~/.config/oh-my-posh/quick-term.omp.json
cp -f shared/oh-my-posh/quick-term.omp.json ~/.config/oh-my-posh/config.omp.json
# refresh profile from the matching os/*/profile/* if needed, then new terminal
```

```powershell
# Windows — from repo root
$theme = Join-Path (Get-Location) 'shared\oh-my-posh\quick-term.omp.json'
$psDoc = Join-Path $HOME 'OneDrive\Documents\PowerShell'
New-Item -ItemType Directory -Force -Path (Join-Path $HOME '.config\oh-my-posh') | Out-Null
Copy-Item $theme (Join-Path $HOME '.config\oh-my-posh\quick-term.omp.json') -Force
Copy-Item $theme (Join-Path $psDoc 'my-theme.omp.json') -Force
Update-OhMyPoshTheme   # if profile already loaded in another session; still open a new tab
```

### Sanity check

```bash
oh-my-posh print primary --config ~/.config/oh-my-posh/quick-term.omp.json --plain
```

```powershell
oh-my-posh print primary --config "$HOME\OneDrive\Documents\PowerShell\my-theme.omp.json" --plain
```

You should see the quick-term structure; the first segment’s glyph is the host OS icon.

More detail: [`shared/oh-my-posh/README.md`](shared/oh-my-posh/README.md).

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
- Shared Oh My Posh **quick-term** theme → `~/.config/oh-my-posh/` (Windows also `my-theme.omp.json`)
- Optional root/`sudo -s` Oh My Posh wiring via `install-root-prompt.sh`
- Custom scripts → `~/.local/bin` (Windows: `%USERPROFILE%\.local\bin`)
- User PATH entry for `~/.local/bin` (Windows setup)
- `~/.config/environment-setup/` (secrets example, `env.sh` / `env.ps1`, overlays)
- **Unix best-effort tooling** (when sudo/network allow), via `shared/bin/ensure-*`:
  - `ensure-cli-tools` — eza, lsd, bat, btop, htop, fd, ripgrep, jq, tree, ncdu, duf, fzf, tmux, pipx, yq/dust/procs, …
  - `ensure-oh-my-posh` — Oh My Posh **binary** (theme is always copied)
  - `ensure-uv`, `ensure-node` (NodeSource 22.x on Debian/Ubuntu)
  - `ensure-gh`, `ensure-eza`, `ensure-agent-sudo`, `ensure-gh-auth`

## What is not vendored

Still install separately when needed (see each `os/*/TOOLS.md`):

- Scoop/Winget packages on Windows beyond what setup scripts already cover
- Claude CLI, Warp/Oz, Copilot CLI, full desktop VS Code on a remote VM
- Docker CE (install explicitly on servers; not part of desktop setup)

**Remote Linux + editor:** use VS Code / Insiders **Remote - SSH** from your workstation (server components install on first connect). WSL can use the Windows app directly; a headless `code` CLI on a cloud VM is optional and not required for Remote-SSH.

**GitHub CLI (`gh`)** and the Unix ensure helpers above run best-effort during `./setup.sh` when package managers and (for apt) passwordless/`sudo -n` allow.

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
| [Agent auth (sudo + gh)](docs/agent-auth.md) | Passwordless/long-timeout sudo and durable gh auth for agents |
| [Oh My Posh shared theme](shared/oh-my-posh/README.md) | Unified quick-term prompt across OSes |

## Canonical clone location (this PC)

```text
S:\GitHub\RobbBrock\Environment-setup
# also used as: C:\Repos\GitHub\RobbBrock\Environment-setup
# WSL path:     /mnt/c/Repos/GitHub/RobbBrock/Environment-setup
```

Remote: https://github.com/RobbBrock/Environment-setup

## Verified host baseline (2026-11-08)

Recorded on the primary Windows laptop after PRs [#12](https://github.com/RobbBrock/Environment-setup/pull/12) (`update-packages --help`) and [#13](https://github.com/RobbBrock/Environment-setup/pull/13) (agent sudo + gh auth). Live hosts on this machine: **Windows 11 + WSL2 Ubuntu**. macOS and Raspberry Pi were **static-checked only** (no remote device).

### Live: Windows (PowerShell 7)

| Check | Result |
|-------|--------|
| `os/windows/setup.ps1` | OK (profiles backed up/refreshed; `env.ps1` written) |
| `Ensure-GitHubCli.ps1` / `Ensure-GitHubAuth.ps1` on `~/.local/bin` | OK |
| `gh auth status` | OK — logged in as **RobbBrock** (scopes include `repo`, `read:org`, `workflow`) |
| `ENV_SETUP_ROOT` via `~/.config/environment-setup/env.ps1` | OK → `C:\Repos\GitHub\RobbBrock\Environment-setup` |

### Live: WSL2 Ubuntu

| Check | Result |
|-------|--------|
| Distro / kernel | Ubuntu **26.04.1 LTS**, WSL2 `6.18.x-microsoft-standard-WSL2` |
| `os/ubuntu/setup.sh` (from Windows clone via `/mnt/c/...`) | OK |
| Helpers on `~/.local/bin` | `ensure-agent-sudo`, `ensure-gh-auth`, `ensure-gh`, `update-packages`, … |
| `ensure-agent-sudo` | OK — mode **nopasswd**; `sudo -n true` works after one interactive install |
| `ensure-gh-auth` | OK — imported Windows `gh` token; `gh` as **RobbBrock** |
| `update-packages --help` | OK — prints usage and exits **without** starting APT/sudo |
| Tooling smoke (fresh login) | eza, gh, oh-my-posh **32.0.0**, uv **0.13.7**, node **v24.22.2**, npm **11.19.1**, python3 **3.14.4**, pip3, unzip, gcc/build-essential |
| Full `apt` upgrade | OK — 0 remaining upgradable packages after run |
| Oh My Posh theme + root/`sudo -s` wiring | OK — Elevated segment verified |
| `ENV_SETUP_ROOT` | OK → `/mnt/c/Repos/GitHub/RobbBrock/Environment-setup` |

### Static only: macOS + Raspberry Pi

| Check | Result |
|-------|--------|
| `bash -n os/macos/setup.sh` | OK |
| `bash -n os/raspberry-pi/setup.sh` | OK |
| Both setups call `ensure-agent-sudo` + `ensure-gh-auth` | OK |
| Live install on a Mac / Pi | **Not run** on this host — re-verify there with `./setup.sh` then the agent-auth one-time steps in [docs/agent-auth.md](docs/agent-auth.md) |

### How to re-verify

```powershell
# Windows
.\os\windows\setup.ps1
Ensure-GitHubAuth.ps1 -Soft
gh auth status
```

```bash
# WSL / Ubuntu (use the Windows clone; do not invent a second clone)
cd /mnt/c/Repos/GitHub/RobbBrock/Environment-setup
./os/ubuntu/setup.sh
sudo -n true && ensure-gh-auth && update-packages --help | head
```
