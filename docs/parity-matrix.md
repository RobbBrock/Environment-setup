# Cross-OS parity matrix

| Feature | Windows | Ubuntu/WSL | macOS | Raspberry Pi OS |
|---------|---------|------------|-------|-----------------|
| OS packages | Scoop/Winget/Choco | APT (+ Snap) | Homebrew | APT full-upgrade |
| npm user global | Yes | Yes (no sudo) | Yes | Yes |
| uv self + tools | Yes | shared module | shared module | shared module |
| pip/pipx | SAC-safe pip | pipx; system pip → `SKIPPED_SYSTEM` (not FAIL) | same shared module | same |
| cargo/gem/mise | Yes (auto cargo-update + rustup when present) | shared module; `~/.cargo/bin` on PATH; gem skips if not writable | same + brew rust upgrade | same |
| .NET SDKs (stable + preview if installed) | winget `Microsoft.DotNet.SDK.<N>` + `Microsoft.DotNet.SDK.Preview` | shared `dotnet.sh` (APT / install script, preview quality) | shared `dotnet.sh` (brew / install script, preview quality) | shared `dotnet.sh` |
| Copilot CLI | Yes | Yes | Yes | if installed |
| Grok | Yes | Yes | Yes | if installed |
| VS Code CLI | desktop/winget | arch-aware | darwin arch | opt-in arm64 |
| download-zscout | ps1 | shared/bin | shared/bin | shared/bin |
| bashrc overlays | n/a | WSL overlay | optional | optional |
| eza (`e` / `ea` / `et`) | winget + pwsh aliases | apt + shared `ls-aliases.sh` | brew + shared `ls-aliases.sh` | apt + shared `ls-aliases.sh` |
| lsd (`lsda` / `lsdl`) + `rgb` | scoop/winget + pwsh functions | apt + shared `ls-aliases.sh` (bat/batcat) | brew + shared `ls-aliases.sh` | apt + shared `ls-aliases.sh` |

## Synology DSM

Not a full `update-packages` target yet. Prompt/SSH baseline:

| Feature | Synology DSM |
|---------|----------------|
| OS packages | DSM Package Center / optional Entware |
| Oh My Posh | User-local binary + **zsh** (Warp rprompt) — [synology-nas-oh-my-posh.md](synology-nas-oh-my-posh.md) |
| Login shell | `/bin/sh` → exec portable zsh |
| setup script | Templates only (`os/synology/`); no `setup.sh` yet |
| scp | Often disabled; use SSH file transfer |

Baseline: [synology-baseline.md](synology-baseline.md).
