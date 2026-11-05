# Shared Oh My Posh theme

## Purpose

One prompt theme for every host that uses this repo:

- Windows PowerShell 7
- Ubuntu / WSL bash
- macOS zsh and bash
- Raspberry Pi OS bash

Theme file: **`quick-term.omp.json`** (Oh My Posh “quick-term” layout).

## Layout (what you should see)

1. **Line 1 (left):** OS icon · username · shortened path · git status  
2. **Line 1 (right):** command duration · clock  
3. **Line 2:** `╰─ $` (or `#` when root)

The OS segment picks an icon from the host (e.g. Windows, Apple, Ubuntu, Raspbian).

## Install paths

OS setup scripts copy this file to:

| Path | Role |
|------|------|
| `~/.config/oh-my-posh/quick-term.omp.json` | Preferred config |
| `~/.config/oh-my-posh/config.omp.json` | Legacy alias (same content) |
| Windows: `…/Documents/PowerShell/my-theme.omp.json` | PowerShell profile primary path |

`os/windows/profile/my-theme.omp.json` in git should match this shared file.

## Profile load order

Shell profiles search:

1. `~/.config/oh-my-posh/quick-term.omp.json`
2. `~/.config/oh-my-posh/config.omp.json`
3. `$ENV_SETUP_ROOT/shared/oh-my-posh/quick-term.omp.json`
4. `~/.cache/oh-my-posh/themes/quick-term.omp.json`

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
oh-my-posh print primary --config ~/.config/oh-my-posh/quick-term.omp.json --plain
```

Root README: [Oh My Posh (unified prompt)](../../README.md#oh-my-posh-unified-prompt).
