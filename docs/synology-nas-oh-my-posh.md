# Synology NAS — Oh My Posh (Warp SSH)

Host reference: **brockstation** (DSM 7.x, `ssh brockstation`).  
Goal: same **quick-term** prompt as macOS/Ubuntu under **Warp Shell (PS1)**, including **right-aligned** duration + clock.

This path is **manual / user-local** (no full `os/*/setup.sh` yet). Prefer no sudo.

## Why Synology is different

| Factor | Typical Ubuntu | Synology DSM |
|--------|----------------|--------------|
| Login shell | `/bin/bash` | **`/bin/sh`** (often bash in **POSIX/sh mode**) |
| Profile chain | normal bashrc | `/etc/profile` → `/etc.defaults/.bashrc_profile` → `~/.bashrc` |
| `$HOME` | `/home/<user>` | `/var/services/homes/<user>` **and** `/volume1/homes/<user>` (same data) |
| System zsh | apt/package | **not installed** by default |
| `scp` subsystem | usually works | often **disabled** (use SSH + base64/cat) |
| Official OMP installer | needs `unzip` | **`unzip` often missing** — install binary directly |
| Warp + right prompt | bash often “good enough” locally | **Warp documents right-sided prompts for zsh/fish, not bash** — over SSH to DSM, bash rprompt chips break |

### Failure modes we hit

1. Stay on bash-as-`sh` → `oh-my-posh init bash` never fully applies → stock `user@Host:~$`.
2. Bash + multi-line + right-aligned segments under Warp SSH → clock overwrites left chips (`tation`, time on the left).
3. Path shows `volume1 › homes › user` instead of `~` when cwd is `/volume1/...` but `HOME` is `/var/services/...`.
4. Custom bash renderer used **`--column`** (ignored for width). Correct flag is **`--terminal-width` / `-w`**. Still insufficient for Warp bash rprompt.

### Working design

