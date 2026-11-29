# shellcheck shell=bash
# Shared list helpers for bash/zsh — parity with Windows PowerShell profile:
#   e / ea / et / el/ezal / ezaa, lsda / lsdl, rgb
# Installed to ~/.config/environment-setup/shell/ by os/*/setup.sh and sourced from profiles.
#
# Paging:
#   Warp (incl. `wsl` / `ssh` subshells under Windows Warp): block pager — never fullscreen
#   less (fullscreen less paints under Warp's sticky parent prompt and clips headers).
#   Other terminals: less -RFX on a temp file (q always returns; short prompt).

# less >= 633 treats Unicode Private Use Area as binary and prints <U+F115>
# instead of Nerd Font glyphs. LESSUTFCHARDEF marks PUA ranges as printable (:p).
# See nerd-fonts wiki / less issue #275.
if [ -z "${LESSUTFCHARDEF:-}" ]; then
  export LESSUTFCHARDEF='e000-f8ff:p,f0000-ffffd:p,100000-10fffd:p'
fi
if [ -z "${LESSCHARSET:-}" ]; then
  export LESSCHARSET=utf-8
fi

# Dark-terminal list colors.
# - stock di=01;34 (navy) is weak on Warp dark themes
# - stock ow/tw often use green/yellow BACKGROUNDS (30;42) — unreadable on /mnt/c and
#   other world-writable dirs (WSL Windows mounts are typically "other-writable")
# Call before eza/lsd. Append keys last so they override dircolors defaults.
_env_setup_ensure_list_colors() {
  if [ -z "${COLORTERM:-}" ]; then
    export COLORTERM=truecolor
  fi
  # No background codes: bold cyan names for dirs (including ow/tw/st).
  export LS_COLORS="${LS_COLORS:+$LS_COLORS:}di=1;36:ln=1;35:so=1;32:pi=33:ex=1;32:bd=1;33:cd=1;33:ow=1;36:tw=1;36:st=1;36"
  # eza prefers EZA_COLORS (EXA_COLORS legacy). Reset sticky/other-writable styles too.
  export EZA_COLORS="${EZA_COLORS:-${EXA_COLORS:-}}:di=1;36:ln=1;35:ex=1;32:ow=1;36:tw=1;36:st=1;36:sc=0:tm=0:ar=0"
}

# Debian/Ubuntu ship bat as batcat (optional; not required for list helpers).
if ! command -v bat >/dev/null 2>&1 && command -v batcat >/dev/null 2>&1; then
  alias bat='batcat'
fi

_env_setup_is_warp() {
  [ "${TERM_PROGRAM:-}" = "WarpTerminal" ] &&
    return 0
  [ -n "${WARP_SESSION_ID:-}" ] && return 0
  [ -n "${WARP_HCS_SESSION_ID:-}" ] && return 0
  [ -n "${WARP_IS_LOCAL_SHELL_SESSION:-}" ] && return 0
  [ -n "${WARP_TERMINAL_SESSION_UUID:-}" ] && return 0
  return 1
}

_env_setup_term_lines() {
  local h
  h=${LINES:-}
  if [ -z "$h" ] && command -v tput >/dev/null 2>&1; then
    h=$(tput lines 2>/dev/null || true)
  fi
  if [ -z "$h" ] || [ "$h" -lt 3 ] 2>/dev/null; then
    h=24
  fi
  printf '%s' "$h"
}

_env_setup_term_cols() {
  local w
  w=${COLUMNS:-}
  if [ -z "$w" ] && command -v tput >/dev/null 2>&1; then
    w=$(tput cols 2>/dev/null || true)
  fi
  if [ -z "$w" ] || [ "$w" -lt 20 ] 2>/dev/null; then
    w=80
  fi
  printf '%s' "$w"
}

