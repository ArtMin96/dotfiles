# lib/common.sh — shared helpers for module installers. Source this, don't run it.
# shellcheck shell=bash

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

require_apt() {
  have apt-get || { echo "This installer targets Debian/Ubuntu (needs apt-get)." >&2; exit 1; }
}

# apt_install <pkg>... — install each package; warn (don't abort) if one is unavailable,
# so a single missing package on an unusual release doesn't kill the whole run.
apt_install() {
  sudo apt-get update -y
  local p
  for p in "$@"; do
    if sudo apt-get install -y "$p"; then log "installed $p"; else warn "apt could not install '$p'"; fi
  done
}

# backup_then_link <source> <dest> — symlink dest -> source. If dest already exists as a
# real file (or a different symlink), move it to dest.bak-<timestamp> first. Idempotent:
# a correct existing link is left untouched.
backup_then_link() {
  local src="$1" dest="$2"
  if [ -L "$dest" ] && [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ]; then
    return
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    local bak; bak="$dest.bak-$(date +%Y%m%d-%H%M%S)"
    mv "$dest" "$bak"; warn "backed up $dest -> $bak"
  fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  log "linked $dest -> $src"
}

# link_home_tree <module-dir> — symlink every file under <module-dir>/home into $HOME,
# preserving the relative path (so home/.config/x/y -> $HOME/.config/x/y). No-op when the
# module has no home/ folder (install-only modules).
link_home_tree() {
  local home_dir="$1/home"
  [ -d "$home_dir" ] || return 0
  local f rel
  while IFS= read -r -d '' f; do
    rel="${f#"$home_dir"/}"
    backup_then_link "$f" "$HOME/$rel"
  done < <(find "$home_dir" -type f -print0)
}
