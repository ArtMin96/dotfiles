#!/usr/bin/env bash
# Set up zsh + oh-my-zsh + modern CLI tools and link this repo's configs.
# Idempotent: every step skips work that is already done. Targets Debian/Ubuntu.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZSH_SRC="$REPO_DIR/zsh"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

require_apt() {
  have apt-get || { echo "This installer targets Debian/Ubuntu (needs apt-get)." >&2; exit 1; }
}

apt_base() {
  log "Installing base packages (zsh git curl ca-certificates)..."
  sudo apt-get update -y
  sudo apt-get install -y zsh git curl ca-certificates
}

install_omz() {
  if [ -d "$HOME/.oh-my-zsh" ]; then
    log "oh-my-zsh already present, skipping."
    return
  fi
  log "Installing oh-my-zsh (unattended; will not change shell, launch zsh, or touch .zshrc)..."
  # KEEP_ZSHRC=yes stops the installer from renaming/replacing .zshrc — this repo manages it.
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
}

install_tools_apt() {
  # zoxide/eza/bat/fd-find/ripgrep are all in Ubuntu 24.04+ repositories.
  # For older releases see README (eza -> gierens.de repo, zoxide -> upstream install script).
  log "Installing CLI tools via apt..."
  sudo apt-get update -y
  local p
  for p in zoxide eza bat fd-find ripgrep; do
    if sudo apt-get install -y "$p"; then
      log "installed $p"
    else
      warn "apt could not install '$p' — see README for an alternative source."
    fi
  done
}

install_fnm() {
  if have fnm || [ -x "$HOME/.local/share/fnm/fnm" ]; then
    log "fnm already present, skipping."
    return
  fi
  # --skip-shell: don't let the installer edit shell rc; the hook lives in zsh/src/exports.
  log "Installing fnm (official script)..."
  curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
}

setup_bin_symlinks() {
  mkdir -p "$HOME/.local/bin"
  # On Debian/Ubuntu bat installs as 'batcat' and fd as 'fdfind' (naming conflicts).
  if have batcat && [ ! -e "$HOME/.local/bin/bat" ]; then
    ln -s "$(command -v batcat)" "$HOME/.local/bin/bat"; log "linked bat -> batcat"
  fi
  if have fdfind && [ ! -e "$HOME/.local/bin/fd" ]; then
    ln -s "$(command -v fdfind)" "$HOME/.local/bin/fd"; log "linked fd -> fdfind"
  fi
}

# backup_then_link <repo-source> <home-destination>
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

link_configs() {
  log "Linking config files..."
  backup_then_link "$ZSH_SRC/.zshrc"        "$HOME/.zshrc"
  backup_then_link "$ZSH_SRC/.zshenv"       "$HOME/.zshenv"
  backup_then_link "$ZSH_SRC/src/aliases"   "$HOME/.config/zsh/src/aliases"
  backup_then_link "$ZSH_SRC/src/exports"   "$HOME/.config/zsh/src/exports"
  backup_then_link "$ZSH_SRC/src/functions" "$HOME/.config/zsh/src/functions"
}

set_default_shell() {
  local zsh_path; zsh_path="$(command -v zsh)"
  if [ "${SHELL:-}" = "$zsh_path" ]; then
    log "zsh is already the default shell."
    return
  fi
  log "Setting zsh as the default login shell (may prompt for your password)..."
  grep -qx "$zsh_path" /etc/shells || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
  chsh -s "$zsh_path" || warn "chsh failed; run it yourself: chsh -s $zsh_path"
}

main() {
  require_apt
  apt_base
  install_omz
  install_tools_apt
  install_fnm
  setup_bin_symlinks
  link_configs
  set_default_shell
  log "Done. Start a new terminal, or run: exec zsh"
}

# Run main only when executed directly, so the functions can be sourced in tests.
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  main "$@"
fi
