# Raspberry Pi OS tools
| Tool | Install |
|------|---------|
| apt full-upgrade | via `update-packages` |
| gh | apt or official deb — also **ensured by setup** via `shared/bin/ensure-gh` |
| uv | optional |
| VS Code CLI | opt-in `UPDATE_VSCODE_CLI=1 update-packages` |
| eza | `sudo apt install eza` when packaged — aliases `e` / `ea` / `et` via `shared/shell/ls-aliases.sh` |
| lsd | `sudo apt install lsd` — helpers `lsda` / `lsdl` (pipe through bat) |
| bat | `sudo apt install bat` (binary may be `batcat`; setup links `bat`) |
| fzf / less | apt |
