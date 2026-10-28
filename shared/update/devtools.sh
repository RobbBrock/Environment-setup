# cargo / gem / mise when present
need() { command -v "$1" >/dev/null 2>&1; }
record() { RESULTS+=("$1|$2"); }
echo_section() { echo ""; echo "=========================================="; echo " $1"; echo "=========================================="; }

if need cargo; then
  echo_section "cargo"
  if need cargo-install-update; then
    cargo install-update --all && record cargo OK || record cargo FAILED
  else
    echo 'Tip: cargo install cargo-update'
    record cargo SKIPPED_NO_CARGO_UPDATE
  fi
fi
if need gem; then
  echo_section "gem"
  gem update --system && gem update && gem cleanup && record gem OK || record gem FAILED
fi
if need mise; then
  echo_section "mise"
  mise self-update --yes && mise upgrade && record mise OK || record mise FAILED
fi
