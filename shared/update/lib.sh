# shared/update/lib.sh — helpers for Unix update-packages
# Requires bash. Caller should set RESULTS array and define record/echo_section or use these.

if [ -z "${_ENV_SETUP_UPDATE_LIB:-}" ]; then
  _ENV_SETUP_UPDATE_LIB=1
  RESULTS=("${RESULTS[@]:-}")
  record() { RESULTS+=("$1|$2"); }
  echo_section() {
    echo ""
    echo "=========================================="
    echo " $1"
    echo "=========================================="
  }
  need() { command -v "$1" >/dev/null 2>&1; }
  print_summary() {
    local fail=0 row k v
    echo ""
    echo "=========================================="
    echo " Summary"
    echo "=========================================="
    if [ "${#RESULTS[@]}" -eq 0 ]; then
      echo "  (no managers ran)"
      return 0
    fi
    for row in "${RESULTS[@]}"; do
      k="${row%%|*}"
      v="${row#*|}"
      case "$v" in
        OK) echo "  OK   $k" ;;
        SKIP*|MISSING) echo "  .    $k ($v)" ;;
        *) echo "  FAIL $k"; fail=1 ;;
      esac
    done
    return "$fail"
  }
fi
