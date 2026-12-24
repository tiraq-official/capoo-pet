#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${CAPOO_REPO_URL:-https://github.com/tiraq-official/capoo-pet.git}"
INSTALL_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/capoo-pet"
CONFIG_FILE="$INSTALL_DIR/config.json"
BIN_DIR="$HOME/.local/bin"
LAUNCHER="$BIN_DIR/capoo-pet"
TMP_REPO=""

cleanup() {
    if [[ -n "$TMP_REPO" && -d "$TMP_REPO" ]]; then
        rm -rf "$TMP_REPO"
    fi
}
trap cleanup EXIT

# ── Pastel Capoo Palette (Cyan + Lavender) ───────────────────────────────────
if [[ -z "${NO_COLOR:-}" && ( -t 1 || -w /dev/tty ) ]]; then
    C_CYAN=$'\033[38;5;81m'
    C_LAV=$'\033[38;5;147m'
    C_PINK=$'\033[38;5;211m'
    C_MINT=$'\033[38;5;114m'
    C_WARN=$'\033[38;5;221m'
    C_DIM=$'\033[38;5;245m'
    C_BOLD=$'\033[1m'
    C_RESET=$'\033[0m'
else
    C_CYAN="" C_LAV="" C_PINK="" C_MINT="" C_WARN="" C_DIM="" C_BOLD="" C_RESET=""
fi

step()  { printf "  %s✦%s %s%s%s\n" "$C_LAV" "$C_RESET" "$C_BOLD" "$1" "$C_RESET"; }
ok()    { printf "  %s✓%s %s\n" "$C_MINT" "$C_RESET" "$1"; }
warn()  { printf "  %s○%s %s\n" "$C_WARN" "$C_RESET" "$1"; }
info()  { printf "  %s•%s %s%s%s\n" "$C_CYAN" "$C_RESET" "$C_DIM" "$1" "$C_RESET"; }

print_banner() {
    echo ""
    printf "  %s╭──────────────────────────────────────────────────╮%s\n" "$C_LAV" "$C_RESET"
    printf "  %s│%s   %s /\\_/\\ %s    %sCapoo Pet%s %sInstaller%s                %s│%s\n" \
        "$C_LAV" "$C_RESET" "$C_CYAN" "$C_RESET" "$C_BOLD$C_CYAN" "$C_RESET" "$C_LAV" "$C_RESET" "$C_LAV" "$C_RESET"
    printf "  %s│%s   %s( •ω• )%s    %sCute Hyprland + Quickshell Pet%s     %s│%s\n" \
        "$C_LAV" "$C_RESET" "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET" "$C_LAV" "$C_RESET"
    printf "  %s│%s   %s/  ~  \\%s    %stiraq-official/capoo-pet%s           %s│%s\n" \
        "$C_LAV" "$C_RESET" "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET" "$C_LAV" "$C_RESET"
    printf "  %s╰──────────────────────────────────────────────────╯%s\n" "$C_LAV" "$C_RESET"
    echo ""
}

print_banner

# ── Locate Local Repo or Clone for One-Liner Install ─────────────────────────
SOURCE_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    CANDIDATE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -f "$CANDIDATE_DIR/shell.qml" ]]; then
        SOURCE_DIR="$CANDIDATE_DIR"
    fi
fi

if [[ -z "$SOURCE_DIR" ]]; then
    if ! command -v git >/dev/null 2>&1; then
        printf "  %s✗%s 'git' is required for one-liner install (sudo pacman -S git)\n" "$C_PINK" "$C_RESET" >&2
        exit 1
    fi
    step "Fetching Capoo Pet from GitHub..."
    TMP_REPO="$(mktemp -d)"
    git clone --depth=1 --quiet "$REPO_URL" "$TMP_REPO"
    SOURCE_DIR="$TMP_REPO"
    ok "Downloaded latest release"
fi

# ── Copy Files ───────────────────────────────────────────────────────────────
step "Installing files to $INSTALL_DIR"
mkdir -p "$INSTALL_DIR" "$BIN_DIR"
rm -rf "$INSTALL_DIR/src" "$INSTALL_DIR/assets" "$INSTALL_DIR/browser-extension" "$INSTALL_DIR/shell.qml"
cp -r "$SOURCE_DIR/shell.qml" "$SOURCE_DIR/src" "$SOURCE_DIR/assets" "$SOURCE_DIR/browser-extension" "$INSTALL_DIR/"
chmod +x "$INSTALL_DIR/src/scripts/context_daemon.py"
ok "Sprites & Quickshell modules installed"

# ── Interactive Screen-Awareness Setup (works with curl | bash via /dev/tty) ─
HAS_TTY=false
if [[ -r /dev/tty && -w /dev/tty ]]; then
    HAS_TTY=true
fi

BACKEND="url_bridge"
GEMINI_KEY=""
CONFIGURE_BACKEND=true

if [[ -f "$CONFIG_FILE" ]]; then
    EXISTING_BACKEND="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("backend","url_bridge"))' "$CONFIG_FILE" 2>/dev/null || echo "url_bridge")"
    BACKEND="$EXISTING_BACKEND"
    if $HAS_TTY; then
        echo ""
        step "Existing config detected (backend: $EXISTING_BACKEND)"
        printf "  %sKeep your existing config & API key? [Y/n]:%s " "$C_CYAN" "$C_RESET"
        read -r keep_cfg </dev/tty || keep_cfg="y"
        if [[ -z "$keep_cfg" || "$keep_cfg" =~ ^[Yy]$ ]]; then
            CONFIGURE_BACKEND=false
            ok "Kept existing config at $CONFIG_FILE"
        fi
    else
        CONFIGURE_BACKEND=false
    fi
