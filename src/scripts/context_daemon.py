#!/usr/bin/env python3
"""
Capoo Pet — Real-Time Hyprland & MPRIS Context Daemon
Listens to Hyprland's IPC socket2 for instant window/workspace/fullscreen events
and polls MPRIS (playerctl) lightly for music state. Emits compact JSON lines to stdout.
Zero third-party Python dependencies (stdlib only).
"""

import json
import os
import select
import socket
import subprocess
import sys
import time

# ── Activity Classification Rules (customize freely!) ─────────────────────────
PDF_CLASSES = {
    "zathura", "org.pwmt.zathura", "okular", "evince", "org.gnome.evince",
    "mupdf", "sioyek", "foliate", "calibre", "xournalpp", "qpdfview", "atril",
}

FOCUS_CLASSES = {
    "vscodium", "codium", "code", "code-oss", "code-url-handler",
    "neovide", "helix", "emacs", "sublime_text", "zed", "dev.zed.zed",
    "obsidian", "logseq", "anki", "libreoffice", "libreoffice-writer",
    "libreoffice-calc", "libreoffice-impress", "soffice.bin",
    "kicad", "blender", "gimp", "inkscape", "krita", "darktable",
    "android-studio", "jetbrains-idea", "jetbrains-pycharm", "jetbrains-clion",
    "jetbrains-studio", "jetbrains-webstorm", "wireshark", "ghidra",
}

TERMINAL_CLASSES = {
    "kitty", "foot", "alacritty", "wezterm", "org.wezfurlong.wezterm",
    "ghostty", "com.mitchellh.ghostty", "konsole", "st", "urxvt", "rio",
}

TERMINAL_FOCUS_KEYWORDS = (
    "hx ", "helix", "nvim", "vim ", "nano ", "cargo", "make", "cmake",
    "ninja", "gcc", "clang", "python", "pytest", "gdb", "lldb", "git ",
    "ssh ", "tmux", "repo ", "lunch", "mka", "adb ", "fastboot", "docker",
)

BROWSER_CLASSES = {
    "firefox", "librewolf", "zen", "zen-alpha", "zen-browser",
    "chromium", "google-chrome", "brave-browser", "vivaldi-stable",
    "microsoft-edge", "thorium-browser", "qutebrowser", "floorp",
}

BROWSER_FOCUS_KEYWORDS = (
    ".pdf", "pdf", "arxiv", "scholar.google", "google docs", "google sheets",
    "overleaf", "notion", "leetcode", "hackerrank", "coursera", "edx",
    "documentation", "docs.", "mdn web docs", "archwiki", "man page",
    "github.com", "gitlab.com", "stackoverflow",
)

GAMING_CLASSES = {
    "gamescope", "steam", "lutris", "heroic", "retroarch", "pcsx2",
    "rpcs3", "dolphin-emu", "yuzu", "ryujinx", "ppsspp", "osu!",
    "minecraft", "prism-launcher", "prismlauncher", "factorio", "terraria",
    "cs2", "dota2", "hl2_linux", "hollow_knight", "celeste", "stardew valley",
}

GAMING_CLASS_PREFIXES = (
    "steam_app_", "wine", "proton", "heroic", "net.lutris.",
)

VIDEO_PLAYER_CLASSES = {
    "mpv", "vlc", "celluloid", "haruna", "totem", "smplayer", "kodi",
}


def run_cmd(cmd, timeout=1.0):
    try:
        res = subprocess.run(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            text=True, timeout=timeout, check=False
        )
        return res.stdout.strip()
    except Exception:
        return ""


def hypr_json(subcmd):
    raw = run_cmd(["hyprctl", subcmd, "-j"], timeout=1.0)
    if not raw:
        return None
    try:
        return json.loads(raw)
    except Exception:
        return None


def get_music_state():
    """Return (is_playing: bool, title: str) via playerctl if available."""
    status_all = run_cmd(["playerctl", "-a", "status"], timeout=0.6)
    if not status_all:
        return False, ""
    lines = [ln.strip().lower() for ln in status_all.splitlines() if ln.strip()]
    playing = any(ln == "playing" for ln in lines)
    if not playing:
        return False, ""
    meta = run_cmd(
        ["playerctl", "metadata", "--format", "{{artist}} - {{title}}"],
        timeout=0.6
    )
    return True, meta[:80]


def classify_activity(active_win):
    """Classify the currently focused Hyprland window into (mode, reason)."""
    if not active_win or not active_win.get("address"):
        return "casual", "desktop"

    cls = (active_win.get("class") or active_win.get("initialClass") or "").strip().lower()
    title = (active_win.get("title") or "").strip().lower()
    fullscreen = int(active_win.get("fullscreen", 0) or 0)

    # 1. Explicit gaming classes/prefixes
    if cls in GAMING_CLASSES or any(cls.startswith(p) for p in GAMING_CLASS_PREFIXES):
        return "gaming", f"game:{cls}"

    # 2. PDF readers
    if cls in PDF_CLASSES:
        return "focus", "pdf"

    # 3. IDEs / editors / office / design tools
    if cls in FOCUS_CLASSES or cls.startswith("jetbrains-") or cls.startswith("libreoffice"):
        return "focus", f"work:{cls}"

    # 4. Terminals (focus if running editor/compiler/dev tools, casual otherwise)
    if cls in TERMINAL_CLASSES:
        if any(kw in title for kw in TERMINAL_FOCUS_KEYWORDS):
            return "focus", "terminal_work"
        return "focus", "terminal"

    # 5. Browsers: PDF / docs / study tabs -> focus, else casual
    if cls in BROWSER_CLASSES or "chrome" in cls or "firefox" in cls:
        if any(kw in title for kw in BROWSER_FOCUS_KEYWORDS):
            if ".pdf" in title or "pdf" in title:
                return "focus", "browser_pdf"
            return "focus", "browser_study"
        if fullscreen >= 1:
            # Fullscreen YouTube/video -> polite gaming/fullscreen corner mode
            return "gaming", "browser_fullscreen"
        return "casual", "browser"

    # 6. Video players in fullscreen -> keep out of the way in corner
    if cls in VIDEO_PLAYER_CLASSES and fullscreen >= 1:
        return "gaming", "video_fullscreen"

    # 7. Any other unknown fullscreen app is very likely a native game
    if fullscreen >= 1:
        return "gaming", f"fullscreen:{cls or 'app'}"

    return "casual", cls or "casual"


