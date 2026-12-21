#!/usr/bin/env bash
# claude module: Claude Code, its settings, the status bar, plugins and their language
# servers, and the codegraph MCP server.
# Idempotent and runnable on its own: bash modules/claude/install.sh
set -euo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
. "$MODULE_DIR/../../lib/common.sh"

# Claude Code reads CLAUDE_CONFIG_DIR when set; its global .claude.json then lives inside it.
if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
  CLAUDE_DIR="$CLAUDE_CONFIG_DIR"
  CLAUDE_JSON="$CLAUDE_DIR/.claude.json"
else
  CLAUDE_DIR="$HOME/.claude"
  CLAUDE_JSON="$HOME/.claude.json"
fi
SETTINGS="$CLAUDE_DIR/settings.json"
mkdir -p "$CLAUDE_DIR"

step "Claude Code"
if have claude; then
  skip "claude $(claude --version 2>/dev/null | awk '{print $1}') present"
else
  run "Claude Code (native installer)" bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
  refresh_path
  have claude || die "claude is not on PATH after install"
fi

step "Status bar"
# Link the config first: the status bar installer never overwrites an existing one.
backup_then_link "$MODULE_DIR/statusline.conf" "$CLAUDE_DIR/statusline.conf"
# The official installer is safe to re-run and is also how the bar updates. It adds a
# statusLine entry to settings.json only when there is none.
if ! run "claude-code-status-bar installed/updated" \
  bash -c 'curl -fsSL https://raw.githubusercontent.com/briansmith80/claude-code-status-bar/main/install.sh | bash'; then
  warn "status bar install failed; re-run ./install.sh claude"
fi

step "Settings"
# settings.json is merged, never linked: Claude Code, plugins and other tools (Orca, Rex,
# codegraph) write to it. Keys in modules/claude/settings.json win; every other key stays.
# permissions.allow is unioned so local grants survive.
merge_settings() {
  local current merged
  current="$(mktemp)"; merged="$(mktemp)"
  if [ -s "$SETTINGS" ]; then cp "$SETTINGS" "$current"; else echo '{}' >"$current"; fi
  jq --slurpfile base "$MODULE_DIR/settings.json" \
     --arg statusline "bash \"$CLAUDE_DIR/statusline-command.sh\"" '
    def union(a; b): (a // []) + (b // []) | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);
    . as $current
    | ($current * $base[0])
    | .permissions.allow = union($current.permissions.allow; $base[0].permissions.allow)
    # A statusLine without a command is invalid; fill it when the installer could not.
    | .statusLine.command //= $statusline
  ' "$current" >"$merged"
  if [ -s "$SETTINGS" ] && [ "$(jq -S . "$SETTINGS")" = "$(jq -S . "$merged")" ]; then
    skip "settings.json up to date"
  else
    [ -s "$SETTINGS" ] && cp "$SETTINGS" "$SETTINGS.bak-$(date +%Y%m%d-%H%M%S)"
    cat "$merged" >"$SETTINGS"
    ok "settings.json merged (previous copy kept as settings.json.bak-*)"
  fi
  rm -f "$current" "$merged"
}
merge_settings

step "Plugins"
installed_json="$(claude plugin list --json 2>>"$DOTFILES_LOG" || echo '[]')"
marketplaces_json="$(claude plugin marketplace list --json 2>>"$DOTFILES_LOG" || echo '[]')"

ensure_marketplace() {
  local name="$1" repo="$2"
  if printf '%s' "$marketplaces_json" | jq -e --arg n "$name" 'any(.[]; .name == $n)' >/dev/null; then
    return 0
  fi
  run "marketplace $name ($repo)" claude plugin marketplace add "$repo" || return 1
  marketplaces_json="$(claude plugin marketplace list --json 2>>"$DOTFILES_LOG" || echo '[]')"
}

ensure_plugin() {
  local name="$1" marketplace="$2" repo="$3" id="$1@$2" state provider
  state="$(printf '%s' "$installed_json" | jq -r --arg id "$id" \
    'map(select(.id == $id)) | if length == 0 then "missing" elif .[0].enabled then "enabled" else "disabled" end')"
  case "$state" in
    enabled) skip "$id"; return 0 ;;
    disabled) run "$id enabled" claude plugin enable "$id"; return ;;
  esac
  # Same plugin from another marketplace (e.g. Claude's built-in plugin directory).
  provider="$(printf '%s' "$installed_json" | jq -r --arg n "$name" \
    '[.[] | select(.enabled and (.id | split("@")[0]) == $n) | .id][0] // empty')"
  if [ -n "$provider" ]; then skip "$name (provided by $provider)"; return 0; fi
  ensure_marketplace "$marketplace" "$repo" || return 1
  run "$id installed" claude plugin install "$id" --scope user --yes
}

