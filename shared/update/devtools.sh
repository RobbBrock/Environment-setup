# cargo / gem / mise when present
need() { command -v "$1" >/dev/null 2>&1; }
record() { RESULTS+=("$1|$2"); }
echo_section() { echo ""; echo "=========================================="; echo " $1"; echo "=========================================="; }

# cargo install puts binaries in ~/.cargo/bin (not always on default PATH).
case ":${PATH}:" in
  *":${HOME}/.cargo/bin:"*) ;;
  *) export PATH="${HOME}/.cargo/bin:${PATH}" ;;
esac

# Prefer rustup when present; otherwise refresh Homebrew rust if installed on request.
if need rustup; then
  echo_section "Rust toolchain (rustup)"
  if rustup update; then
    record "Rust toolchain" OK
  else
    record "Rust toolchain" FAILED
  fi
elif need brew && brew list --formula rust >/dev/null 2>&1; then
  echo_section "Rust toolchain (Homebrew)"
  if brew upgrade rust; then
    record "Rust toolchain" OK
  else
    # brew upgrade exits non-zero when already current on some versions; treat as OK if rustc works.
    if need rustc; then
      echo "  rust already current or upgrade no-op: $(rustc --version 2>/dev/null || true)"
      record "Rust toolchain" OK
    else
      record "Rust toolchain" FAILED
    fi
  fi
fi

if need cargo; then
  echo_section "cargo"
  if ! need cargo-install-update; then
    echo "Installing cargo-update (enables cargo install-update)..."
    if cargo install cargo-update; then
      case ":${PATH}:" in
        *":${HOME}/.cargo/bin:"*) ;;
        *) export PATH="${HOME}/.cargo/bin:${PATH}" ;;
      esac
    else
      echo 'Tip: cargo install cargo-update'
      record cargo SKIPPED_NO_CARGO_UPDATE
    fi
  fi
  if need cargo-install-update; then
    cargo install-update --all && record cargo OK || record cargo FAILED
  elif need cargo; then
    # install attempt failed above
    :
  fi
fi
if need gem; then
  echo_section "gem"
  # Homebrew/system Ruby often owns nested gem paths (e.g. plugins/*); skip on permission errors.
  _gem_home="$(gem env home 2>/dev/null || true)"
  _gem_out="$(mktemp 2>/dev/null || echo /tmp/gem-update.$$)"
  if [ -z "$_gem_home" ] || [ ! -w "$_gem_home" ]; then
    echo "gem home not writable (${_gem_home:-unknown}); skip system gem update."
    record gem SKIPPED_NOT_WRITABLE
  elif ! gem update --system >"$_gem_out" 2>&1; then
    if grep -qiE 'FilePermissionError|don.t have write permissions|Permission denied' "$_gem_out"; then
      echo "gem update --system skipped (permission denied under $_gem_home)."
      tail -5 "$_gem_out" 2>/dev/null || true
      record gem SKIPPED_NOT_WRITABLE
    else
      cat "$_gem_out" 2>/dev/null || true
      record gem FAILED
    fi
  elif ! gem update >"$_gem_out" 2>&1; then
    if grep -qiE 'FilePermissionError|don.t have write permissions|Permission denied' "$_gem_out"; then
      echo "gem update skipped (permission denied under $_gem_home)."
      tail -5 "$_gem_out" 2>/dev/null || true
      record gem SKIPPED_NOT_WRITABLE
    else
      cat "$_gem_out" 2>/dev/null || true
      record gem FAILED
    fi
  else
    gem cleanup >"$_gem_out" 2>&1 || true
    record gem OK
  fi
  rm -f "$_gem_out" 2>/dev/null || true
  unset _gem_home _gem_out
fi
if need mise; then
  echo_section "mise"
  mise self-update --yes && mise upgrade && record mise OK || record mise FAILED
fi
