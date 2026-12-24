#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/capoo-pet"
BIN_DIR="$HOME/.local/bin"
LAUNCHER="$BIN_DIR/capoo-pet"

echo "==> Installing Capoo Pet to $INSTALL_DIR"
mkdir -p "$INSTALL_DIR" "$BIN_DIR"

rm -rf "$INSTALL_DIR/src" "$INSTALL_DIR/assets" "$INSTALL_DIR/shell.qml"
cp -r "$SCRIPT_DIR/shell.qml" "$SCRIPT_DIR/src" "$SCRIPT_DIR/assets" "$INSTALL_DIR/"
chmod +x "$INSTALL_DIR/src/scripts/context_daemon.py"

cat > "$LAUNCHER" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

PET_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/capoo-pet"

cmd="${1:-start}"
shift || true

case "$cmd" in
    start)
        exec qs -p "$PET_DIR" -d
        ;;
    run|fg)
        exec qs -p "$PET_DIR"
        ;;
    stop|kill)
        pkill -f "qs -p $PET_DIR" 2>/dev/null || true
        ;;
    toggle|status)
        exec qs -p "$PET_DIR" ipc call capoo "$cmd"
        ;;
    mode|size)
        if [[ $# -lt 1 ]]; then
            echo "Usage: capoo-pet $cmd <value>" >&2
            exit 1
        fi
        exec qs -p "$PET_DIR" ipc call capoo "$cmd" "$1"
        ;;
    *)
        echo "Usage: capoo-pet [start|run|stop|toggle|status|mode <auto|casual|focus|gaming>|size <small|medium|large|px>]" >&2
        exit 1
        ;;
esac
EOF

chmod +x "$LAUNCHER"

echo "==> Installed!"
echo "    Run now:    $LAUNCHER"
echo "    Autostart:  Add to your Hyprland config:"
echo "                exec-once = $LAUNCHER"
echo "    Optional:   Ensure 'playerctl' is installed for music detection (sudo pacman -S playerctl)"