def build_snapshot(music_playing, music_title):
    monitors = hypr_json("monitors") or []
    active_mon = None
    for m in monitors:
        if m.get("focused"):
            active_mon = m
            break
    if not active_mon and monitors:
        active_mon = monitors[0]

    mon_x = int(active_mon.get("x", 0)) if active_mon else 0
    mon_y = int(active_mon.get("y", 0)) if active_mon else 0
    mon_scale = float(active_mon.get("scale", 1.0) or 1.0) if active_mon else 1.0
    mon_w = int(round((active_mon.get("width", 1920) if active_mon else 1920) / mon_scale))
    mon_h = int(round((active_mon.get("height", 1080) if active_mon else 1080) / mon_scale))
    active_ws = active_mon.get("activeWorkspace", {}).get("id", 1) if active_mon else 1

    active_win = hypr_json("activewindow") or {}
    clients = hypr_json("clients") or []

    visible_windows = []
    for c in clients:
        if not c.get("mapped", True) or c.get("hidden", False):
            continue
        ws_id = c.get("workspace", {}).get("id", -1)
        if ws_id != active_ws:
            continue
        at = c.get("at") or [0, 0]
        sz = c.get("size") or [0, 0]
        if sz[0] < 40 or sz[1] < 40:
            continue
        # Convert to monitor-local logical coordinates
        lx = int(at[0]) - mon_x
        ly = int(at[1]) - mon_y
        lw = int(sz[0])
        lh = int(sz[1])
        # Keep only windows intersecting the active monitor
        if lx + lw <= 0 or ly + lh <= 0 or lx >= mon_w or ly >= mon_h:
            continue
        visible_windows.append({
            "address": c.get("address", ""),
            "class": c.get("class", ""),
            "title": (c.get("title", "") or "")[:60],
            "x": lx,
            "y": ly,
            "w": lw,
            "h": lh,
            "floating": bool(c.get("floating", False)),
            "fullscreen": int(c.get("fullscreen", 0) or 0),
            "focused": c.get("address", "") == active_win.get("address", ""),
        })

    mode, reason = classify_activity(active_win)
    return {
        "mode": mode,
        "reason": reason,
        "music": music_playing,
        "music_title": music_title,
        "workspace": active_ws,
        "monitor": {"x": mon_x, "y": mon_y, "w": mon_w, "h": mon_h, "scale": mon_scale},
        "active_window": {
            "address": active_win.get("address", ""),
            "class": active_win.get("class", ""),
            "title": (active_win.get("title", "") or "")[:60],
            "fullscreen": int(active_win.get("fullscreen", 0) or 0),
        },
        "windows": visible_windows,
    }


def connect_hypr_socket2():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    xdg = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    if not sig:
        return None
    candidates = [
        os.path.join(xdg, "hypr", sig, ".socket2.sock"),
        os.path.join("/tmp", "hypr", sig, ".socket2.sock"),
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                sock.connect(path)
                sock.setblocking(False)
                return sock
            except Exception:
                pass
    return None


RELEVANT_EVENTS = (
    "activewindow>>", "activewindowv2>>", "openwindow>>", "closewindow>>",
    "movewindow>>", "movewindowv2>>", "windowtitle>>", "workspace>>",
    "workspacev2>>", "focusedmon>>", "fullscreen>>", "changefloatingmode>>",
)


def main():
    sock = connect_hypr_socket2()
    music_playing, music_title = get_music_state()
    last_music_check = time.monotonic()
    last_emit = 0.0
    pending_update = True
    buf = ""

    while True:
        now = time.monotonic()

        # Refresh MPRIS state every 2.0s
        if now - last_music_check >= 2.0:
            new_playing, new_title = get_music_state()
            if new_playing != music_playing or new_title != music_title:
                music_playing, music_title = new_playing, new_title
                pending_update = True
            last_music_check = now

        # Emit snapshot (debounced to 60ms so bursts of Hyprland events collapse cleanly)
        if pending_update and (now - last_emit >= 0.06):
            snap = build_snapshot(music_playing, music_title)
            sys.stdout.write(json.dumps(snap, separators=(",", ":")) + "\n")
            sys.stdout.flush()
            last_emit = now
            pending_update = False

        if sock is not None:
            r, _, _ = select.select([sock], [], [], 0.25)
            if r:
                try:
                    chunk = sock.recv(4096).decode("utf-8", errors="ignore")
                    if not chunk:
                        sock.close()
                        sock = None
                        time.sleep(0.5)
                        sock = connect_hypr_socket2()
                        pending_update = True
                        continue
                    buf += chunk
                    while "\n" in buf:
                        line, buf = buf.split("\n", 1)
                        if any(line.startswith(ev) for ev in RELEVANT_EVENTS):
                            pending_update = True
                except BlockingIOError:
                    pass
                except Exception:
                    try:
                        sock.close()
                    except Exception:
                        pass
                    sock = None
        else:
            # Fallback polling if socket2 unavailable
            time.sleep(0.6)
            sock = connect_hypr_socket2()
            pending_update = True


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
