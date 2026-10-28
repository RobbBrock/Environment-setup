# Source optional secrets (if present). Safe no-op when missing.
# shellcheck disable=SC1090
if [ -f "$HOME/.config/environment-setup/secrets.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$HOME/.config/environment-setup/secrets.env"
  set +a
fi
