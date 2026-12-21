# lib/common.sh — shared helpers for module installers. Source this, don't run it.
# Must run under macOS /bin/bash 3.2: no mapfile, associative arrays, ${v,,} or readlink -f.
# shellcheck shell=bash

DOTFILES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DOTFILES_ROOT

# ---------------------------------------------------------------- output ---
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_RESET=$'\033[0m' C_DIM=$'\033[2m' C_BOLD=$'\033[1m'
  C_RED=$'\033[31m' C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m' C_BLUE=$'\033[34m'
else
  C_RESET='' C_DIM='' C_BOLD='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE=''
fi

# One log file per run, shared by the dispatcher and every module it starts.
: "${DOTFILES_LOG:=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/install-$(date +%Y%m%d-%H%M%S).log}"
# Warnings collected for the final summary.
: "${DOTFILES_REPORT:=${DOTFILES_LOG%.log}.warnings}"
export DOTFILES_LOG DOTFILES_REPORT
mkdir -p "$(dirname "$DOTFILES_LOG")"
touch "$DOTFILES_LOG" "$DOTFILES_REPORT"

step() { printf '\n  %s%s%s\n' "$C_BOLD" "$*" "$C_RESET"; }
ok()   { printf '    %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
skip() { printf '    %s• %s%s\n' "$C_DIM" "$*" "$C_RESET"; }
info() { printf '    %s→%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
warn() {
  printf '    %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*"
  printf '%s\n' "$*" >>"$DOTFILES_REPORT"
}
die() { printf '    %s✗ %s%s\n' "$C_RED" "$*" "$C_RESET" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
# pretty <path> — show a path under $HOME as ~/...
# shellcheck disable=SC2088  # the ~ is display text, not a path to expand
pretty() { case "$1" in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }

# run <label> <cmd> [args...] — run a command with its output sent to the log. Prints one
# status line. On failure shows the last lines of output and returns the exit code, so the
# caller decides whether the failure is fatal. Never use it for commands that prompt.
run() {
  local label="$1" start rc; shift
  printf '\n### %s\n$ %s\n' "$label" "$*" >>"$DOTFILES_LOG"
  start=$(($(wc -l <"$DOTFILES_LOG") + 1))
  if "$@" >>"$DOTFILES_LOG" 2>&1 </dev/null; then
    ok "$label"
  else
    rc=$?
    printf '    %s✗%s %s %s(exit %s)%s\n' "$C_RED" "$C_RESET" "$label" "$C_DIM" "$rc" "$C_RESET"
    tail -n +"$start" "$DOTFILES_LOG" | tail -n 15 | sed 's/^/      /'
    return "$rc"
  fi
}

# --------------------------------------------------------------- platform ---
# detect_platform prints "macos", "omarchy" or "unsupported".
detect_platform() {
  case "$(uname -s)" in
    Darwin) echo macos ;;
    Linux)
      if [ -d "$HOME/.local/share/omarchy" ] && have pacman; then echo omarchy; else echo unsupported; fi ;;
    *) echo unsupported ;;
  esac
}
: "${DOTFILES_PLATFORM:=$(detect_platform)}"
export DOTFILES_PLATFORM

# Put every tool location the zsh config uses on PATH, so a module sees what the user's
# shell sees even though installers run in a plain bash.
refresh_path() {
  local d
  for d in \
    "$HOME/.local/share/mise/shims" \
    "$HOME/.local/bin" \
    "$HOME/.local/share/lerd/bin" \
    "$HOME/.bun/bin" \
    "$HOME/.cargo/bin" \
    "$HOME/.config/composer/vendor/bin" \
    "$HOME/.composer/vendor/bin" \
    /opt/homebrew/bin \
    /usr/local/bin; do
    case ":$PATH:" in *":$d:"*) ;; *) [ -d "$d" ] && PATH="$d:$PATH" ;; esac
  done
  export PATH
}
refresh_path

# --------------------------------------------------------------- packages ---
# pkg_install <command>:<package> ... — install the package for each command that is not on
# PATH yet. Checking the command, not the package name, avoids fighting packages that
# provide the same tool under another name (Omarchy's mise-bin, a pre-installed zsh).
pkg_install() {
  local pair cmd pkg missing=""
  for pair in "$@"; do
    cmd="${pair%%:*}"; pkg="${pair#*:}"
    if have "$cmd"; then skip "$cmd already installed"; else missing="$missing $pkg"; fi
  done
  [ -n "$missing" ] || return 0
  # shellcheck disable=SC2086  # word splitting of the package list is intended
  case "$DOTFILES_PLATFORM" in
    macos)   run "brew install$missing" brew install $missing ;;
    omarchy) run "pacman -S$missing" sudo pacman -S --needed --noconfirm $missing ;;
  esac
}

# ------------------------------------------------------------------ files ---
# backup <path> — move an existing file or link aside to <path>.bak-<timestamp>.
backup() {
  local bak; bak="$1.bak-$(date +%Y%m%d-%H%M%S)"
  mv "$1" "$bak"
  warn "backed up $(pretty "$1") -> $(pretty "$bak")"
}

# backup_then_link <source> <dest> — symlink dest -> source, backing up whatever was there.
# A correct existing link is left untouched.
backup_then_link() {
  local src="$1" dest="$2"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    skip "$(pretty "$dest") already linked"; return 0
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then backup "$dest"; fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  ok "linked $(pretty "$dest")"
}

# link_home_tree <module-dir> — symlink every file under <module-dir>/home into $HOME at the
# same relative path. No-op when the module has no home/ folder.
link_home_tree() {
  local home_dir="$1/home" f
  [ -d "$home_dir" ] || return 0
  while IFS= read -r -d '' f; do
    backup_then_link "$f" "$HOME/${f#"$home_dir"/}"
  done < <(find "$home_dir" -type f -print0 | sort -z)
}

BLOCK_BEGIN='# >>> dotfiles >>>'
BLOCK_END='# <<< dotfiles <<<'

# write_block <file> <body> — keep one marker-delimited block in <file>, rewritten in place on
# every run. Lines outside the markers are never touched, so other installers (rustup, bun,
# OrbStack, project bootstraps) can keep appending to the file. A symlink left by an older
# layout of this repo is replaced with a real file.
write_block() {
  local file="$1" body="$2" tmp
  if [ -L "$file" ]; then
    case "$(readlink "$file")" in
      "$DOTFILES_ROOT"/*) rm "$file"; info "removed old repo link $(pretty "$file")" ;;
      *) backup "$file" ;;
    esac
  fi
  [ -f "$file" ] || : >"$file"
  tmp="$(mktemp)"
  BODY="$body" awk -v begin="$BLOCK_BEGIN" -v end="$BLOCK_END" '
    function emit() { print begin; print ENVIRON["BODY"]; print end; done = 1 }
    $0 == begin { if (!done) emit(); skip = 1; next }
    skip { if ($0 == end) skip = 0; next }
    { print }
    END { if (!done) emit() }' "$file" >"$tmp"
  if [ "$(cksum <"$tmp")" = "$(cksum <"$file")" ]; then
    skip "$(pretty "$file") block up to date"
  else
    cat "$tmp" >"$file"
    ok "wrote $(pretty "$file") block"
  fi
  rm -f "$tmp"
}

# has_block <file> — true when <file> already carries the managed block.
has_block() { [ -f "$1" ] && grep -qxF "$BLOCK_BEGIN" "$1"; }
