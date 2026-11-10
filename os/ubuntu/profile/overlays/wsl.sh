# WSL overlay — installed only when setup detects WSL
if [ -d /mnt/c/Users/robb_/AppData/Roaming/warp/Warp/data/workflows ]; then
  export WARP_WORKFLOWS="/mnt/c/Users/robb_/AppData/Roaming/warp/Warp/data/workflows"
  alias warp-workflows='cd "$WARP_WORKFLOWS"'
fi

# Windows often injects GH_TOKEN/GITHUB_TOKEN into WSL for a different account
# (e.g. Bulzi-Robb), which shadows ~/.config/gh and breaks private RobbBrock/*
# access. Prefer gh keyring credentials from ensure-gh-auth / gh auth login.
unset GH_TOKEN GITHUB_TOKEN
if command -v gh >/dev/null 2>&1; then
  _wsl_gh_tok="$(gh auth token -h github.com 2>/dev/null || true)"
  if [ -n "$_wsl_gh_tok" ]; then
    export GITHUB_TOKEN="$_wsl_gh_tok"
    export GH_TOKEN="$_wsl_gh_tok"
  fi
  unset _wsl_gh_tok
fi
