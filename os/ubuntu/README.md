# Ubuntu / WSL Ubuntu

```bash
# from this directory
./setup.sh
# or from repo root
./setup.sh
# or
bash os/ubuntu/setup.sh
```

Installs `.bashrc`, `.bash_profile`, `.profile`, and scripts into `~/.local/bin`.

WSL note: Warp `/mnt/c/...` paths live in `profile/overlays/wsl.sh` (installed only on WSL), not in the base bashrc.
