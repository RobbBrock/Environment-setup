#!/usr/bin/env bash
# macOS bootstrap — reuses Ubuntu-style bash profiles as a starting point.
# Prefer zsh on modern macOS; this also writes ~/.zshrc to source bashrc-compatible bits if needed.
set -euo pipefail

OS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${OS_ROOT}/.." && pwd)"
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
if [[ ! -f "${ZSHRC}" ]] || [[ "${FORCE}" == "1" ]]; then
  backup_if_exists "${ZSHRC}"
  cat > "${ZSHRC}" <<'EOF'
# Managed starter from RobbBrock/Environment-setup (macOS)
export PATH="$HOME/.local/bin:$PATH"
if [ -f "$HOME/.config/environment-setup/secrets.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$HOME/.config/environment-setup/secrets.env"
  set +a
fi
# Optional: mirror bash aliases by sourcing bashrc interactive sections carefully,
# or maintain a dedicated zsh config over time.
EOF
  echo "  wrote ~/.zshrc starter"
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
echo "Done. Open a new terminal or: source ~/.zshrc"
