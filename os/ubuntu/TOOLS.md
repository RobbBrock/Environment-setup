# Ubuntu / WSL tools

`os/ubuntu/setup.sh` best-effort installs the baseline below via shared `ensure-*` helpers (passwordless sudo preferred).

| Tool | Install / notes |
|------|-----------------|
| build-essential, curl, wget, unzip, gnupg | apt — via `ensure-cli-tools` |
| eza | apt — aliases `e` / `ea` / `et` |
| lsd + bat/batcat | apt — aliases `lsda` / `lsdl` (bat wrapper if only `batcat`) |
| ripgrep (`rg`) | apt — alias helper `rgb` |
| fd / fdfind | apt `fd-find` + `fd` wrapper |
| btop, htop, jq, tree, ncdu, duf, fzf, tmux | apt — via `ensure-cli-tools` |
| yq, dust, procs | apt when available, else GitHub release binary |
| pipx, python3-pip, python3-venv | apt |
| gh | `ensure-gh` (GitHub CLI apt repo or package) |
| uv | `ensure-uv` — https://docs.astral.sh/uv/ |
| oh-my-posh | `ensure-oh-my-posh` — theme still copied by setup |
| Node 22 + npm | `ensure-node` (NodeSource); npm prefix `~/.npm-global` |

## VS Code / Insiders on remote Linux

Do **not** expect the `code` / `code-insiders` host CLIs to behave like WSL.

- **WSL:** Windows VS Code uses the WSL extension and can open Linux paths from the Windows app.
- **Remote VM/SSH:** use **VS Code / Insiders Remote - SSH** from your laptop. The remote server bits are installed automatically on first connect; a full desktop `code` package on the VM is unnecessary.

`update-packages` may still download the headless VS Code CLI helpers into `~/.local/vscode-cli` when run; that is optional and separate from Remote-SSH.

## Re-run ensures without full setup

```bash
ensure-cli-tools
ensure-oh-my-posh
ensure-uv
ensure-node
ensure-gh
```