# Content rows per page (footer/More is extra). Warp: sticky parent OMP (~2) + More (1).
_env_setup_page_height() {
  local h reserved
  h=$(_env_setup_term_lines)
  if [ -n "${ENV_SETUP_PAGE_RESERVED:-}" ]; then
    reserved=$ENV_SETUP_PAGE_RESERVED
  elif _env_setup_prefer_block_pager; then
    # Sticky prompt is typically 2 lines (warpified double chip) + More footer (1).
    # reserved=5 left ~2 empty rows on WSL; reserved=3 matches the double prompt.
    # Override: ENV_SETUP_PAGE_RESERVED=4 if headers clip again.
    reserved=3
  else
    reserved=1
  fi
  if [ "$h" -le $((reserved + 3)) ] 2>/dev/null; then
    printf '%s' 3
  else
    printf '%s' $((h - reserved))
  fi
}

_env_setup_read_key() {
  # Read one key from the real terminal (stdin may be the listing pipe).
  local key
  if [ -n "${ZSH_VERSION:-}" ]; then
    # zsh
    # shellcheck disable=SC2162
    read -k 1 -s key </dev/tty || key='q'
  else
    # bash
    # shellcheck disable=SC2162
    IFS= read -r -n 1 -s key </dev/tty || key='q'
  fi
  printf '%s' "$key"
}

# True when fullscreen less is unsafe (Warp UI, or SSH under a Warp/parent sticky prompt).
_env_setup_prefer_block_pager() {
  if _env_setup_is_warp; then
    return 0
  fi
  # ssh from Windows Warp keeps the *local* sticky prompt; remote less still clips.
  if [ -n "${SSH_CONNECTION:-}" ] || [ -n "${SSH_TTY:-}" ]; then
    return 0
  fi
  # `wsl` from Windows Warp is a subshell with the parent sticky prompt; prefer block pager.
  if [ -n "${WSL_DISTRO_NAME:-}" ] || [ -n "${WSL_INTEROP:-}" ]; then
    return 0
  fi
  return 1
}

# Page a file of ANSI lines. Warp/SSH: block pager. Else: less -RFX.
_env_setup_page_file() {
  local file=$1
  local page total offset end key

  if [ ! -t 1 ]; then
    cat "$file"
    return 0
  fi

  if ! _env_setup_prefer_block_pager && command -v less >/dev/null 2>&1; then
    # File-backed less: -F quit-if-one-screen; short -P avoids dumping paths.
    LESSCHARSET=utf-8 less -RFX -P'?e(END):%lt/%L' -- "$file"
    return $?
  fi

  # Block pager into the command output (no fullscreen / no alt-screen).
  page=$(_env_setup_page_height)
  total=$(wc -l <"$file" | tr -d ' [:space:]')
  if [ -z "$total" ]; then
    total=0
  fi
  if [ "$total" -le "$page" ]; then
    cat "$file"
    return 0
  fi

  offset=0
  while true; do
    end=$((offset + page))
    if [ "$end" -gt "$total" ]; then
      end=$total
    fi
    sed -n "$((offset + 1)),${end}p" "$file"
    if [ "$end" -ge "$total" ]; then
      printf '%s\n' '(END)'
      return 0
    fi
    printf '%s' "-- More -- ${end}/${total}  Space=next  b=back  q=quit -- "
    key=$(_env_setup_read_key)
    printf '\n'
    case "$key" in
      q | Q | $'\033') return 0 ;;
      b | B)
        offset=$((offset - page))
        if [ "$offset" -lt 0 ]; then
          offset=0
        fi
        ;;
      *)
        offset=$end
        ;;
    esac
  done
}

# Capture command stdout to temp file and page it.
_env_setup_run_paged() {
  local tmp ec=0
  tmp=$(mktemp) || return 1
  # Discard stderr noise; keep stdout for paging even if the tool exits non-zero.
  if ! "$@" >"$tmp" 2>/dev/null; then
    ec=$?
  fi
  _env_setup_page_file "$tmp"
  rm -f -- "$tmp"
  return "$ec"
}

