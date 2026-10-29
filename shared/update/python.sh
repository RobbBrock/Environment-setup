# pip / pipx (respect PEP 668 — prefer pipx/uv; only upgrade user/pip when safe)
need() { command -v "$1" >/dev/null 2>&1; }
record() { RESULTS+=("$1|$2"); }
echo_section() { echo ""; echo "=========================================="; echo " $1"; echo "=========================================="; }

if need pipx; then
  echo_section "pipx"
  if pipx upgrade-all; then record pipx OK; else record pipx FAILED; fi
fi

# Avoid upgrading Debian system site-packages; only if VIRTUAL_ENV or pip supports user
if need python3; then
  if [ -n "${VIRTUAL_ENV:-}" ]; then
    echo_section "pip (venv)"
    if python3 -m pip install --upgrade pip \
      && outdated="$(python3 -m pip list --outdated --format=json 2>/dev/null || echo [])" \
      && [ "$outdated" != "[]" ]; then
      echo "$outdated" | python3 -c 'import sys,json; [print(p["name"]) for p in json.load(sys.stdin)]' \
        | while read -r pkg; do python3 -m pip install -U "$pkg" || true; done
      record pip OK
    else
      python3 -m pip install --upgrade pip && record pip OK || record pip FAILED
    fi
  else
    echo "system python3: skip global pip upgrades (PEP 668 externally-managed). Use uv/pipx/venv."
    record pip SKIPPED_SYSTEM
  fi
fi
