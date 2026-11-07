# WSL (Ubuntu) baseline

Distro: **Ubuntu** on **WSL2**  
User home: `/home/robb`  
Kernel host: Windows laptop (see Windows docs for SAC; WSL is not subject to those PE blocks).

## Key tools

| Tool | Notes |
|------|--------|
| git | `/usr/bin/git` (e.g. 2.43.x) — HTTPS works with distro defaults |
| python3 | `/usr/bin/python3` (e.g. 3.12.x) |
| pip | `pip3` / `python3 -m pip` after `python3-pip` install |
| python3-venv | Installed for virtual environments |
| uv | `~/.local/bin/uv` |
| npm | Global npm under user/npm-global patterns; `update-packages` may bump CLI |
| Node | Nodesource apt channel (e.g. Node 24.x) |

## pip install (2026-10-28)

```bash
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y python3-pip python3-venv
```

Verified:

```bash
pip3 --version                 # pip 24.x on Python 3.12
python3 -m pip --version
python3 -m pip check           # No broken requirements
```

### PEP 668

System Python is **externally managed**. Global `pip install <pkg>` is expected to fail with `externally-managed-environment`.

Prefer:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install ...
# or
uv pip install ...
```

## update-packages (WSL)

Repo source: `os/ubuntu/bin/update-packages` (installed to `~/.local/bin/update-packages`).

Covers apt (including a Warp apt signing-key refresh when that repo is configured), optional snap, user-level npm, arch-aware VS Code CLIs, Copilot CLI, Grok Build, plus shared modules (`shared/update/`) for uv/pipx/cargo/.NET when present.

Unix scripts in this repo must stay **LF**. CRLF checkouts break `shared/update/load-all.sh` under bash (`$do\r` syntax errors). `.gitattributes` forces LF for `shared/update/*` and `os/ubuntu/bin/*`.

After a run that notices a newer npm major, upgrade with:

```bash
npm install -g npm@<version>
```

Example completed 2026-10-28: global npm → **12.2.1**.

## Related doc

- [application-control-and-tooling.md](application-control-and-tooling.md) (Windows SAC incident; WSL pip parity section)