_env_setup_eza_help() {
  cat <<'EOF'
eza helpers (bash/zsh — Environment-setup)

  e        eza default (paged)
  ea       eza -l -h -a --git --icons (paged)
  et       eza -l -h -T --git --icons tree (paged)
  el/ezal  eza -l ... (like lsdl)
  ezaa     eza -la ... (like lsda)

Paging:
  Warp (and Warp-wrapped wsl/ssh): block pager (Space/b/q) — no fullscreen less.
  Other terminals: less -RFX (quit if one screen).
  Override rows reserved above content: ENV_SETUP_PAGE_RESERVED=4
EOF
}

_env_setup_eza_paged() {
  if ! command -v eza >/dev/null 2>&1; then
    printf '%s\n' 'eza not found on PATH' >&2
    return 127
  fi
  _env_setup_ensure_list_colors
  local w
  w=$(_env_setup_term_cols)
  # Pipe is not a TTY: force color/icons; --width keeps multi-column layout.
  _env_setup_run_paged command eza --width "$w" "$@"
}

e() {
  case "${1:-}" in -h | --help | -help | -\?) _env_setup_eza_help; return 0 ;; esac
  _env_setup_eza_paged --color=always --icons=always "$@"
}

ea() {
  case "${1:-}" in -h | --help | -help | -\?) _env_setup_eza_help; return 0 ;; esac
  _env_setup_eza_paged -l -h -a --git --group-directories-first --color=always --icons=always "$@"
}

et() {
  case "${1:-}" in -h | --help | -help | -\?) _env_setup_eza_help; return 0 ;; esac
  _env_setup_eza_paged -l -h -T --git --group-directories-first --color=always --icons=always "$@"
}

ezal() {
  case "${1:-}" in -h | --help | -help | -\?) _env_setup_eza_help; return 0 ;; esac
  _env_setup_eza_paged -l -h --git --group-directories-first --color=always --icons=always "$@"
}
alias el='ezal'

ezaa() {
  case "${1:-}" in -h | --help | -help | -\?) _env_setup_eza_help; return 0 ;; esac
  _env_setup_eza_paged -l -h -a --git --group-directories-first --color=always --icons=always "$@"
}

_env_setup_lsd_help() {
  cat <<'EOF'
lsd aliases (bash/zsh — Environment-setup)

Usage:
  lsda [FILE]... [lsd options]
  lsdl [FILE]... [lsd options]
  lsda --help

Aliases:
  lsda    lsd -la --group-directories-first --color=always --icon=always (paged)
  lsdl    lsd -l  --group-directories-first --color=always --icon=always (paged)

Paging:
  Warp (and Warp-wrapped wsl/ssh): block pager (Space/b/q).
  Other terminals: less -RFX.
  Related eza helpers: e, ea, et, el/ezal, ezaa — rgb (rg --color always, paged)
EOF
}

_env_setup_lsd_paged() {
  if ! command -v lsd >/dev/null 2>&1; then
    printf '%s\n' 'lsd not found on PATH (sudo apt install lsd, or brew/cargo install lsd)' >&2
    return 127
  fi
  _env_setup_ensure_list_colors
  # Do not pass --width: some lsd builds reject it (Windows scoop build did).
  _env_setup_run_paged command lsd "$@"
}

lsda() {
  case "${1:-}" in
    -h | --help | -help | -\?)
      _env_setup_lsd_help
      return 0
      ;;
  esac
  _env_setup_lsd_paged -l -a --group-directories-first --color=always --icon=always "$@"
}

lsdl() {
  case "${1:-}" in
    -h | --help | -help | -\?)
      _env_setup_lsd_help
      return 0
      ;;
  esac
  _env_setup_lsd_paged -l --group-directories-first --color=always --icon=always "$@"
}

# ripgrep with color, paged (parity with Windows rgb)
rgb() {
  if ! command -v rg >/dev/null 2>&1; then
    printf '%s\n' 'rg (ripgrep) not found on PATH' >&2
    return 127
  fi
  _env_setup_run_paged command rg --color always "$@"
}
