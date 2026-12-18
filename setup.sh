#!/usr/bin/env bash
# Bootstrap Environment-setup (Unix). On Windows use setup.ps1 instead.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS_ARG="${1:-auto}"
export FORCE="${FORCE:-0}"

detect_os() {
  case "$(uname -s)" in
    Darwin) echo macos ;;
    Linux)
      if [[ -f /etc/rpi-issue ]] || grep -qi 'raspberry' /etc/os-release 2>/dev/null; then
        echo raspberry-pi
      else
        echo ubuntu
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      echo windows
      ;;
    *)
      echo ubuntu
      ;;
  esac
}

TARGET="${OS_ARG}"
if [[ "${TARGET}" == "auto" ]]; then
  TARGET="$(detect_os)"
fi

echo "Environment-setup bootstrap -> ${TARGET}"

case "${TARGET}" in
  windows|Windows)
    if command -v pwsh >/dev/null 2>&1; then
      pwsh -NoProfile -File "${REPO_ROOT}/os/windows/setup.ps1"
    else
      echo "Run os/windows/setup.ps1 from PowerShell 7." >&2
      exit 1
    fi
    ;;
  macos|macOS|darwin)
    bash "${REPO_ROOT}/os/macos/setup.sh"
    ;;
  raspberry-pi|raspberry-pi-os|raspi|pi)
    bash "${REPO_ROOT}/os/raspberry-pi/setup.sh"
    ;;
  ubuntu|debian|wsl|linux|*)
    bash "${REPO_ROOT}/os/ubuntu/setup.sh"
    ;;
esac
