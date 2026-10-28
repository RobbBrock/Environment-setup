# WSL overlay — installed only when setup detects WSL
if [ -d /mnt/c/Users/robb_/AppData/Roaming/warp/Warp/data/workflows ]; then
  export WARP_WORKFLOWS="/mnt/c/Users/robb_/AppData/Roaming/warp/Warp/data/workflows"
  alias warp-workflows='cd "$WARP_WORKFLOWS"'
fi
