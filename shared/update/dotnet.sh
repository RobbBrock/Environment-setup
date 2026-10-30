# Update installed .NET SDK lines for this OS.
# Strategy (first match that can act wins):
#   1. Homebrew formulae/casks named like dotnet / dotnet@N / dotnet-sdk*
#   2. APT packages matching installed dotnet-sdk-*
#   3. Official dotnet-install.sh:
#        stable majors → --channel N.0
#        preview majors → --channel N.0 --quality preview
# Preview/RC installs are refreshed when present (not installed from scratch here).
: "${RESULTS:=()}"
need() { command -v "$1" >/dev/null 2>&1; }
record() { RESULTS+=("$1|$2"); }
echo_section() { echo ""; echo "=========================================="; echo " $1"; echo "=========================================="; }

if ! need dotnet; then
  echo "dotnet not found; skipping .NET SDK updates"
  return 0 2>/dev/null || true
fi

echo_section ".NET SDKs"

_sdk_list="$(dotnet --list-sdks 2>/dev/null || true)"
if [ -z "$_sdk_list" ]; then
  echo "  No SDKs reported by dotnet --list-sdks."
  record ".NET SDKs" SKIPPED_NONE
  unset _sdk_list
  return 0 2>/dev/null || true
fi

echo "  Installed SDKs:"
echo "$_sdk_list" | while IFS= read -r _line || [ -n "$_line" ]; do
  [ -z "$_line" ] && continue
  echo "    • $_line"
done

# Stable: "9.0.320 [path]"  |  Preview: "11.0.100-rc.3.26522.148 [path]"
_stable_majors=""
_preview_majors=""
while IFS= read -r _line || [ -n "$_line" ]; do
  [ -z "$_line" ] && continue
  if echo "$_line" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+[[:space:]]'; then
    _maj="$(echo "$_line" | sed -E 's/^([0-9]+)\..*/\1/')"
    case " $_stable_majors " in
      *" $_maj "*) ;;
      *) _stable_majors="${_stable_majors:+$_stable_majors }$_maj" ;;
    esac
  elif echo "$_line" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+-'; then
    _maj="$(echo "$_line" | sed -E 's/^([0-9]+)\..*/\1/')"
    case " $_preview_majors " in
      *" $_maj "*) ;;
      *) _preview_majors="${_preview_majors:+$_preview_majors }$_maj" ;;
    esac
  fi
done <<EOF
$_sdk_list
EOF

if [ -n "$_stable_majors" ]; then
  echo "  Stable majors to refresh: $_stable_majors"
fi
if [ -n "$_preview_majors" ]; then
  echo "  Preview/RC majors to refresh: $_preview_majors"
fi

if [ -z "$_stable_majors" ] && [ -z "$_preview_majors" ]; then
  echo "  No recognizable SDK majors; nothing to upgrade."
  record ".NET SDKs" SKIPPED_NONE
  unset _sdk_list _stable_majors _preview_majors _line _maj
  return 0 2>/dev/null || true
fi

_dotnet_fail=0
_dotnet_did=0

# ── Homebrew ──────────────────────────────────────────────────────────────────
if need brew; then
  _brew_pkgs=""
  while IFS= read -r _f || [ -n "$_f" ]; do
    [ -z "$_f" ] && continue
    case "$_f" in
      dotnet|dotnet@*|dotnet-sdk|dotnet-sdk@*|dotnet-sdk-preview|dotnet-preview)
        _brew_pkgs="${_brew_pkgs:+$_brew_pkgs }$_f"
        ;;
    esac
  done <<EOF
$(brew list --formula 2>/dev/null || true)
$(brew list --cask 2>/dev/null || true)
EOF
  if [ -n "$_brew_pkgs" ]; then
    echo "  Homebrew packages: $_brew_pkgs"
    # shellcheck disable=SC2086
    if brew upgrade $_brew_pkgs; then
      _dotnet_did=1
    else
      echo "  brew upgrade reported a non-zero status; checking whether packages remain installed."
      _ok=1
      for _p in $_brew_pkgs; do
        if ! brew list --formula "$_p" >/dev/null 2>&1 && ! brew list --cask "$_p" >/dev/null 2>&1; then
          _ok=0
        fi
      done
      if [ "$_ok" -eq 1 ]; then
        _dotnet_did=1
      else
        _dotnet_fail=1
      fi
      unset _ok _p
    fi
  fi
  unset _brew_pkgs _f
fi

