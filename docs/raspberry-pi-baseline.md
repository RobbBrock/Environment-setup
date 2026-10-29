# Raspberry Pi OS baseline

- Per-OS setup: `os/raspberry-pi/setup.sh`
- APT `full-upgrade` via `os/raspberry-pi/bin/update-packages`
- Minimal bashrc (`os/raspberry-pi/profile/bashrc`; no WSL paths)
- VS Code CLI opt-in only (`UPDATE_VSCODE_CLI=1`)
- System pip → `SKIPPED_SYSTEM` (PEP 668); use uv/pipx/venv
- EEPROM status only (`rpi-eeprom-update`); no auto flash

See also: [parity matrix](parity-matrix.md), [update-packages resolution](update-packages-resolution.md).
