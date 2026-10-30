# Source optional shared modules. Expects ENV_SETUP_ROOT or auto-detect from this file.
_mod_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck disable=SC1091
. "$_mod_dir/lib.sh"
for m in uv python devtools dotnet; do
  if [ -f "$_mod_dir/$m.sh" ]; then
    # shellcheck disable=SC1090
    . "$_mod_dir/$m.sh"
  fi
done