# ── APT (dotnet-sdk-* packages already installed) ─────────────────────────────
if [ "$_dotnet_did" -eq 0 ] && need dpkg-query && need apt-get; then
  _apt_pkgs=""
  while IFS= read -r _pkg || [ -n "$_pkg" ]; do
    [ -z "$_pkg" ] && continue
    case "$_pkg" in
      dotnet-sdk-*)
        _apt_pkgs="${_apt_pkgs:+$_apt_pkgs }$_pkg"
        ;;
    esac
  done <<EOF
$(dpkg-query -W -f='${Package}\n' 'dotnet-sdk-*' 2>/dev/null || true)
EOF
  for _maj in $_stable_majors $_preview_majors; do
    [ -z "$_maj" ] && continue
    _cand="dotnet-sdk-${_maj}.0"
    case " $_apt_pkgs " in
      *" $_cand "*) ;;
      *)
        if dpkg-query -W "$_cand" >/dev/null 2>&1; then
          _apt_pkgs="${_apt_pkgs:+$_apt_pkgs }$_cand"
        fi
        ;;
    esac
  done
  if [ -n "$_apt_pkgs" ]; then
    echo "  APT packages: $_apt_pkgs"
    # shellcheck disable=SC2086
    if sudo DEBIAN_FRONTEND=noninteractive apt-get install --only-upgrade -y $_apt_pkgs; then
      _dotnet_did=1
    else
      _dotnet_fail=1
    fi
  fi
  unset _apt_pkgs _pkg _maj _cand
fi

# ── Official install script (stable + preview channels) ───────────────────────
if [ "$_dotnet_did" -eq 0 ]; then
  _install_dir=""
  _first_path="$(echo "$_sdk_list" | head -1 | sed -E 's/.*\[(.*)\]/\1/' | sed 's/[[:space:]]*$//')"
  if [ -n "$_first_path" ]; then
    # list-sdks path is typically <DOTNET_ROOT>/sdk (sometimes .../sdk/<ver>).
    case "$_first_path" in
      */sdk) _install_dir="$(cd "$_first_path/.." 2>/dev/null && pwd || true)" ;;
      */sdk/*) _install_dir="$(cd "$_first_path/../.." 2>/dev/null && pwd || true)" ;;
      *) _install_dir="$(cd "$_first_path/.." 2>/dev/null && pwd || true)" ;;
    esac
  fi
  if [ -z "$_install_dir" ]; then
    _install_dir="${DOTNET_ROOT:-$HOME/.dotnet}"
  fi

  _run_install() {
    # $1=channel  $2=extra args (may be empty)  — uses $_script and $_install_dir
    _ch="$1"
    shift
    echo "  dotnet-install.sh --channel $_ch $* --install-dir $_install_dir"
    if bash "$_script" --channel "$_ch" "$@" --install-dir "$_install_dir"; then
      _dotnet_did=1
      return 0
    fi
    if [ ! -w "$_install_dir" ] 2>/dev/null; then
      echo "  install dir not writable; retrying default user location"
      if bash "$_script" --channel "$_ch" "$@"; then
        _dotnet_did=1
        return 0
      fi
    fi
    return 1
  }

  _script="$(mktemp 2>/dev/null || echo /tmp/dotnet-install.$$)"
  if curl -fsSL "https://dot.net/v1/dotnet-install.sh" -o "$_script"; then
    chmod +x "$_script" 2>/dev/null || true
    for _maj in $_stable_majors; do
      if ! _run_install "${_maj}.0"; then
        _dotnet_fail=1
      fi
    done
    for _maj in $_preview_majors; do
      # Keep preview majors on the preview quality band for that feature band.
      if ! _run_install "${_maj}.0" --quality preview; then
        _dotnet_fail=1
      fi
    done
  else
    echo "  Failed to download dotnet-install.sh"
    _dotnet_fail=1
  fi
  rm -f "$_script" 2>/dev/null || true
  unset _install_dir _first_path _script _maj _ch
  unset -f _run_install 2>/dev/null || true
fi

if [ "$_dotnet_fail" -ne 0 ]; then
  record ".NET SDKs" FAILED
elif [ "$_dotnet_did" -eq 1 ]; then
  echo "  SDKs after update:"
  dotnet --list-sdks 2>/dev/null | while IFS= read -r _line || [ -n "$_line" ]; do
    [ -z "$_line" ] && continue
    echo "    • $_line"
  done
  record ".NET SDKs" OK
else
  echo "  No package manager path applied updates (brew/apt/install script)."
  record ".NET SDKs" SKIPPED_NO_METHOD
fi

unset _sdk_list _stable_majors _preview_majors _line _maj _dotnet_fail _dotnet_did