- User-local **oh-my-posh** (`posh-linux-amd64`) in `~/.local/bin`.
- User-local **zsh** (romkatv [zsh-bin](https://github.com/romkatv/zsh-bin)) — Warp can use real **`RPROMPT`**.
- Theme: shared **quick-term** layout with right block as Oh My Posh **`type: rprompt`** (not only `alignment: right` inside primary).
- Interactive `/bin/sh` or bash **exec’s zsh -l**.
- Canonical `HOME=/volume1/homes/<user>` + theme `mapped_locations` for both home paths.

## Prerequisites

- SSH access as a normal admin user (e.g. `robb`).
- `curl` on the NAS (present on DSM 7).
- Client terminal: Warp (or other) with a **Nerd Font**.
- Warp: **Settings → Appearance → Input → Input type → Shell (PS1)** (same as Mac quick-term).
- Arch: **x86_64** instructions below (`posh-linux-amd64`, `zsh-*-linux-x86_64`). Adjust for arm if needed.

## Install (user-local, no sudo)

Replace `USER` with the DSM username. Paths use both homes for robustness.

```bash
ssh your-nas
export HOME="${HOME:-/var/services/homes/USER}"
# Prefer volume path when present
if [ -d "/volume1/homes/USER" ]; then export HOME="/volume1/homes/USER"; fi
mkdir -p "$HOME/.local/bin" "$HOME/.config/oh-my-posh" "$HOME/.local/zsh-bin" "$HOME/.cache/oh-my-posh"
```

### 1. Oh My Posh binary

Do **not** rely on `install.sh` if `unzip` is missing.

```bash
# Pin or bump version as needed
OMP_VER=33.4.2
curl -fsSL "https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/v${OMP_VER}/posh-linux-amd64" \
  -o "$HOME/.local/bin/oh-my-posh"
chmod 755 "$HOME/.local/bin/oh-my-posh"
"$HOME/.local/bin/oh-my-posh" version
```

### 2. Portable zsh (romkatv/zsh-bin)

```bash
# Check latest asset name on GitHub releases; example:
ZSH_TGZ_URL="https://github.com/romkatv/zsh-bin/releases/download/v6.1.1/zsh-5.8-linux-x86_64.tar.gz"
curl -fL --retry 3 -o /tmp/zsh-bin.tar.gz "$ZSH_TGZ_URL"
rm -rf "$HOME/.local/zsh-bin"
mkdir -p "$HOME/.local/zsh-bin"
tar -xzf /tmp/zsh-bin.tar.gz -C "$HOME/.local/zsh-bin"
ln -sfn "$HOME/.local/zsh-bin/bin/zsh" "$HOME/.local/bin/zsh"
"$HOME/.local/bin/zsh" --version
```

### 3. Theme

Copy from this repo’s source of truth (from a machine that has the clone):

```bash
# From a workstation (scp may fail on DSM — prefer SSH):
base64 < shared/oh-my-posh/quick-term.omp.json | ssh your-nas \
  'HOME=/volume1/homes/USER; base64 -d > "$HOME/.config/oh-my-posh/quick-term.omp.json"'
```

Or install JSON on the NAS, then ensure:

1. Right block uses **`"type": "rprompt"`** (required for zsh `RPROMPT` under Warp).
2. Path segment includes Synology home maps:

```json
"mapped_locations": {
  "/volume1/homes/USER": "~",
  "/var/services/homes/USER": "~"
}
```

Also copy to `config.omp.json` (same content) if you want the legacy path.

See [os/synology/profile/quick-term.omp.json](../os/synology/profile/quick-term.omp.json) for a NAS-oriented copy of the theme (keep in sync with `shared/oh-my-posh/quick-term.omp.json` when possible; NAS copy may keep `rprompt` + mapped homes).

### 4. Shell startup files

Install the templates from this repo:

| NAS path | Template in repo |
|----------|------------------|
| `~/.zshrc` | [os/synology/profile/zshrc](../os/synology/profile/zshrc) |
| `~/.zprofile` | [os/synology/profile/zprofile](../os/synology/profile/zprofile) |
| `~/.bashrc` | [os/synology/profile/bashrc](../os/synology/profile/bashrc) |
| `~/.bash_profile` | [os/synology/profile/bash_profile](../os/synology/profile/bash_profile) |
| `~/.profile` | [os/synology/profile/profile](../os/synology/profile/profile) |

**Important (portable zsh):** set `fpath` to  
`$HOME/.local/zsh-bin/share/zsh/<ver>/functions` **before** `oh-my-posh init zsh`, and `autoload -Uz add-zsh-hook`. Otherwise init fails with `add-zsh-hook: function definition file not found`.

**Handoff:** interactive `sh`/`bash` should `exec` `$HOME/.local/bin/zsh -l`.

Skip handoff for debugging:

```bash
OH_MY_POSH_SKIP_ZSH=1 ssh your-nas
```

### 5. Verify

```bash
# New Warp tab (do not re-source inside an old block)
ssh your-nas

echo "ZSH_VERSION=$ZSH_VERSION"          # expect 5.8 (or installed ver)
echo "LOADED=$ENVIRONMENT_SETUP_OMP_LOADED"  # expect 1
command -v oh-my-posh
command -v zsh

# RPROMPT should include duration/time after precmd
# Visual: left OS/host/user/~ ; right duration + clock ; line 2 ╰─ $
```

Clear bad OMP cache after theme/init fixes:

```bash
rm -rf ~/.cache/oh-my-posh
```

## Warp notes

- **Input type: Shell (PS1)** — required for oh-my-posh chips.
- Prefer a **new SSH tab** after profile/theme changes (Warp nested re-init).
- Nerd Font on the **client**; fonts are not installed on the NAS.
- Separate duration chips on the far right can be **Warp’s UI**, not OMP — OMP duration lives in the themed rprompt.

## Optional later

- Entware: system `git`, `unzip`, packages (git segment needs `git` on PATH).
- Change DSM login shell to zsh only if supported and you accept DSM upgrade risk; user-local `exec zsh` is safer.
- Full `os/synology/setup.sh` automation (not shipped yet) — this doc is the source of truth until then.

## Related

- Shared theme docs: [shared/oh-my-posh/README.md](../shared/oh-my-posh/README.md)
- Root README Oh My Posh section: [README.md](../README.md#oh-my-posh-unified-prompt)
- Baseline stub: [docs/synology-baseline.md](synology-baseline.md)
- Templates: [os/synology/](../os/synology/)
