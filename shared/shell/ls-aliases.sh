# shellcheck shell=bash
# Shared list helpers for bash/zsh — parity with Windows PowerShell profile:
#   e / ea / et (eza), el/ezal / ezaa (eza | bat), lsda / lsdl (lsd | bat), rgb (rg | bat)
# Installed to ~/.config/environment-setup/shell/ by os/*/setup.sh and sourced from profiles.

# less >= 633 treats Unicode Private Use Area as binary and prints <U+F115>
# instead of Nerd Font glyphs. bat pages through less by default, so lsda|bat
# shows escapes. LESSUTFCHARDEF marks PUA ranges as printable (:p).
# Parity with os/windows/profile Microsoft.PowerShell_profile.ps1 (LESSUTFCHARDEF).
# See nerd-fonts wiki / less issue #275.
if [ -z "${LESSUTFCHARDEF:-}" ]; then
  export LESSUTFCHARDEF='e000-f8ff:p,f0000-ffffd:p,100000-10fffd:p'
fi
if [ -z "${LESSCHARSET:-}" ]; then
  export LESSCHARSET=utf-8
fi

# Debian/Ubuntu ship bat as batcat.
if ! command -v bat >/dev/null 2>&1 && command -v batcat >/dev/null 2>&1; then
  alias bat='batcat'
fi

_env_setup_bat() {
  if command -v bat >/dev/null 2>&1; then
    command bat "$@"
  elif command -v batcat >/dev/null 2>&1; then
    command batcat "$@"
  else
    printf '%s\n' 'bat not found on PATH (install bat, or batcat on Debian/Ubuntu)' >&2
    return 127
  fi
}

# bat 0.25+ accepts --style=-header-filename (disable one component).
# Ubuntu 24.04 ships bat 0.24 which rejects that and errors — fall back.
_env_setup_bat_pipe_style() {
  if [ -z "${_ENV_SETUP_BAT_PIPE_STYLE:-}" ]; then
    if _env_setup_bat --help 2>&1 | grep -qF -- '-header-filename'; then
      _ENV_SETUP_BAT_PIPE_STYLE='-header-filename'
    else
      _ENV_SETUP_BAT_PIPE_STYLE='numbers,grid'
    fi
  fi
  printf '%s' "${_ENV_SETUP_BAT_PIPE_STYLE}"
}

# eza (modern ls) — e / ea / et (no pager); ezal / ezaa (paged like lsdl / lsda)
if command -v eza >/dev/null 2>&1; then
  alias e='eza'
  alias ea='eza -l -h -a --git --icons=always'
  alias et='eza -l -h -T --git --icons=always'
fi

_env_setup_eza_help() {
  cat <<'EOF'
eza helpers (bash/zsh — Environment-setup)

  e      eza
  ea     eza -l -h -a --git --icons=always          (no pager)
  et     eza -l -h -T --git --icons=always          (tree, no pager)
  el/ezal  eza -l ... | bat                         (paged; like lsdl)
  ezaa     eza -la ... | bat                        (paged; like lsda)
EOF
}

ezal() {
  case "${1:-}" in
    -h | --help | -help | -\?)
      _env_setup_eza_help
      return 0
      ;;
  esac
  if ! command -v eza >/dev/null 2>&1; then
    printf '%s\n' 'eza not found on PATH' >&2
    return 127
  fi
  if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
    printf '%s\n' 'bat not found on PATH (sudo apt install bat, or brew install bat)' >&2
    return 127
  fi
  command eza -l -h --git --group-directories-first --color=always --icons=always "$@" \
    | _env_setup_bat --style="$(_env_setup_bat_pipe_style)" --color=always --paging=auto --pager "less -RFX"
}
# Short name for paged eza -l
alias el='ezal'

ezaa() {
  case "${1:-}" in
    -h | --help | -help | -\?)
      _env_setup_eza_help
      return 0
      ;;
  esac
  if ! command -v eza >/dev/null 2>&1; then
    printf '%s\n' 'eza not found on PATH' >&2
    return 127
  fi
  if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
    printf '%s\n' 'bat not found on PATH (sudo apt install bat, or brew install bat)' >&2
    return 127
  fi
  command eza -l -h -a --git --group-directories-first --color=always --icons=always "$@" \
    | _env_setup_bat --style="$(_env_setup_bat_pipe_style)" --color=always --paging=auto --pager "less -RFX"
}

_env_setup_lsd_help() {
  cat <<'EOF'
lsd aliases (bash/zsh — Environment-setup)

Usage:
  lsda [FILE]... [lsd options]
  lsdl [FILE]... [lsd options]
  lsda --help

Aliases:
  lsda    lsd -la --group-directories-first --color=always --icon=always | bat ...
          long listing including hidden entries (dirs first, no STDIN header)
  lsdl    lsd -l --group-directories-first --color=always --icon=always | bat ...
          long listing; pages only when taller than the viewport (output stays after q)

Notes:
  Extra arguments are forwarded to lsd after the fixed flags.
  Piping to bat is not a TTY, so lsd must use --color=always --icon=always
  (auto would strip colors and Nerd Font icons). bat uses --color=always;
  less -RFX keeps ANSI via -R.
  LESSUTFCHARDEF marks Nerd Font PUA as printable so less does not show <U+F115>.
  On Debian/Ubuntu, bat may be batcat (alias bat=batcat is set when needed).
  Related eza helpers: e, ea, et, el/ezal (paged -l), ezaa (paged -la)
  Related: rgb (rg --color always | bat)

Examples:
  lsda
  lsda ~/src
  lsdl
  lsdl --tree --depth 2
EOF
}

lsda() {
  case "${1:-}" in
    -h | --help | -help | -\?)
      _env_setup_lsd_help
      return 0
      ;;
  esac
  if ! command -v lsd >/dev/null 2>&1; then
    printf '%s\n' 'lsd not found on PATH (sudo apt install lsd, or brew/cargo install lsd)' >&2
    return 127
  fi
  if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
    printf '%s\n' 'bat not found on PATH (sudo apt install bat, or brew install bat)' >&2
    return 127
  fi
  # Pipe is not a TTY: force color + icons (match eza --icons=always).
  command lsd -l -a --group-directories-first --color=always --icon=always "$@" \
    | _env_setup_bat --style="$(_env_setup_bat_pipe_style)" --color=always --paging=auto --pager "less -RFX"
}

lsdl() {
  case "${1:-}" in
    -h | --help | -help | -\?)
      _env_setup_lsd_help
      return 0
      ;;
  esac
  if ! command -v lsd >/dev/null 2>&1; then
    printf '%s\n' 'lsd not found on PATH (sudo apt install lsd, or brew/cargo install lsd)' >&2
    return 127
  fi
  if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
    printf '%s\n' 'bat not found on PATH (sudo apt install bat, or brew install bat)' >&2
    return 127
  fi
  command lsd -l --group-directories-first --color=always --icon=always "$@" \
    | _env_setup_bat --style="$(_env_setup_bat_pipe_style)" --color=always --paging=auto --pager "less -RFX"
}

# ripgrep with color, paged through bat (parity with Windows rgb)
rgb() {
  if ! command -v rg >/dev/null 2>&1; then
    printf '%s\n' 'rg (ripgrep) not found on PATH' >&2
    return 127
  fi
  if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
    printf '%s\n' 'bat not found on PATH (sudo apt install bat, or brew install bat)' >&2
    return 127
  fi
  command rg --color always "$@" | _env_setup_bat --style="$(_env_setup_bat_pipe_style)" --color always --paging=auto --pager "less -RFX"
}
