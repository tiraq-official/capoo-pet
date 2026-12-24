#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/capoo-pet"
CONFIG_FILE="$INSTALL_DIR/config.json"
BIN_DIR="$HOME/.local/bin"
LAUNCHER="$BIN_DIR/capoo-pet"

echo "==> Installing Capoo Pet to $INSTALL_DIR"
mkdir -p "$INSTALL_DIR" "$BIN_DIR"

rm -rf "$INSTALL_DIR/src" "$INSTALL_DIR/assets" "$INSTALL_DIR/browser-extension" "$INSTALL_DIR/shell.qml"
cp -r "$SCRIPT_DIR/shell.qml" "$SCRIPT_DIR/src" "$SCRIPT_DIR/assets" "$SCRIPT_DIR/browser-extension" "$INSTALL_DIR/"
chmod +x "$INSTALL_DIR/src/scripts/context_daemon.py"

# ── Interactive Activity-Detection Setup ──────────────────────────────────────
BACKEND="url_bridge"
GEMINI_KEY=""

if [[ -t 0 ]]; then
    echo ""
    echo "Choose Capoo's screen-awareness backend:"
    echo "  [1] Browser URL Bridge  (100% local & private, ~0% CPU, no API key)"
    echo "  [2] Gemini Vision API   (Understands AI chats & YouTube content; needs API key; strict privacy blocklist)"
    echo "  [3] Hybrid              (Browser URL Bridge + Gemini Vision fallback for ambiguous tabs)"
    read -rp "Select [1/2/3] (default 1): " choice
    choice="${choice:-1}"

    case "$choice" in
        2) BACKEND="gemini" ;;
        3) BACKEND="hybrid" ;;
        *) BACKEND="url_bridge" ;;
    esac

    if [[ "$BACKEND" == "gemini" || "$BACKEND" == "hybrid" ]]; then
        echo ""
        echo "Privacy note: Screenshots are downscaled in memory (never written to disk)"
        echo "and automatically skipped for private/incognito tabs, password managers,"
        echo "terminals, banking, mail, Telegram/Discord, and games."
        read -rsp "Enter your Google AI Studio Gemini API key (input hidden): " GEMINI_KEY
        echo ""
        if [[ -z "$GEMINI_KEY" ]]; then
            echo "No API key entered; falling back to local Browser URL Bridge."
            BACKEND="url_bridge"
        fi
    fi

    python3 - "$CONFIG_FILE" "$BACKEND" "$GEMINI_KEY" << 'PYEOF'
import json, os, sys
cfg_path, backend, api_key = sys.argv[1], sys.argv[2], sys.argv[3]
cfg = {
    "backend": backend,
    "url_bridge_port": 47321,
    "gemini_api_key": api_key,
    "gemini_model": "gemini-flash-lite-latest",
    "vision_cooldown_sec": 25.0,
    "vision_settle_sec": 1.2,
    "privacy_exclude_keywords": []
}
with open(cfg_path, "w", encoding="utf-8") as f:
    json.dump(cfg, f, indent=2)
os.chmod(cfg_path, 0o600)
PYEOF
    echo "==> Saved config to $CONFIG_FILE (chmod 600, backend=$BACKEND)"
elif [[ ! -f "$CONFIG_FILE" ]]; then
    python3 - "$CONFIG_FILE" << 'PYEOF'
import json, os, sys
cfg = {
    "backend": "url_bridge",
    "url_bridge_port": 47321,
    "gemini_api_key": "",
    "gemini_model": "gemini-flash-lite-latest",
    "vision_cooldown_sec": 25.0,
    "vision_settle_sec": 1.2,
    "privacy_exclude_keywords": []
}
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(cfg, f, indent=2)
os.chmod(sys.argv[1], 0o600)
PYEOF
fi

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
    test-vision)
        exec python3 "$PET_DIR/src/scripts/context_daemon.py" --test-vision
        ;;
    toggle|status|focus)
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
        echo "Usage: capoo-pet [start|run|stop|toggle|focus|status|mode <auto|casual|focus|gaming>|size <tiny|small|medium|large|px>]" >&2
        exit 1
        ;;
esac
EOF

chmod +x "$LAUNCHER"

echo ""
echo "==> Installed Capoo Pet!"
echo "    Run now:    $LAUNCHER"
echo "    Autostart:  exec-once = $LAUNCHER"
if [[ "$BACKEND" == "url_bridge" || "$BACKEND" == "hybrid" ]]; then
    echo "    Browser Bridge Extension (optional, recommended for exact tab detection):"
    echo "      Firefox/Zen: about:debugging#/runtime/this-firefox -> Load Temporary Add-on -> $INSTALL_DIR/browser-extension/manifest.json"
    echo "      Chromium/Brave: chrome://extensions -> Developer mode -> Load unpacked -> $INSTALL_DIR/browser-extension"
fi
if [[ "$BACKEND" == "gemini" || "$BACKEND" == "hybrid" ]]; then
    echo "    Vision requirement: ensure 'grim' is installed (sudo pacman -S grim)"
fi
echo "    Music detection:    ensure 'playerctl' is installed (sudo pacman -S playerctl)"
