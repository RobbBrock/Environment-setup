# uv self-update + tool upgrades
: "${RESULTS:=()}"
need() { command -v "$1" >/dev/null 2>&1; }
record() { RESULTS+=("$1|$2"); }
echo_section() { echo ""; echo "=========================================="; echo " $1"; echo "=========================================="; }

if need uv; then
  echo_section "uv (self-update)"
  if uv self update; then record "uv self-update" OK; else record "uv self-update" FAILED; fi
  echo_section "uv (tools)"
  if uv tool upgrade --all; then record "uv tools" OK; else record "uv tools" FAILED; fi
else
  echo "uv not found; skipping"
fi
