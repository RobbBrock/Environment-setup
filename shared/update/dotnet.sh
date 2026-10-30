# Update installed .NET SDK major lines to the latest stable release for this OS.
# Strategy (first match that can act wins per major):
#   1. Homebrew formulae/casks named like dotnet / dotnet@N / dotnet-sdk
#   2. APT packages dotnet-sdk-N.0 (Microsoft or distro feed)
#   3. Official dotnet-install.sh for each stable major.0 channel (user install dir)
# Preview/RC-only installs are listed but not upgraded (stable-only policy).
: "${RESULTS:=()}"
need() { command -v "$1" >/dev/null 2>&1; }
record() { RESULTS+=("$1|$2"); }
echo_section() { echo ""; echo "=========================================="; echo " $1"; echo "=========================================="; }

if ! need dotnet; then
  echo "dotnet not found; skipping .NET SDK updates"
  return 0 2>/dev/null || true
fi

echo_section ".NET SDKs (stable)"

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

# Stable versions: major.minor.patch with no prerelease suffix before the path.
# Example stable:  "9.0.320 [path]"
# Example preview: "11.0.100-rc.3.26522.148 [path]"
_stable_majors=""
_preview_only=""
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
    case " $_stable_majors " in
      *" $_maj "*) ;;
      *)
        case " $_preview_only " in
          *" $_maj "*) ;;
          *) _preview_only="${_preview_only:+$_preview_only }$_maj" ;;
        esac
        ;;
    esac
  fi
done <<EOF
$_sdk_list
EOF

if [ -n "$_preview_only" ]; then
  echo "  Preview/RC-only majors (not auto-upgraded): $_preview_only"
fi

if [ -z "$_stable_majors" ]; then
  echo "  No stable SDK majors installed; nothing to upgrade."
  record ".NET SDKs" SKIPPED_NO_STABLE
  unset _sdk_list _stable_majors _preview_only _line _maj
  return 0 2>/dev/null || true
fi

echo "  Stable majors to refresh: $_stable_majors"

_dotnet_fail=0
_dotnet_did=0

# ── Homebrew ──────────────────────────────────────────────────────────────────
if need brew; then
  _brew_pkgs=""
  while IFS= read -r _f || [ -n "$_f" ]; do
    [ -z "$_f" ] && continue
    case "$_f" in
      dotnet|dotnet@*|dotnet-sdk|dotnet-sdk@*)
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
      # brew upgrade exits non-zero when already up to date for some versions; treat
      # "already installed" style outcomes as OK if brew still succeeds listing.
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

# ── APT (dotnet-sdk-N.0 packages) ─────────────────────────────────────────────
if [ "$_dotnet_did" -eq 0 ] && need dpkg-query && need apt-get; then
  _apt_pkgs=""
  while IFS= read -r _pkg || [ -n "$_pkg" ]; do
    [ -z "$_pkg" ] && continue
    case "$_pkg" in
      dotnet-sdk-*.*)
        _apt_pkgs="${_apt_pkgs:+$_apt_pkgs }$_pkg"
        ;;
    esac
  done <<EOF
$(dpkg-query -W -f='${Package}\n' 'dotnet-sdk-*' 2>/dev/null || true)
EOF
  # Also map stable majors → conventional package names if not already installed under another name
  for _maj in $_stable_majors; do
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

# ── Official install script (per stable major.0 channel) ───────────────────────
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

  _script="$(mktemp 2>/dev/null || echo /tmp/dotnet-install.$$)"
  if curl -fsSL "https://dot.net/v1/dotnet-install.sh" -o "$_script"; then
    chmod +x "$_script" 2>/dev/null || true
    for _maj in $_stable_majors; do
      _channel="${_maj}.0"
      echo "  dotnet-install.sh --channel $_channel --install-dir $_install_dir"
      if ! bash "$_script" --channel "$_channel" --install-dir "$_install_dir"; then
        # Retry without custom dir if not writable
        if [ ! -w "$_install_dir" ] 2>/dev/null; then
          echo "  install dir not writable; retrying default user location"
          if ! bash "$_script" --channel "$_channel"; then
            _dotnet_fail=1
          else
            _dotnet_did=1
          fi
        else
          _dotnet_fail=1
        fi
      else
        _dotnet_did=1
      fi
    done
  else
    echo "  Failed to download dotnet-install.sh"
    _dotnet_fail=1
  fi
  rm -f "$_script" 2>/dev/null || true
  unset _install_dir _first_path _script _maj _channel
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

unset _sdk_list _stable_majors _preview_only _line _maj _dotnet_fail _dotnet_did
