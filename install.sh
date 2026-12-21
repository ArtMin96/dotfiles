#!/usr/bin/env bash
# Bootstrap macOS or Omarchy by running module installers under modules/, in order.
#
#   ./install.sh            # run every module
#   ./install.sh zsh        # run only the named module(s), still in the standard order
#   ./install.sh --list     # list modules in run order
#
# Every module is idempotent, so this is safe to re-run. Runs under macOS /bin/bash 3.2.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
. "$ROOT/lib/common.sh"

# Run order: core installs the package manager and runtimes the later modules rely on.
MODULES="core zsh claude"

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; }

selected_modules() {
  local m wanted
  [ "$#" -eq 0 ] && { echo "$MODULES"; return; }
  for wanted in "$@"; do
    case " $MODULES " in *" $wanted "*) ;; *) die "no such module: $wanted (try ./install.sh --list)" ;; esac
  done
  for m in $MODULES; do
    for wanted in "$@"; do [ "$m" = "$wanted" ] && printf '%s ' "$m"; done
  done
  return 0
}

keep_sudo_alive() {
  info "sudo is needed for system packages"
  sudo -v || die "sudo authentication failed"
  while true; do sudo -n true 2>/dev/null; sleep 50; kill -0 "$$" 2>/dev/null || exit; done &
  SUDO_KEEPALIVE_PID=$!
  trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT
}

main() {
  case "${1:-}" in
    --list) for m in $MODULES; do echo "$m"; done; return ;;
    -h|--help) usage; return ;;
  esac

  local mods total i=0 failed="" m
  mods="$(selected_modules "$@")"
  # shellcheck disable=SC2086  # intentional word count
  total="$(set -- $mods; echo $#)"

  printf '%sdotfiles%s  %s%s · %s%s\n' "$C_BOLD" "$C_RESET" "$C_DIM" "$DOTFILES_PLATFORM" "$(uname -m)" "$C_RESET"
  case "$DOTFILES_PLATFORM" in
    macos|omarchy) ;;
    *) die "unsupported system: only macOS and Omarchy (an Omarchy install has ~/.local/share/omarchy)" ;;
  esac
  [ "$(id -u)" -ne 0 ] || die "run as your own user, not root"
  printf '  %slog: %s%s\n' "$C_DIM" "$(pretty "$DOTFILES_LOG")" "$C_RESET"

  [ "$DOTFILES_PLATFORM" = omarchy ] && keep_sudo_alive

  for m in $mods; do
    i=$((i + 1))
    printf '\n%s[%s/%s] %s%s\n' "$C_BLUE$C_BOLD" "$i" "$total" "$m" "$C_RESET"
    if ! "$BASH" "$ROOT/modules/$m/install.sh"; then
      failed="$failed $m"
      printf '    %s✗ module %s failed; later modules may be incomplete%s\n' "$C_RED" "$m" "$C_RESET"
      # core provides what the others need, so stop there.
      [ "$m" = core ] && break
    fi
  done

  printf '\n%sSummary%s\n' "$C_BOLD" "$C_RESET"
  if [ -s "$DOTFILES_REPORT" ]; then
    sed "s/^/  ${C_YELLOW}!${C_RESET} /" "$DOTFILES_REPORT"
  fi
  if [ -n "$failed" ]; then
    printf '  %s✗ failed:%s%s\n  details: %s\n' "$C_RED" "$failed" "$C_RESET" "$DOTFILES_LOG"
    return 1
  fi
  printf '  %s✓ all modules done.%s Open a new terminal, or run: exec zsh\n' "$C_GREEN" "$C_RESET"
}

main "$@"
