# Shared Oh My Posh theme

## Purpose

One prompt theme for every host that uses this repo:

- Windows PowerShell 7
- Ubuntu / WSL bash
- macOS zsh and bash
- Raspberry Pi OS bash
- Synology DSM (Warp SSH): **zsh** + `rprompt` — see [docs/synology-nas-oh-my-posh.md](../../docs/synology-nas-oh-my-posh.md)

Theme file: **`quick-term.omp.json`** (Oh My Posh “quick-term” layout).

## Layout (what you should see)

1. **Line 1 (left):** OS icon · **hostname** · **Elevated** (only if root/admin) · username · shortened path · git status  
2. **Line 1 (right):** command duration · clock  
3. **Line 2:** `╰─ $` (or `#` when root)

Segment order in the theme JSON: `os`, `session` (hostname), `root`, `session` (user), `path`, `git`.

- **OS** — host glyph (Windows, Apple, Ubuntu, Raspbian, …)
- **Hostname** — full machine name in a purple chip (`#875faf`, soft lavender text), no icon; always shown after the OS icon
- **Elevated** — Oh My Posh `root` segment (` Elevated`), only when elevated/uid 0
- Second line uses `#` vs `$` from the text segment’s `{{ if .Root }}` check

## Files in this directory

| File | Role |
|------|------|
| `quick-term.omp.json` | Shared theme (source of truth) |
| `init-interactive.sh` | Portable interactive init (user **and** root) |
| `install-root-prompt.sh` | Installs init into system/root rc files so `sudo -s` keeps OMP |
| `README.md` | This doc |

## Install paths

OS setup scripts copy the theme to:

| Path | Role |
|------|------|
| `~/.config/oh-my-posh/quick-term.omp.json` | Preferred config |
| `~/.config/oh-my-posh/config.omp.json` | Legacy alias (same content) |
| Windows: `…/Documents/PowerShell/my-theme.omp.json` | PowerShell profile primary path |
| `/etc/oh-my-posh/quick-term.omp.json` | System copy (after root installer) |
| `/root/.config/oh-my-posh/…` (Linux) or `/var/root/.config/oh-my-posh/…` (macOS) | Root home copy (after root installer) |

`os/windows/profile/my-theme.omp.json` in git should match this shared file.

## Profile load order

1. If present: `/usr/local/share/environment-setup/oh-my-posh-init-interactive.sh` (from `install-root-prompt.sh`)
2. Else profiles search:
   1. `~/.config/oh-my-posh/quick-term.omp.json`
   2. `~/.config/oh-my-posh/config.omp.json`
   3. `$ENV_SETUP_ROOT/shared/oh-my-posh/quick-term.omp.json`
   4. `/etc/oh-my-posh/quick-term.omp.json`
   5. `~/.cache/oh-my-posh/themes/quick-term.omp.json`

## Root / `sudo -s`

`sudo -s` does not load the invoking user’s rc file. Without the root installer you get a stock root prompt and never see **Elevated**.

```bash
# From repo root
sudo ./shared/oh-my-posh/install-root-prompt.sh

sudo -s
# quick-term + Elevated; id -u → 0
```

Unix `os/*/setup.sh` runs this automatically when `sudo -n` works.

## Editing the theme

1. Edit **`shared/oh-my-posh/quick-term.omp.json`** only (or copy changes back here).
2. Mirror to `os/windows/profile/my-theme.omp.json` when changing the shared file.
3. Re-run the relevant `os/*/setup` **or** manually copy to `~/.config/oh-my-posh/` (and Windows `my-theme.omp.json`).
4. Open a **new** terminal session.

### Warp

Do not refresh PowerShell via `. $PROFILE` inside Warp after Oh My Posh changes. Warp can treat the re-init as a nested session (commands appear as sub-blocks). Use a new tab. On Windows, `Update-OhMyPoshTheme` only clears the cached init script; it still expects a new session.

## Prerequisites

- [Oh My Posh](https://ohmyposh.dev/) installed and on `PATH`
- A [Nerd Font](https://www.nerdfonts.com/) selected in the terminal (Warp / Windows Terminal / etc.)

## Verify

```bash
# Normal user (no Elevated text)
oh-my-posh print primary --config ~/.config/oh-my-posh/quick-term.omp.json --plain

# Root / elevated (should include Elevated)
# Linux: /root  ·  macOS: /var/root  ·  always: /etc/oh-my-posh/quick-term.omp.json
sudo oh-my-posh print primary --config /etc/oh-my-posh/quick-term.omp.json --plain
# or after install-root-prompt.sh:
sudo bash --noprofile -i -c 'oh-my-posh print primary --config /etc/oh-my-posh/quick-term.omp.json --plain' | grep Elevated
```

Windows: open an **Administrator** PowerShell tab to see **Elevated**.

Root README: [Oh My Posh (unified prompt)](../../README.md#oh-my-posh-unified-prompt).

### Synology / Warp SSH

DSM login is `/bin/sh` (often bash-as-sh). Warp supports right-sided prompts for **zsh/fish, not bash**. On the NAS:

1. Install user-local `oh-my-posh` (`posh-linux-amd64`) and portable **zsh** (romkatv/zsh-bin).
2. Use theme with right block **`type: rprompt`** and `mapped_locations` for `/volume1/homes/…` and `/var/services/homes/…`.
3. Interactive sh/bash **exec** zsh; set portable zsh `fpath` before `oh-my-posh init zsh`.

Step-by-step: [docs/synology-nas-oh-my-posh.md](../../docs/synology-nas-oh-my-posh.md). Templates: [os/synology/profile/](../../os/synology/profile/).
