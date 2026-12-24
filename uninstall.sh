#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/capoo-pet"
LAUNCHER="$HOME/.local/bin/capoo-pet"

echo "==> Stopping Capoo Pet (if running)"
pkill -f "qs -p $INSTALL_DIR" 2>/dev/null || true

echo "==> Removing $INSTALL_DIR and $LAUNCHER"
rm -rf "$INSTALL_DIR" "$LAUNCHER"

echo "==> Uninstalled Capoo Pet."
