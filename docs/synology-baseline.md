# Synology DSM baseline

- Host example: **brockstation** (`ssh brockstation`), DSM 7.x, x86_64
- Oh My Posh + Warp SSH: **[synology-nas-oh-my-posh.md](synology-nas-oh-my-posh.md)** (user-local zsh + OMP; no full setup.sh yet)
- Templates: `os/synology/profile/`
- Prefer **no sudo** for prompt tooling; store data under shared folders / home
- Login shell remains DSM default `/bin/sh`; interactive sessions **exec** portable zsh
- `scp` often unavailable — push files over SSH
- Optional later: Entware (`git`, packages), automated `os/synology/setup.sh`

See also: [parity matrix](parity-matrix.md), [shared Oh My Posh](../shared/oh-my-posh/README.md).
