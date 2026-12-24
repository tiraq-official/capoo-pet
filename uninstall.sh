#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/capoo-pet"
LAUNCHER="$HOME/.local/bin/capoo-pet"

if [[ -z "${NO_COLOR:-}" && -t 1 ]]; then
    C_LAV=$'\033[38;5;147m'
    C_MINT=$'\033[38;5;114m'
    C_BOLD=$'\033[1m'
    C_RESET=$'\033[0m'
else
    C_LAV="" C_MINT="" C_BOLD="" C_RESET=""
fi

echo ""
printf "  %s✦%s %sStopping Capoo Pet...%s\n" "$C_LAV" "$C_RESET" "$C_BOLD" "$C_RESET"
pkill -f "qs -p $INSTALL_DIR" 2>/dev/null || true

printf "  %s✦%s %sRemoving %s and %s...%s\n" "$C_LAV" "$C_RESET" "$C_BOLD" "$INSTALL_DIR" "$LAUNCHER" "$C_RESET"
rm -rf "$INSTALL_DIR" "$LAUNCHER"

printf "  %s✓%s Capoo Pet uninstalled. See you next time! ₍^. .^₎⟆\n\n" "$C_MINT" "$C_RESET"
