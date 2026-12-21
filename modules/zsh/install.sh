#!/usr/bin/env bash
# zsh module: zsh + oh-my-zsh and its community plugins, the CLI tools the config aliases,
# the config files, and zsh as the login shell.
# Idempotent and runnable on its own: bash modules/zsh/install.sh
set -euo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
. "$MODULE_DIR/../../lib/common.sh"

ZSH_DIR="$HOME/.oh-my-zsh"
ZSH_CUSTOM_DIR="$ZSH_DIR/custom"

step "Packages"
case "$DOTFILES_PLATFORM" in
  macos)
    # macOS ships zsh as /bin/zsh.
    pkg_install eza:eza bat:bat fd:fd rg:ripgrep zoxide:zoxide direnv:direnv
    ;;
  omarchy)
    # pkgfile feeds oh-my-zsh's command-not-found plugin on Arch.
    pkg_install zsh:zsh eza:eza bat:bat fd:fd rg:ripgrep zoxide:zoxide direnv:direnv pkgfile:pkgfile
    if compgen -G '/var/cache/pkgfile/*.files' >/dev/null; then
      skip "pkgfile database present"
    else
      run "pkgfile database" sudo pkgfile --update || warn "pkgfile --update failed; run it later for command-not-found hints"
    fi
    ;;
esac

step "Config files"
# Written before oh-my-zsh installs, so its installer keeps our ~/.zshrc instead of
# writing its template.
link_home_tree "$MODULE_DIR"

# ~/.zshenv, ~/.zprofile and ~/.zshrc stay real files that source the linked config from a
# managed block. Other installers append to these files, and their lines land outside the
# block instead of in this repo.
# source_line <file> prints the line that loads ~/.config/zsh/<file>; $HOME stays literal so
# the rc file expands it at shell start.
# shellcheck disable=SC2016  # $HOME is meant for the rc file, not for this script
source_line() { printf '[[ -f "$HOME/.config/zsh/%s" ]] && source "$HOME/.config/zsh/%s"' "$1" "$1"; }
write_block "$HOME/.zshenv" "$(source_line zshenv)"
write_block "$HOME/.zprofile" "$(source_line zprofile)"
# A hand-written ~/.zshrc would load oh-my-zsh a second time, so it is set aside once.
# Blocks other tools manage between "# >>> name >>>" and "# <<< name <<<" markers (such as a
# project's mise + direnv activation) are carried over below ours.
carried=""
if [ -f "$HOME/.zshrc" ] && [ ! -L "$HOME/.zshrc" ] && ! has_block "$HOME/.zshrc"; then
  carried="$(awk '/^# >>> .* >>>$/ { keep = 1 } keep { print } /^# <<< .* <<<$/ { keep = 0 }' "$HOME/.zshrc")"
  backup "$HOME/.zshrc"
fi
write_block "$HOME/.zshrc" "$(source_line zshrc)"
if [ -n "$carried" ]; then
  printf '\n%s\n' "$carried" >>"$HOME/.zshrc"
  ok "kept managed blocks from the old ~/.zshrc: $(printf '%s\n' "$carried" | sed -n 's/^# >>> \(.*\) >>>$/\1/p' | paste -sd, -)"
fi

step "oh-my-zsh"
if [ -f "$ZSH_DIR/oh-my-zsh.sh" ]; then
  skip "oh-my-zsh present"
else
  # Unattended: no shell change, no .zshrc rewrite; this module handles both.
  omz_installer="$(mktemp)"
  curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o "$omz_installer"
  run "oh-my-zsh installed" env RUNZSH=no CHSH=no KEEP_ZSHRC=yes ZSH="$ZSH_DIR" sh "$omz_installer" --unattended
  rm -f "$omz_installer"
fi

# Community plugins, cloned where oh-my-zsh looks for custom plugins.
install_plugin() {
  local name="$1" repo="$2" dest="$ZSH_CUSTOM_DIR/plugins/$1"
  if [ -d "$dest/.git" ] || [ -f "$dest/$name.plugin.zsh" ]; then
    skip "$name present"
  else
    run "$name" git clone --depth 1 "https://github.com/$repo.git" "$dest"
  fi
}
install_plugin zsh-autosuggestions zsh-users/zsh-autosuggestions
install_plugin zsh-syntax-highlighting zsh-users/zsh-syntax-highlighting

step "Login shell"
case "$DOTFILES_PLATFORM" in
  macos)
    zsh_path=/bin/zsh
    current_shell="$(dscl . -read "/Users/$USER" UserShell 2>/dev/null | awk '{print $2}')"
    ;;
  omarchy)
    # Not `command -v zsh`: it can return the /usr/sbin alias, which /etc/shells omits.
    zsh_path=/usr/bin/zsh
    current_shell="$(getent passwd "$USER" | cut -d: -f7)"
    ;;
esac
if [ "$current_shell" = "$zsh_path" ]; then
  skip "login shell is already $zsh_path"
else
  grep -qx "$zsh_path" /etc/shells || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
  if [ "$DOTFILES_PLATFORM" = omarchy ]; then
    # sudo is already authenticated by install.sh, so this does not ask again.
    chsh_cmd="sudo chsh -s $zsh_path $USER"
  else
    info "changing login shell to $zsh_path (asks for your password)"
    chsh_cmd="chsh -s $zsh_path"
  fi
  if $chsh_cmd; then ok "login shell set to $zsh_path"; else warn "changing the login shell failed; run: chsh -s $zsh_path"; fi
fi

step "Check"
# zsh exits 0 even when the config prints errors, so judge by output: a clean start prints
# nothing (oh-my-zsh writes some warnings to stdout).
zsh_errors="$(zsh -i -c exit 2>&1 </dev/null || true)"
if [ -z "$zsh_errors" ]; then
  ok "interactive zsh starts without errors"
else
  printf '%s\n' "$zsh_errors" >>"$DOTFILES_LOG"
  warn "interactive zsh printed output: $(printf '%s' "$zsh_errors" | head -n 1)"
fi
