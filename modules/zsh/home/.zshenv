# ~/.zshenv — environment for ALL zsh shells (login, interactive, scripts).
# Keep this minimal: only PATH and exported variables. No aliases, functions,
# hooks, or `eval` of interactive tools — those belong in ~/.zshrc.

# Keep PATH entries unique (zsh drops later duplicates). Fixes the doubled
# entries that accumulate when a nested shell re-sources the config.
typeset -U path PATH

# Binaries and language toolchains. herd-lite is first so its php wins.
path=(
  "$HOME/.config/herd-lite/bin"
  "$HOME/.local/bin"
  "$HOME/.cargo/bin"
  "$HOME/.local/share/fnm"
  "$HOME/development/flutter/bin"
  $path
)

export EDITOR="nano"

# herd-lite PHP looks here for additional .ini files.
export PHP_INI_SCAN_DIR="$HOME/.config/herd-lite/bin:$PHP_INI_SCAN_DIR"