fi

if $CONFIGURE_BACKEND && $HAS_TTY; then
    echo ""
    step "Choose Capoo's screen-awareness backend"
    printf "    %s[1]%s %sBrowser URL Bridge%s  %s(100%% local & private, ~0%% CPU, no API key)%s\n" \
        "$C_CYAN" "$C_RESET" "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
    printf "    %s[2]%s %sGemini Vision API%s   %s(Understands AI chats & YouTube; needs API key)%s\n" \
        "$C_CYAN" "$C_RESET" "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
    printf "    %s[3]%s %sHybrid%s              %s(URL Bridge + Gemini Vision for ambiguous tabs)%s\n" \
        "$C_CYAN" "$C_RESET" "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
    echo ""
    printf "  %sSelect [1/2/3] (default 1):%s " "$C_LAV" "$C_RESET"
    read -r choice </dev/tty || choice="1"
    choice="${choice:-1}"

    case "$choice" in
        2) BACKEND="gemini" ;;
        3) BACKEND="hybrid" ;;
        *) BACKEND="url_bridge" ;;
    esac

    if [[ "$BACKEND" == "gemini" || "$BACKEND" == "hybrid" ]]; then
        echo ""
        info "Privacy: screenshots stay in RAM (never written to disk) and skip"
        info "incognito tabs, password managers, terminals, banking, mail & chats."
        printf "  %sGoogle AI Studio API key (hidden):%s " "$C_LAV" "$C_RESET"
        read -rs GEMINI_KEY </dev/tty || GEMINI_KEY=""
        echo ""
        if [[ -z "$GEMINI_KEY" ]]; then
            warn "No API key entered — falling back to local Browser URL Bridge"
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
    ok "Saved config (chmod 600, backend=$BACKEND)"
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
    ok "Created default config (backend=url_bridge)"
fi

# ── Install CLI Launcher ─────────────────────────────────────────────────────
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
    restart)
        pkill -f "qs -p $PET_DIR" 2>/dev/null || true
        sleep 0.25
        exec qs -p "$PET_DIR" -d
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
        echo "Usage: capoo-pet [start|run|stop|restart|toggle|focus|status|test-vision|mode <auto|casual|focus|gaming>|size <tiny|small|medium|large|px>]" >&2
        exit 1
        ;;
esac
EOF
chmod +x "$LAUNCHER"
ok "Installed launcher to $LAUNCHER"

# ── Dependency Check ─────────────────────────────────────────────────────────
echo ""
step "Checking dependencies"
command -v qs        >/dev/null 2>&1 && ok "quickshell (qs)"  || warn "quickshell not found — install quickshell"
command -v hyprctl   >/dev/null 2>&1 && ok "hyprland"         || warn "hyprctl not found — Hyprland required"
command -v python3   >/dev/null 2>&1 && ok "python3"          || warn "python3 not found — sudo pacman -S python"
command -v playerctl >/dev/null 2>&1 && ok "playerctl (music)" || warn "playerctl optional — sudo pacman -S playerctl"
if [[ "$BACKEND" == "gemini" || "$BACKEND" == "hybrid" ]]; then
    command -v grim >/dev/null 2>&1 && ok "grim (vision)"     || warn "grim required for Vision — sudo pacman -S grim"
fi

# ── Finish Card ──────────────────────────────────────────────────────────────
echo ""
printf "  %s╭──────────────────────────────────────────────────╮%s\n" "$C_CYAN" "$C_RESET"
printf "  %s│%s  %s♥ Capoo Pet is ready!%s                           %s│%s\n" "$C_CYAN" "$C_RESET" "$C_BOLD$C_PINK" "$C_RESET" "$C_CYAN" "$C_RESET"
printf "  %s│%s                                                  %s│%s\n" "$C_CYAN" "$C_RESET" "$C_CYAN" "$C_RESET"
printf "  %s│%s  %sLaunch:%s    capoo-pet                            %s│%s\n" "$C_CYAN" "$C_RESET" "$C_LAV" "$C_RESET" "$C_CYAN" "$C_RESET"
printf "  %s│%s  %sAutostart:%s exec-once = ~/.local/bin/capoo-pet   %s│%s\n" "$C_CYAN" "$C_RESET" "$C_LAV" "$C_RESET" "$C_CYAN" "$C_RESET"
printf "  %s╰──────────────────────────────────────────────────╯%s\n" "$C_CYAN" "$C_RESET"

if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    echo ""
    warn "Add ~/.local/bin to your PATH to run 'capoo-pet' from anywhere"
fi

if [[ "$BACKEND" == "url_bridge" || "$BACKEND" == "hybrid" ]]; then
    echo ""
    info "Optional browser extension for exact tab detection:"
    info "Firefox/Zen: about:debugging -> Load Temporary Add-on -> $INSTALL_DIR/browser-extension/manifest.json"
    info "Chromium:    chrome://extensions -> Load unpacked -> $INSTALL_DIR/browser-extension"
fi
echo ""
