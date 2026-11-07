# shellcheck shell=sh
# Shared Oh My Posh init for interactive shells (including root after sudo -s).
# Sourced from /etc/bash.bashrc, /root/.bashrc, /etc/zshrc, etc.
#
# Safe to source multiple times; skips non-interactive shells.

# Interactive only (bash/zsh/ksh-style)
case $- in
  *i*) ;;
  *) return 0 2>/dev/null || exit 0 ;;
esac

# Avoid double-init in the same shell
if [ -n "${ENVIRONMENT_SETUP_OMP_LOADED:-}" ]; then
  return 0 2>/dev/null || exit 0
fi

# Locate oh-my-posh binary
_omp_bin=""
if command -v oh-my-posh >/dev/null 2>&1; then
  _omp_bin="$(command -v oh-my-posh)"
else
  for _c in \
    /usr/local/bin/oh-my-posh \
    /home/robb/.local/bin/oh-my-posh \
    /Users/robb/.local/bin/oh-my-posh \
    /opt/homebrew/bin/oh-my-posh
  do
    if [ -x "$_c" ]; then
      _omp_bin="$_c"
      # Ensure future command -v works in this shell
      case ":$PATH:" in
        *":$(dirname "$_c"):"*) ;;
        *) PATH="$(dirname "$_c"):$PATH"; export PATH ;;
      esac
      break
    fi
  done
fi

if [ -z "$_omp_bin" ]; then
  unset _omp_bin _c
  return 0 2>/dev/null || exit 0
fi

# Theme: prefer invoking user's home when sudo, else root paths, else robb defaults
_omp_cfg=""
_omp_home_candidates=""
if [ -n "${SUDO_USER:-}" ]; then
  # Approximate home for sudo user without relying on getent (macOS differences)
  case "$(uname -s 2>/dev/null)" in
    Darwin) _omp_home_candidates="/Users/${SUDO_USER}" ;;
    *) _omp_home_candidates="/home/${SUDO_USER}" ;;
  esac
fi
_omp_home_candidates="${_omp_home_candidates} ${HOME:-} /home/robb /Users/robb /root /var/root"

for _h in $_omp_home_candidates; do
  [ -n "$_h" ] || continue
  for _c in \
    "$_h/.config/oh-my-posh/quick-term.omp.json" \
    "$_h/.config/oh-my-posh/config.omp.json"
  do
    if [ -f "$_c" ]; then
      _omp_cfg="$_c"
      break 2
    fi
  done
done

# System-wide theme installed for root/sudo
if [ -z "$_omp_cfg" ] && [ -f /etc/oh-my-posh/quick-term.omp.json ]; then
  _omp_cfg="/etc/oh-my-posh/quick-term.omp.json"
fi

# Detect shell name for oh-my-posh init
_omp_shell="bash"
if [ -n "${ZSH_VERSION:-}" ]; then
  _omp_shell="zsh"
elif [ -n "${BASH_VERSION:-}" ]; then
  _omp_shell="bash"
else
  case "${0##*/}" in
    zsh|-zsh) _omp_shell="zsh" ;;
    bash|-bash) _omp_shell="bash" ;;
  esac
fi

if [ -n "$_omp_cfg" ]; then
  # shellcheck disable=SC2091
  eval "$("$_omp_bin" init "$_omp_shell" --config "$_omp_cfg")"
else
  eval "$("$_omp_bin" init "$_omp_shell")"
fi

ENVIRONMENT_SETUP_OMP_LOADED=1
export ENVIRONMENT_SETUP_OMP_LOADED

unset _omp_bin _omp_cfg _omp_shell _omp_home_candidates _h _c
