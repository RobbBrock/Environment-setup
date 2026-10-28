# Cross-OS parity matrix

| Feature | Windows | Ubuntu/WSL | macOS | Raspberry Pi OS |
|---------|---------|------------|-------|-----------------|
| OS packages | Scoop/Winget/Choco | APT (+ Snap) | Homebrew | APT full-upgrade |
| npm user global | Yes | Yes (no sudo) | Yes | Yes |
| uv self + tools | Yes | shared module | shared module | shared module |
| pip/pipx | SAC-safe pip | pipx; skip system pip | pipx/skip system | skip system |
| cargo/gem/mise | Yes | shared module | shared module | shared module |
| Copilot CLI | Yes | Yes | Yes | if installed |
| Grok | Yes | Yes | Yes | if installed |
| VS Code CLI | desktop/winget | arch-aware | darwin arch | opt-in arm64 |
| download-zscout | ps1 | shared/bin | shared/bin | shared/bin |
| bashrc overlays | n/a | WSL overlay | optional | optional |
