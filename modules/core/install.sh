#!/usr/bin/env bash
# core module: the package manager, base CLI tools and the Node.js runtime the other modules
# use. Idempotent and runnable on its own: bash modules/core/install.sh
set -euo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
. "$MODULE_DIR/../../lib/common.sh"

step "Package manager"
case "$DOTFILES_PLATFORM" in
  macos)
    if xcode-select -p >/dev/null 2>&1; then
      skip "Xcode Command Line Tools present"
    else
      xcode-select --install >/dev/null 2>&1 || true
      die "Xcode Command Line Tools are installing in a separate window; re-run when it finishes"
    fi
    if have brew; then
      skip "Homebrew present"
    else
      info "installing Homebrew (official script; asks for your password)"
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
      # Apple Silicon installs to /opt/homebrew, Intel to /usr/local.
      for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        [ -x "$brew_bin" ] && { eval "$("$brew_bin" shellenv)"; break; }
      done
      have brew || die "Homebrew installed but brew is not on PATH"
      ok "Homebrew installed"
    fi
    ;;
  omarchy)
    have pacman || die "pacman not found"
    skip "pacman present"
    ;;
esac

step "Base tools"
pkg_install git:git curl:curl jq:jq

step "Runtimes"
# mise manages Node here, as Omarchy does by default; Omarchy ships it as mise-bin.
pkg_install mise:mise
refresh_path
if have node; then
  skip "node $(node --version) present"
else
  run "node (LTS) via mise" mise use --global node@lts
  refresh_path
fi
# Omarchy's nodejs package comes without npm; the Claude module installs language servers with it.
[ "$DOTFILES_PLATFORM" = omarchy ] && pkg_install npm:npm
# The TypeScript LSP plugin runs its launcher with Node's built-in type stripping.
node_major="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
if [ "$node_major" -lt 22 ]; then
  warn "node $(node --version 2>/dev/null || echo missing) is older than 22; typescript-native-lsp needs 22.18+ (mise use -g node@lts)"
fi
