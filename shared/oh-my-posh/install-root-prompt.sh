#!/usr/bin/env bash
# Install Oh My Posh prompt for root / sudo -s interactive shells.
# Usage: sudo install-root-prompt.sh [path-to-init-interactive.sh]
set -euo pipefail

INIT_SRC="${1:-}"
if [[ -z "${INIT_SRC}" ]]; then
  INIT_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/init-interactive.sh"
fi
if [[ ! -f "${INIT_SRC}" ]]; then
  echo "init-interactive.sh not found: ${INIT_SRC}" >&2
  exit 1
fi

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run as root: sudo $0 $*" >&2
  exit 1
fi

SHARE_DIR="/usr/local/share/environment-setup"
INIT_DST="${SHARE_DIR}/oh-my-posh-init-interactive.sh"
MARKER_BEGIN="# >>> environment-setup oh-my-posh >>>"
MARKER_END="# <<< environment-setup oh-my-posh <<<"

mkdir -p "${SHARE_DIR}" /usr/local/bin
cp -f "${INIT_SRC}" "${INIT_DST}"
chmod 644 "${INIT_DST}"
echo "  installed ${INIT_DST}"

# Symlink oh-my-posh for root PATH
OMP_BIN=""
for c in \
  /home/robb/.local/bin/oh-my-posh \
  /Users/robb/.local/bin/oh-my-posh \
  /usr/local/bin/oh-my-posh \
  /opt/homebrew/bin/oh-my-posh
do
  if [[ -x "${c}" ]]; then
    OMP_BIN="${c}"
    break
  fi
done
if [[ -n "${OMP_BIN}" && "${OMP_BIN}" != "/usr/local/bin/oh-my-posh" ]]; then
  ln -sfn "${OMP_BIN}" /usr/local/bin/oh-my-posh
  echo "  linked /usr/local/bin/oh-my-posh -> ${OMP_BIN}"
fi

# Root home differs by OS. macOS uses /var/root; modern sealed volumes have no writable /root.
detect_root_home() {
  case "$(uname -s)" in
    Darwin)
      local h=""
      h="$(dscl . -read /Users/root NFSHomeDirectory 2>/dev/null | awk '{print $2; exit}')"
      printf '%s\n' "${h:-/var/root}"
      ;;
    *)
      printf '%s\n' "/root"
      ;;
  esac
}
ROOT_HOME="$(detect_root_home)"
echo "  root home -> ${ROOT_HOME}"

# Theme readable by root (copy into /etc if user theme exists)
THEME_SRC=""
for c in \
  /home/robb/.config/oh-my-posh/quick-term.omp.json \
  /Users/robb/.config/oh-my-posh/quick-term.omp.json
do
  if [[ -f "${c}" ]]; then
    THEME_SRC="${c}"
    break
  fi
done
if [[ -n "${THEME_SRC}" ]]; then
  mkdir -p /etc/oh-my-posh
  cp -f "${THEME_SRC}" /etc/oh-my-posh/quick-term.omp.json
  chmod 644 /etc/oh-my-posh/quick-term.omp.json
  # Prefer system theme for root by ensuring root-home config points at it
  mkdir -p "${ROOT_HOME}/.config/oh-my-posh"
  cp -f /etc/oh-my-posh/quick-term.omp.json "${ROOT_HOME}/.config/oh-my-posh/quick-term.omp.json"
  cp -f /etc/oh-my-posh/quick-term.omp.json "${ROOT_HOME}/.config/oh-my-posh/config.omp.json"
  echo "  theme -> ${ROOT_HOME}/.config/oh-my-posh/quick-term.omp.json"
fi

SNIPPET=$(cat <<EOF
${MARKER_BEGIN}
# Oh My Posh for interactive shells (including sudo -s / root)
if [ -f ${INIT_DST} ]; then
  # shellcheck disable=SC1091
  . ${INIT_DST}
fi
${MARKER_END}
EOF
)

install_snippet() {
  local file="$1"
  local dir
  dir="$(dirname "${file}")"
  mkdir -p "${dir}"
  if [[ ! -f "${file}" ]]; then
    # minimal interactive stub
    if [[ "${file}" == *zsh* ]]; then
      printf '%s\n' '# /var/root or system zshrc fragment' >"${file}"
    else
      printf '%s\n' '# root bashrc fragment' '[ -z "${PS1:-}" ] && return' >"${file}"
    fi
  fi
  if grep -qF "${MARKER_BEGIN}" "${file}" 2>/dev/null; then
    # Replace existing block
    local tmp
    tmp="$(mktemp)"
    awk -v b="${MARKER_BEGIN}" -v e="${MARKER_END}" '
      $0 == b {skip=1; next}
      $0 == e {skip=0; next}
      !skip {print}
    ' "${file}" >"${tmp}"
    cat "${tmp}" >"${file}"
    rm -f "${tmp}"
  fi
  printf '\n%s\n' "${SNIPPET}" >>"${file}"
  echo "  updated ${file}"
}

# Linux / WSL / Pi: bash
if [[ -f /etc/bash.bashrc ]] || [[ "$(uname -s)" != "Darwin" ]]; then
  install_snippet /etc/bash.bashrc
  install_snippet "${ROOT_HOME}/.bashrc"
fi

# macOS: zsh system + root home (/var/root, not Linux /root)
if [[ "$(uname -s)" == "Darwin" ]]; then
  install_snippet /etc/zshrc
  install_snippet "${ROOT_HOME}/.zshrc"
  # bash sudo -s still possible
  install_snippet "${ROOT_HOME}/.bashrc"
fi

# profile.d for login shells (Linux)
if [[ -d /etc/profile.d ]]; then
  cat > /etc/profile.d/zz-environment-setup-omp.sh <<EOF
# Interactive login shells: load Oh My Posh (root + users)
${MARKER_BEGIN}
if [ -f ${INIT_DST} ]; then
  . ${INIT_DST}
fi
${MARKER_END}
EOF
  chmod 644 /etc/profile.d/zz-environment-setup-omp.sh
  echo "  wrote /etc/profile.d/zz-environment-setup-omp.sh"
fi

echo "Done. Test: sudo -s   # should show Oh My Posh + Elevated"
