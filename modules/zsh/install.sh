#!/usr/bin/env bash
# zsh module: oh-my-zsh + zoxide/eza/bat/fd/ripgrep/fnm, then link this module's configs.
# Idempotent and runnable on its own: bash modules/zsh/install.sh
set -euo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
. "$MODULE_DIR/../../lib/common.sh"

require_apt

log "[zsh] base packages"
apt_install zsh git curl ca-certificates

if [ -d "$HOME/.oh-my-zsh" ]; then
  log "[zsh] oh-my-zsh already present"
else
  log "[zsh] installing oh-my-zsh (unattended; no shell change, no .zshrc overwrite)"
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi

log "[zsh] CLI tools"
apt_install zoxide eza bat fd-find ripgrep

if have fnm || [ -x "$HOME/.local/share/fnm/fnm" ]; then
  log "[zsh] fnm already present"
else
  log "[zsh] installing fnm (official script, --skip-shell; hook lives in src/exports)"
  curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
fi

# On Debian/Ubuntu bat installs as 'batcat' and fd as 'fdfind' (naming conflicts).
mkdir -p "$HOME/.local/bin"
if have batcat && [ ! -e "$HOME/.local/bin/bat" ]; then
  ln -s "$(command -v batcat)" "$HOME/.local/bin/bat"; log "linked bat -> batcat"
fi
if have fdfind && [ ! -e "$HOME/.local/bin/fd" ]; then
  ln -s "$(command -v fdfind)" "$HOME/.local/bin/fd"; log "linked fd -> fdfind"
fi

link_home_tree "$MODULE_DIR"

zsh_path="$(command -v zsh)"
if [ "${SHELL:-}" != "$zsh_path" ]; then
  log "[zsh] setting zsh as default login shell (may prompt for password)"
  grep -qx "$zsh_path" /etc/shells || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
  chsh -s "$zsh_path" || warn "chsh failed; run it yourself: chsh -s $zsh_path"
else
  log "[zsh] zsh already the default shell"
fi

log "[zsh] done"
