# ~/.zshrc — interactive shell config. PATH and exported env live in ~/.zshenv.

export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="agnoster"
AGNOSTER_DIR_FG=black

plugins=(git)

source "$ZSH/oh-my-zsh.sh"

# --- Modular config loader ---
# Interactive-only settings from ~/.config/zsh/src/.
ZSH_CONFIG="$HOME/.config/zsh/src"

# Exports: interactive tool setup (fnm).
[ -f "$ZSH_CONFIG/exports" ] && source "$ZSH_CONFIG/exports"

# Functions: helpers + zoxide init (must come after oh-my-zsh's compinit above).
[ -f "$ZSH_CONFIG/functions" ] && source "$ZSH_CONFIG/functions"

# Aliases.
[ -f "$ZSH_CONFIG/aliases" ] && source "$ZSH_CONFIG/aliases"

unset ZSH_CONFIG
