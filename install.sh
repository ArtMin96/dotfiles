#!/usr/bin/env bash
# Bootstrap an Ubuntu machine by running module installers under modules/.
#
#   ./install.sh            # run every module
#   ./install.sh zsh        # run only the named module(s)
#   ./install.sh --list     # list available modules
#
# Each module is self-contained (installs its own dependencies) and idempotent,
# so this is safe to re-run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULES_DIR="$ROOT/modules"

list_modules() {
  local d
  for d in "$MODULES_DIR"/*/; do [ -d "$d" ] && basename "$d"; done
}

run_module() {
  local m="$1" script="$MODULES_DIR/$1/install.sh"
  if [ ! -f "$script" ]; then
    printf 'No such module: %s (try ./install.sh --list)\n' "$m" >&2
    return 1
  fi
  printf '\n\033[1;32m### module: %s ###\033[0m\n' "$m"
  bash "$script"
}

main() {
  if [ "${1:-}" = "--list" ]; then list_modules; return 0; fi

  local mods
  if [ "$#" -gt 0 ]; then mods=("$@"); else mapfile -t mods < <(list_modules); fi

  if [ "${#mods[@]}" -eq 0 ]; then
    echo "No modules found under $MODULES_DIR" >&2; return 1
  fi

  local m
  for m in "${mods[@]}"; do run_module "$m"; done
  printf '\n\033[1;34m==>\033[0m All done. Open a new terminal, or run: exec zsh\n'
}

main "$@"