plugin_failures=0
while read -r name marketplace repo; do
  case "$name" in ''|'#'*) continue ;; esac
  ensure_plugin "$name" "$marketplace" "$repo" || plugin_failures=$((plugin_failures + 1))
done <"$MODULE_DIR/plugins"
[ "$plugin_failures" -eq 0 ] || warn "$plugin_failures plugin(s) failed to install; re-run ./install.sh claude"

step "Language servers"
# Each LSP plugin starts a server binary from PATH. npm packages go to ~/.local so they do
# not need root and survive Node version switches.
npm_server() {
  local cmd="$1" pkg="$2"
  if have "$cmd"; then skip "$cmd present"
  elif have npm; then run "$cmd (npm $pkg)" npm install --global --prefix "$HOME/.local" "$pkg" || warn "could not install $pkg"
  else warn "$cmd missing and npm unavailable"
  fi
}
npm_server intelephense intelephense                               # php-lsp
npm_server typescript-language-server typescript-language-server   # typescript-native-lsp, TS 6 and older

if have laravel-lsp; then skip "laravel-lsp present"
elif have composer; then run "laravel-lsp (composer laravel/lsp)" composer global require laravel/lsp || warn "could not install laravel/lsp"
else warn "laravel-lsp needs Composer: composer global require laravel/lsp"
fi

if have sourcekit-lsp; then skip "sourcekit-lsp present"
else
  case "$DOTFILES_PLATFORM" in
    macos) warn "sourcekit-lsp missing: install Xcode or run xcode-select --install" ;;
    omarchy) warn "sourcekit-lsp ships with the Swift toolchain (see swift.org/install); swift-lsp stays idle until then" ;;
  esac
fi

if have kotlin-lsp; then skip "kotlin-lsp present"
else
  case "$DOTFILES_PLATFORM" in
    macos) run "kotlin-lsp (brew)" brew install JetBrains/utils/kotlin-lsp || warn "could not install kotlin-lsp" ;;
    omarchy)
      if have yay; then run "kotlin-lsp (AUR kotlin-lsp-bin)" yay -S --needed --noconfirm kotlin-lsp-bin || warn "could not install kotlin-lsp-bin"
      else warn "kotlin-lsp missing: install the AUR package kotlin-lsp-bin"
      fi ;;
  esac
fi

step "codegraph"
if have codegraph; then
  skip "codegraph $(codegraph --version 2>/dev/null) present"
else
  run "codegraph CLI (official installer)" \
    bash -c 'curl -fsSL https://raw.githubusercontent.com/colbymchenry/codegraph/main/install.sh | sh' \
    || warn "codegraph install failed"
  refresh_path
fi
if [ -f "$CLAUDE_JSON" ] && jq -e '.mcpServers.codegraph' "$CLAUDE_JSON" >/dev/null 2>&1; then
  skip "codegraph MCP server registered"
elif have codegraph; then
  run "codegraph MCP server registered" codegraph install --target claude --location global --yes \
    || warn "codegraph install --target claude failed"
fi

step "Check"
installed_json="$(claude plugin list --json 2>>"$DOTFILES_LOG" || echo '[]')"
missing=""
while read -r name marketplace _; do
  case "$name" in ''|'#'*) continue ;; esac
  printf '%s' "$installed_json" | jq -e --arg n "$name" \
    'any(.[]; .enabled and (.id | split("@")[0]) == $n)' >/dev/null || missing="$missing $name@$marketplace"
done <"$MODULE_DIR/plugins"
if [ -z "$missing" ]; then ok "all listed plugins enabled"; else warn "plugins not enabled:$missing"; fi
jq -e . "$SETTINGS" >/dev/null && ok "settings.json is valid JSON"
