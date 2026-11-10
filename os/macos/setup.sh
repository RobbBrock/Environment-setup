#!/usr/bin/env bash
# macOS bootstrap — reuses Ubuntu-style bash profiles as a starting point.
# Prefer zsh on modern macOS; this also writes ~/.zshrc to source bashrc-compatible bits if needed.
set -euo pipefail

OS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${OS_ROOT}/../.." && pwd)"
FORCE="${FORCE:-0}"

echo "Environment-setup macOS install"
mkdir -p "${HOME}/.local/bin" "${HOME}/.config/environment-setup"

backup_if_exists() {
  local dst="$1"
  if [[ -e "${dst}" && "${FORCE}" != "1" ]]; then
    cp -a "${dst}" "${dst}.bak-$(date +%Y%m%d%H%M%S)"
  fi
}

for pair in "bashrc:.bashrc" "bash_profile:.bash_profile" "profile:.profile"; do
  src="${OS_ROOT}/profile/${pair%%:*}"
  dst="${HOME}/${pair##*:}"
  [[ -f "${src}" ]] || continue
  backup_if_exists "${dst}"
  cp -a "${src}" "${dst}"
  echo "  profile ${pair##*:}"
done

# zsh: source bashrc-compatible file if no custom zshrc managed yet
ZSHRC="${HOME}/.zshrc"
if [[ -f "${OS_ROOT}/profile/zshrc" ]]; then
  backup_if_exists "${ZSHRC}"
  cp -a "${OS_ROOT}/profile/zshrc" "${ZSHRC}"
  echo "  profile .zshrc"
elif [[ ! -f "${ZSHRC}" ]] || [[ "${FORCE}" == "1" ]]; then
  backup_if_exists "${ZSHRC}"
  echo "export PATH="$HOME/.local/bin:$PATH"" > "${ZSHRC}"
  echo "  wrote minimal ~/.zshrc"
fi

shopt -s nullglob
for f in "${OS_ROOT}/bin"/*; do
  base="$(basename "${f}")"
  case "${base}" in SYMLINKS.txt|FILES.txt|*.bak) continue ;; esac
  cp -a "${f}" "${HOME}/.local/bin/${base}"
  chmod +x "${HOME}/.local/bin/${base}" || true
  echo "  bin ${base}"
done
shopt -u nullglob

cp -a "${REPO_ROOT}/shared/secrets.env.example" \
  "${HOME}/.config/environment-setup/secrets.env.example" 2>/dev/null || true

mkdir -p "$HOME/.config/environment-setup"
echo "export ENV_SETUP_ROOT=\"${REPO_ROOT}\"" > "$HOME/.config/environment-setup/env.sh"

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

# Oh My Posh for root / sudo -s (zsh)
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

# eza (modern ls) for e / ea / et aliases in zshrc/bashrc
if [[ -x "${HOME}/.local/bin/ensure-eza" ]]; then
  "${HOME}/.local/bin/ensure-eza" || true
elif [[ -x "${REPO_ROOT}/shared/bin/ensure-eza" ]]; then
  "${REPO_ROOT}/shared/bin/ensure-eza" || true
fi

# GitHub CLI (gh) for PR workflow
if [[ -x "${HOME}/.local/bin/ensure-gh" ]]; then
  "${HOME}/.local/bin/ensure-gh" || true
elif [[ -x "${REPO_ROOT}/shared/bin/ensure-gh" ]]; then
  "${REPO_ROOT}/shared/bin/ensure-gh" || true
fi

if [[ -x "${HOME}/.local/bin/ensure-agent-sudo" ]]; then
  "${HOME}/.local/bin/ensure-agent-sudo" || true
elif [[ -x "${REPO_ROOT}/shared/bin/ensure-agent-sudo" ]]; then
  "${REPO_ROOT}/shared/bin/ensure-agent-sudo" || true
fi

if [[ -x "${HOME}/.local/bin/ensure-gh-auth" ]]; then
  "${HOME}/.local/bin/ensure-gh-auth" || true
elif [[ -x "${REPO_ROOT}/shared/bin/ensure-gh-auth" ]]; then
  "${REPO_ROOT}/shared/bin/ensure-gh-auth" || true
fi

echo "Done. Open a new terminal (preferred) or: source ~/.zshrc"
echo "Agent auth: ensure-agent-sudo and ensure-gh-auth (one-time)."
