#!/usr/bin/env bash
# Install Environment-setup profiles and bin scripts for Ubuntu / WSL Ubuntu.
set -euo pipefail

OS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${OS_ROOT}/../.." && pwd)"
FORCE="${FORCE:-0}"

echo "Environment-setup Ubuntu install"
echo "  os root: ${OS_ROOT}"

mkdir -p "${HOME}/.local/bin" "${HOME}/.config/environment-setup"

backup_if_exists() {
  local dst="$1"
  if [[ -e "${dst}" && "${FORCE}" != "1" ]]; then
    local bak="${dst}.bak-$(date +%Y%m%d%H%M%S)"
    cp -a "${dst}" "${bak}"
    echo "  backup ${dst} -> ${bak}"
  fi
}

install_dot() {
  local src_name="$1"
  local dst_name="$2"
  local src="${OS_ROOT}/profile/${src_name}"
  local dst="${HOME}/${dst_name}"
  [[ -f "${src}" ]] || return 0
  backup_if_exists "${dst}"
  cp -a "${src}" "${dst}"
  echo "  profile ${dst_name}"
}

install_dot bashrc .bashrc
install_dot bash_profile .bash_profile
install_dot profile .profile
# gitconfig is optional / machine-specific — install as example only
if [[ -f "${OS_ROOT}/profile/gitconfig" ]]; then
  cp -a "${OS_ROOT}/profile/gitconfig" "${HOME}/.config/environment-setup/gitconfig.example"
  echo "  wrote ~/.config/environment-setup/gitconfig.example (not overwriting ~/.gitconfig)"
fi

# bin scripts
shopt -s nullglob
for f in "${OS_ROOT}/bin"/*; do
  base="$(basename "${f}")"
  case "${base}" in
    SYMLINKS.txt|FILES.txt|*.bak) continue ;;
  esac
  cp -a "${f}" "${HOME}/.local/bin/${base}"
  chmod +x "${HOME}/.local/bin/${base}" || true
  echo "  bin ${base}"
done
shopt -u nullglob

# secrets example
if [[ -f "${REPO_ROOT}/shared/secrets.env.example" ]]; then
  cp -a "${REPO_ROOT}/shared/secrets.env.example" \
    "${HOME}/.config/environment-setup/secrets.env.example"
fi

# Ensure ~/.local/bin on PATH in this session
case ":${PATH}:" in
  *":${HOME}/.local/bin:"*) ;;
  *) export PATH="${HOME}/.local/bin:${PATH}" ;;
esac

echo

# Host overlays
OVERLAY_DST="$HOME/.config/environment-setup/overlays"
mkdir -p "$OVERLAY_DST"
if grep -qi microsoft /proc/version 2>/dev/null || [ -n "${WSL_DISTRO_NAME:-}" ]; then
  if [ -f "${OS_ROOT}/profile/overlays/wsl.sh" ]; then
    cp -a "${OS_ROOT}/profile/overlays/wsl.sh" "$OVERLAY_DST/wsl.sh"
    echo "  overlay wsl.sh"
  fi
fi
# Remember repo root for update-packages shared modules
echo "export ENV_SETUP_ROOT=\"${REPO_ROOT}\"" > "$HOME/.config/environment-setup/env.sh"
echo "  wrote env.sh (ENV_SETUP_ROOT)"


# Portable shared bin scripts
if [ -d "${REPO_ROOT}/shared/bin" ]; then
  for f in "${REPO_ROOT}/shared/bin"/*; do
    [ -f "$f" ] || continue
    base="$(basename "$f")"
    cp -a "$f" "$HOME/.local/bin/$base"
    chmod +x "$HOME/.local/bin/$base" || true
    echo "  shared-bin $base"
  done
fi

# Shared shell snippets (eza/lsd/bat aliases for bash/zsh)
if [ -d "${REPO_ROOT}/shared/shell" ]; then
  mkdir -p "${HOME}/.config/environment-setup/shell"
  for f in "${REPO_ROOT}/shared/shell"/*; do
    [ -f "$f" ] || continue
    base="$(basename "$f")"
    cp -a "$f" "${HOME}/.config/environment-setup/shell/${base}"
    echo "  shell ${base}"
  done
fi

# Oh My Posh shared quick-term theme (same prompt on macOS / Linux / Windows)
if [[ -f "${REPO_ROOT}/shared/oh-my-posh/quick-term.omp.json" ]]; then
  mkdir -p "${HOME}/.config/oh-my-posh"
  cp -a "${REPO_ROOT}/shared/oh-my-posh/quick-term.omp.json" \
    "${HOME}/.config/oh-my-posh/quick-term.omp.json"
  cp -a "${REPO_ROOT}/shared/oh-my-posh/quick-term.omp.json" \
    "${HOME}/.config/oh-my-posh/config.omp.json"
  echo "  oh-my-posh theme -> ~/.config/oh-my-posh/quick-term.omp.json"
fi

# Oh My Posh for root / sudo -s (needs passwordless or interactive sudo)
if [[ -f "${REPO_ROOT}/shared/oh-my-posh/install-root-prompt.sh" ]]; then
  chmod +x "${REPO_ROOT}/shared/oh-my-posh/install-root-prompt.sh" || true
  if sudo -n true 2>/dev/null; then
    sudo -n "${REPO_ROOT}/shared/oh-my-posh/install-root-prompt.sh" \
      "${REPO_ROOT}/shared/oh-my-posh/init-interactive.sh"
  else
    echo "  note: run with sudo to enable Oh My Posh after 'sudo -s':"
    echo "    sudo ${REPO_ROOT}/shared/oh-my-posh/install-root-prompt.sh"
  fi
fi

# run_ensure NAME — prefer ~/.local/bin copy, else repo shared/bin
run_ensure() {
  local name="$1"
  if [[ -x "${HOME}/.local/bin/${name}" ]]; then
    "${HOME}/.local/bin/${name}" || true
  elif [[ -x "${REPO_ROOT}/shared/bin/${name}" ]]; then
    "${REPO_ROOT}/shared/bin/${name}" || true
  fi
}

# CLI baseline for aliases (e/ea/et, lsda/lsdl, rgb) + nice-to-haves
run_ensure ensure-cli-tools
# eza alone (subset) if ensure-cli-tools missing on older checkouts
run_ensure ensure-eza

# Oh My Posh binary (theme already copied above)
run_ensure ensure-oh-my-posh

# uv + Node for update-packages shared modules / npm section
run_ensure ensure-uv
run_ensure ensure-node

# GitHub CLI (gh) for PR workflow
run_ensure ensure-gh

# Agent-friendly sudo (WSL defaults to passwordless after one interactive install)
run_ensure ensure-agent-sudo

# gh auth for non-interactive agents (token / Windows import / status)
run_ensure ensure-gh-auth

# cargo-update when cargo/rust is present (~/.cargo/bin on PATH)
run_ensure ensure-cargo-update

echo "Done. Open a new terminal (preferred) or: source ~/.bashrc"
echo "Optional: cp ~/.config/environment-setup/secrets.env.example ~/.config/environment-setup/secrets.env"
echo "Agent auth: ensure-agent-sudo (one-time sudo password) and ensure-gh-auth (or gh auth login)."
echo "Tools: ensure-cli-tools / ensure-oh-my-posh / ensure-uv / ensure-node / ensure-gh / ensure-cargo-update (best-effort during setup)."
