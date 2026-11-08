# Agent auth: sudo + GitHub CLI

Goal: Warp/Oz agents should run package installs and `gh` without stopping for a password on every command.

## sudo (`ensure-agent-sudo`)

Installs `/etc/sudoers.d/zz-environment-setup-agent` for the current user.

| `ENV_SETUP_SUDO_MODE` | Behavior |
|----------------------|----------|
| `auto` (default) | WSL → `nopasswd`; other Unix → `timeout` |
| `nopasswd` | Passwordless `sudo` for your user (best for agents on personal machines) |
| `timeout` | Long credential cache (`ENV_SETUP_SUDO_TIMEOUT` minutes, default **480**; use `-1` until reboot) |
| `skip` | No change |

**One-time:** run in an interactive terminal (password once to write sudoers):

```bash
ensure-agent-sudo
# or force passwordless everywhere:
ENV_SETUP_SUDO_MODE=nopasswd ensure-agent-sudo
```

**Revert:**

```bash
sudo rm -f /etc/sudoers.d/zz-environment-setup-agent
```

Setup scripts call this best-effort. Non-interactive setup prints the command if sudo is not yet configured.

## GitHub CLI (`ensure-gh-auth` / `Ensure-GitHubAuth.ps1`)

| Step | Action |
|------|--------|
| 1 | If `gh auth status` OK → `gh auth setup-git` |
| 2 | Else use `GH_TOKEN` / `GITHUB_TOKEN` from env or `~/.config/environment-setup/secrets.env` |
| 3 | On WSL, import token from Windows `gh.exe` when logged in there |
| 4 | Else print one-time `gh auth login -h github.com -p https -w` |

Windows setup runs `Ensure-GitHubAuth.ps1 -Soft`. Unix setups run `ensure-gh-auth` after `ensure-gh`.

### WSL note

Windows and WSL keep **separate** `gh` logins. After `gh auth login` on Windows:

```bash
ensure-gh-auth   # imports Windows token into WSL when possible
```

Or put a PAT in `secrets.env` (never commit it).

## Profiles

Ubuntu `~/.bashrc` sources `env.sh` + `secrets.env` even for non-interactive shells, and exports `GITHUB_TOKEN`/`GH_TOKEN` from `gh auth token` when unset so child tools see a token without prompting.
