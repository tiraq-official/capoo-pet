#!/usr/bin/env python3
"""
Capoo Pet — Real-Time Hyprland, MPRIS, Local URL Bridge & Privacy-First Gemini Vision Daemon
Zero third-party Python dependencies (stdlib only).
Backends (configured via ~/.config/quickshell/capoo-pet/config.json):
  - "url_bridge": 100% local & private (Hyprland IPC + localhost Browser URL Bridge)
  - "gemini":     Hyprland IPC + privacy-guarded Gemini Vision API on ambiguous windows
  - "hybrid":     Browser URL Bridge + Gemini Vision fallback for ambiguous AI/YouTube/web tabs
"""

import base64
import json
import os
import re
import select
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CONFIG_PATH = os.path.join(
    os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")),
    "quickshell", "capoo-pet", "config.json",
)

# ── App & Domain Classification Rules ─────────────────────────────────────────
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
    "notion-app", "joplin", "standard-notes",
}

TERMINAL_CLASSES = {
    "kitty", "foot", "alacritty", "wezterm", "org.wezfurlong.wezterm",
    "ghostty", "com.mitchellh.ghostty", "konsole", "st", "urxvt", "rio",
}

BROWSER_CLASSES = {
    "firefox", "org.mozilla.firefox", "librewolf", "zen", "zen-alpha", "zen-browser",
    "chromium", "google-chrome", "brave-browser", "vivaldi-stable",
    "microsoft-edge", "thorium-browser", "qutebrowser", "floorp",
}

GAMING_CLASSES = {
    "gamescope", "steam", "lutris", "heroic", "retroarch", "pcsx2",
    "rpcs3", "dolphin-emu", "yuzu", "ryujinx", "ppsspp", "osu!",
    "minecraft", "prism-launcher", "prismlauncher", "factorio", "terraria",
    "cs2", "dota2", "hl2_linux", "hollow_knight", "celeste", "stardew valley",
}

GAMING_CLASS_PREFIXES = ("steam_app_", "wine", "proton", "heroic", "net.lutris.")
VIDEO_PLAYER_CLASSES = {"mpv", "vlc", "celluloid", "haruna", "totem", "smplayer", "kodi"}

# Domains clearly classified as Focus (instant, 0% CPU)
FOCUS_DOMAINS = {
    "github.com", "gitlab.com", "bitbucket.org", "stackoverflow.com",
    "stackexchange.com", "developer.mozilla.org", "wiki.archlinux.org",
    "docs.google.com", "sheets.google.com", "slides.google.com",
    "keep.google.com", "notebooklm.google.com", "scholar.google.com",
    "overleaf.com", "notion.so", "arxiv.org", "ieeexplore.ieee.org",
    "springer.com", "researchgate.net", "wikipedia.org", "en.wikipedia.org",
    "leetcode.com", "codeforces.com", "hackerrank.com", "geeksforgeeks.org",
    "w3schools.com", "freecodecamp.org", "coursera.org", "edx.org",
    "udemy.com", "khanacademy.org", "colab.research.google.com",
    "kaggle.com", "huggingface.co", "developer.android.com", "docs.rs",
    "docs.python.org", "cppreference.com", "man7.org", "quizlet.com",
}

# Domains clearly classified as Casual (instant, 0% CPU, never screenshotted!)
CASUAL_DOMAINS = {
    "web.telegram.org", "discord.com", "web.whatsapp.com", "instagram.com",
    "facebook.com", "reddit.com", "old.reddit.com", "x.com", "twitter.com",
    "tiktok.com", "twitch.tv", "netflix.com", "primevideo.com", "hotstar.com",
    "crunchyroll.com", "hianime.to", "anilist.co", "myanimelist.net",
    "open.spotify.com", "music.youtube.com", "soundcloud.com", "pinterest.com",
}

# Ambiguous domains where content matters (AI chats & YouTube: could be study OR casual!)
AMBIGUOUS_DOMAINS = {
    "gemini.google.com", "chatgpt.com", "chat.openai.com", "claude.ai",
    "perplexity.ai", "chat.deepseek.com", "copilot.microsoft.com",
    "poe.com", "youtube.com", "m.youtube.com",
}

# Strict privacy blocklist: NEVER send screenshots to Gemini Vision when any of these match!
PRIVACY_EXCLUDE_CLASSES = {
    "keepassxc", "org.keepassxc.keepassxc", "bitwarden", "1password",
    "seahorse", "gnome-keyring", "polkit-gnome-authentication-agent-1",
    "telegram-desktop", "org.telegram.desktop", "vesktop", "discord",
    "signal", "element", "thunderbird",
}

PRIVACY_EXCLUDE_DOMAINS = {
    "mail.google.com", "outlook.live.com", "mail.proton.me", "proton.me",
    "web.telegram.org", "web.whatsapp.com", "discord.com", "instagram.com",
    "accounts.google.com", "myaccount.google.com", "vault.bitwarden.com",
    "paypal.com", "razorpay.com", "stripe.com", "paytm.com",
    "onlinesbi.sbi", "hdfcbank.com", "icicibank.com", "axisbank.com",
}

PRIVACY_EXCLUDE_KEYWORDS = (
    "private browsing", "incognito", "inprivate", "password", "passkey",
    "vault", "bitwarden", "keepass", "1password", "sign in", "log in",
    "login", "2fa", "otp", "authenticator", "bank", "netbanking", "upi",
    "checkout", "payment", "credit card", "debit card", "aadhaar", "pan card",
    "gmail", "inbox", "proton mail", "whatsapp", "telegram", "discord",
    "signal", "private chat", "direct message",
)

BROWSER_CASUAL_KEYWORDS = (
    "telegram", "discord", "whatsapp", "instagram", "facebook", "reddit",
    "twitter", "x.com", "tiktok", "twitch", "netflix", "prime video",
    "hotstar", "crunchyroll", "hianime", "anilist", "myanimelist",
    "spotify", "youtube music", "shorts", "meme", "trailer", "gameplay",
    "highlights", "vlog", "reaction", "funny", "official video", "lyrics",
    "music video", "lofi", "playlist",
)

BROWSER_FOCUS_KEYWORDS = (
    ".pdf", "pdf", "arxiv", "ieee", "springer", "scholar", "ebook", "textbook",
    "notebooklm", "google docs", "google sheets", "google slides", "overleaf",
    "notion", "obsidian", "anki", "notes", "github", "gitlab", "stackoverflow",
    "stack overflow", "mdn", "archwiki", "documentation", "api reference",
    "leetcode", "codeforces", "hackerrank", "geeksforgeeks", "w3schools",
    "freecodecamp", "wikipedia", "tutorial", "lecture", "course", "full course",
    "crash course", "explained", "how to ", "learn ", "lesson", "chapter",
    "one shot", "revision", "exam", "study", "syllabus", "assignment",
    "programming", "algorithm", "data structure", "cybersecurity", "networking",
    "operating system", "calculus", "linear algebra", "physics", "chemistry",
    "mathematics", "cs50", "nptel", "khan academy", "udemy", "coursera", "edx",
    "gate ", "3blue1brown", "computerphile", "fireship",
)

DEFAULT_CONFIG = {
    "backend": "url_bridge",  # "url_bridge" | "gemini" | "hybrid"
    "url_bridge_port": 47321,
    "gemini_api_key": "",
    "gemini_model": "gemini-flash-lite-latest",
    "vision_cooldown_sec": 25.0,
    "vision_settle_sec": 1.2,
    "privacy_exclude_keywords": [],
}

# Shared thread-safe state for URL bridge & async Gemini vision results
STATE_LOCK = threading.Lock()
BROWSER_TAB = {"url": "", "domain": "", "title": "", "incognito": False, "ts": 0.0}
VISION_CACHE = {"sig": "", "win_addr": "", "mode": "", "reason": "", "ts": 0.0, "retry_after": 0.0, "model": "", "inflight": False}


def norm_title(t):
    return re.sub(r"^\(\d+\+?\)\s*", "", (t or "").strip())[:60]


def load_config():
    cfg = dict(DEFAULT_CONFIG)
    if os.path.exists(CONFIG_PATH):
        try:
            with open(CONFIG_PATH, "r", encoding="utf-8") as f:
                user_cfg = json.load(f)
            if isinstance(user_cfg, dict):
                cfg.update(user_cfg)
        except Exception:
            pass
    # Allow env override for API key
    if not cfg.get("gemini_api_key") and os.environ.get("CAPOO_GEMINI_API_KEY"):
        cfg["gemini_api_key"] = os.environ["CAPOO_GEMINI_API_KEY"].strip()
    return cfg


def start_url_bridge_server(port):
    class TabHandler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            pass  # Silent

        def do_OPTIONS(self):
            self.send_response(204)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Access-Control-Allow-Methods", "POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
            self.end_headers()

        def do_POST(self):
            if self.path != "/tab":
                self.send_response(404)
                self.end_headers()
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(min(length, 4096)).decode("utf-8", errors="ignore")
                data = json.loads(raw)
                with STATE_LOCK:
                    BROWSER_TAB["incognito"] = bool(data.get("incognito", False))
                    if BROWSER_TAB["incognito"]:
                        BROWSER_TAB["url"] = ""
                        BROWSER_TAB["domain"] = ""
                        BROWSER_TAB["title"] = ""
                    else:
                        BROWSER_TAB["url"] = str(data.get("url", ""))[:300]
                        BROWSER_TAB["domain"] = str(data.get("domain", "")).lower()[:120]
                        BROWSER_TAB["title"] = str(data.get("title", ""))[:140]
                    BROWSER_TAB["ts"] = time.monotonic()
                self.send_response(200)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.end_headers()
                self.wfile.write(b"ok")
            except Exception:
                self.send_response(400)
                self.end_headers()

    try:
        srv = ThreadingHTTPServer(("127.0.0.1", int(port)), TabHandler)
        t = threading.Thread(target=srv.serve_forever, daemon=True)
        t.start()
        return srv
    except Exception:
        return None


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
    status_all = run_cmd(["playerctl", "-a", "status"], timeout=0.6)
    if not status_all:
        return False, ""
    lines = [ln.strip().lower() for ln in status_all.splitlines() if ln.strip()]
    if not any(ln == "playing" for ln in lines):
        return False, ""
    meta = run_cmd(["playerctl", "metadata", "--format", "{{artist}} - {{title}}"], timeout=0.6)
    return True, meta[:80]


def is_browser_class(cls):
    return cls in BROWSER_CLASSES or "chrome" in cls or "firefox" in cls or "brave" in cls


def is_privacy_sensitive(cls, title, tab_info, extra_keywords):
    if cls in PRIVACY_EXCLUDE_CLASSES or cls in TERMINAL_CLASSES:
        return True
    if tab_info and tab_info.get("incognito"):
        return True
    domain = (tab_info.get("domain") or "").lower() if tab_info else ""
    if domain and any(domain == d or domain.endswith("." + d) for d in PRIVACY_EXCLUDE_DOMAINS):
        return True
    hay = f"{title} {domain}".lower()
    if any(kw in hay for kw in PRIVACY_EXCLUDE_KEYWORDS):
        return True
    if extra_keywords and any(kw.lower() in hay for kw in extra_keywords if kw):
        return True
    return False


def capture_screen_in_memory():
    """Capture a 30% downscaled screenshot directly to memory (zero disk writes). Returns (bytes, mime_type, err)."""
    try:
        proc = subprocess.run(
            ["grim", "-t", "jpeg", "-q", "50", "-s", "0.3", "-"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=3.0, check=False
        )
        if proc.returncode == 0 and len(proc.stdout) >= 500:
            return proc.stdout, "image/jpeg", ""
    except FileNotFoundError:
        return None, "", "grim_not_installed"
    except Exception:
        pass

    # Fallback to PNG (always compiled into grim even if libjpeg wasn't)
    try:
        proc = subprocess.run(
            ["grim", "-t", "png", "-s", "0.3", "-"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=3.0, check=False
        )
        if proc.returncode == 0 and len(proc.stdout) >= 500:
            return proc.stdout, "image/png", ""
        return None, "", f"grim_rc_{proc.returncode}"
    except FileNotFoundError:
        return None, "", "grim_not_installed"
    except Exception as e:
        return None, "", f"grim_{type(e).__name__}"


def discover_live_flash_models(api_key):
    """Query /v1beta/models to discover the exact live Flash models available to this API key."""
    url = "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100"
    req = urllib.request.Request(url, method="GET", headers={"x-goog-api-key": api_key})
    try:
        with urllib.request.urlopen(req, timeout=6.0) as resp:
            data = json.loads(resp.read().decode("utf-8", errors="ignore"))
        models = data.get("models") or []
    except Exception:
        return []

    scored = []
    skip_words = ("embed", "imagen", "veo", "tts", "audio", "live", "aqa", "learnlm", "robotics", "computer-use", "image-generation")
    for m in models:
        methods = m.get("supportedGenerationMethods") or []
        if "generateContent" not in methods:
            continue
        raw_name = (m.get("name") or "").replace("models/", "").strip()
        low = raw_name.lower()
        if not low.startswith("gemini"):
            continue
        if any(sw in low for sw in skip_words):
            continue
        # Rank fastest/lightest vision-capable flash models first
        score = 50
        if "flash-lite" in low:
            score = 10
        elif "flash" in low:
            score = 20
        elif "pro" in low:
            score = 40
        if "latest" in low:
            score -= 3
        if "preview" in low or "exp" in low:
            score += 5
        scored.append((score, raw_name))

    scored.sort(key=lambda x: (x[0], x[1]))
    return [name for _, name in scored[:5]]


def run_gemini_vision_once(cfg):
    """Run a single in-memory Gemini Vision classification. Returns (mode, reason, model_used, err)."""
    api_key = (cfg.get("gemini_api_key") or "").strip()
    if not api_key:
        return "", "", "", "no_api_key"

    img_bytes, mime_type, cap_err = capture_screen_in_memory()
    if not img_bytes:
        return "", "", "", cap_err or "capture_failed"

    b64 = base64.b64encode(img_bytes).decode("ascii")
    prompt = (
        "Classify the user's current screen activity for a desktop pet. "
        "Reply ONLY with valid JSON: {\"mode\":\"focus\"|\"casual\"|\"gaming\",\"tag\":\"short_2word_tag\"}. "
        "Use \"focus\" if the user is studying, reading articles/PDFs/notes/equations/docs, coding, "
        "watching an educational lecture/tutorial, or doing study/work in an AI chat. "
        "Use \"casual\" if the user is casually chatting (including casual non-study AI chat), "
        "watching entertainment/memes/anime/music, browsing social media, or idle. "
        "Use \"gaming\" if playing a video game."
    )

    with STATE_LOCK:
        cached_model = VISION_CACHE.get("model", "")

    cfg_model = (cfg.get("gemini_model") or "auto").strip()
    candidates = []
    if cached_model:
        candidates.append(cached_model)
    if cfg_model and cfg_model != "auto" and cfg_model not in candidates:
        candidates.append(cfg_model)
    for alias in ("gemini-flash-lite-latest", "gemini-flash-latest"):
        if alias not in candidates:
            candidates.append(alias)

    discovered = False
    last_err = "unknown"
    idx = 0
    while idx < len(candidates):
        model = candidates[idx]
        idx += 1

        gen_cfg = {
            "temperature": 0.0,
            "maxOutputTokens": 96,
            "responseMimeType": "application/json",
        }
        if "2.5" in model or "3" in model:
            gen_cfg["thinkingConfig"] = {"thinkingBudget": 0}

        body = json.dumps({
            "contents": [{
                "parts": [
                    {"text": prompt},
                    {"inline_data": {"mime_type": mime_type, "data": b64}},
                ]
            }],
            "generationConfig": gen_cfg,
        }).encode("utf-8")

        url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
        req = urllib.request.Request(
            url, data=body, method="POST",
            headers={
                "Content-Type": "application/json",
                "x-goog-api-key": api_key,
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=8.0) as resp:
                payload = json.loads(resp.read().decode("utf-8", errors="ignore"))
            text = payload["candidates"][0]["content"]["parts"][0]["text"].strip()
            if text.startswith("```"):
                text = text.strip("`").lstrip("json").strip()
            parsed = json.loads(text)
            mode = str(parsed.get("mode", "")).strip().lower()
            tag = str(parsed.get("tag", "vision")).strip().lower().replace(" ", "_")[:24]
            if mode in ("focus", "casual", "gaming"):
                with STATE_LOCK:
                    VISION_CACHE["model"] = model
                return mode, f"vision:{tag}", model, ""
            last_err = "invalid_mode"
        except urllib.error.HTTPError as he:
            last_err = f"http_{he.code}"
            if he.code in (400, 404):
                # If thinkingConfig caused a 400 on a non-thinking model, retry once without thinkingConfig
                if he.code == 400 and "thinkingConfig" in gen_cfg:
                    try:
                        gen_cfg.pop("thinkingConfig", None)
                        body2 = json.dumps({
                            "contents": [{
                                "parts": [
                                    {"text": prompt},
                                    {"inline_data": {"mime_type": mime_type, "data": b64}},
                                ]
                            }],
                            "generationConfig": gen_cfg,
                        }).encode("utf-8")
                        req2 = urllib.request.Request(
                            url, data=body2, method="POST",
                            headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
                        )
                        with urllib.request.urlopen(req2, timeout=8.0) as resp2:
                            payload2 = json.loads(resp2.read().decode("utf-8", errors="ignore"))
                        text2 = payload2["candidates"][0]["content"]["parts"][0]["text"].strip()
                        if text2.startswith("```"):
                            text2 = text2.strip("`").lstrip("json").strip()
                        parsed2 = json.loads(text2)
                        mode2 = str(parsed2.get("mode", "")).strip().lower()
                        tag2 = str(parsed2.get("tag", "vision")).strip().lower().replace(" ", "_")[:24]
                        if mode2 in ("focus", "casual", "gaming"):
                            with STATE_LOCK:
                                VISION_CACHE["model"] = model
                            return mode2, f"vision:{tag2}", model, ""
                    except Exception:
                        pass
                # Auto-discover live available models from /v1beta/models once!
                if not discovered:
                    discovered = True
                    for dm in discover_live_flash_models(api_key):
                        if dm not in candidates:
                            candidates.append(dm)
                continue
            break
        except Exception as e:
            last_err = type(e).__name__
            break

    return "", "", "", last_err


def query_gemini_vision_async(cfg, sig, win_addr):
    """Background worker wrapper with strict error backoff so quota is never spammed."""
    try:
        mode, reason, model_used, err = run_gemini_vision_once(cfg)
        now = time.monotonic()
        with STATE_LOCK:
            VISION_CACHE["sig"] = sig
            VISION_CACHE["win_addr"] = win_addr
            VISION_CACHE["ts"] = now
            if mode:
                VISION_CACHE["mode"] = mode
                VISION_CACHE["reason"] = reason
                VISION_CACHE["retry_after"] = 0.0
            elif err:
                VISION_CACHE["mode"] = ""
                VISION_CACHE["reason"] = f"vision_err:{err}"
                # Back off for 120s on any API error so we NEVER spam requests!
                VISION_CACHE["retry_after"] = now + 120.0
    finally:
        with STATE_LOCK:
            VISION_CACHE["inflight"] = False


def classify_activity(active_win, cfg, tab_info=None, dwell_sec=0.0):
    """
    Returns (mode, reason, needs_vision: bool).
    `needs_vision` is True ONLY for ambiguous non-private windows when Gemini Vision is enabled.
    """
    if not active_win or not active_win.get("address"):
        return "casual", "desktop", False

    cls = (active_win.get("class") or active_win.get("initialClass") or "").strip().lower()
    title = (active_win.get("title") or "").strip().lower()
    fullscreen = int(active_win.get("fullscreen", 0) or 0)
    backend = cfg.get("backend", "url_bridge")
    vision_enabled = backend in ("gemini", "hybrid") and bool(cfg.get("gemini_api_key"))

    # 1. Explicit gaming classes/prefixes (instant, never screenshotted)
    if cls in GAMING_CLASSES or any(cls.startswith(p) for p in GAMING_CLASS_PREFIXES):
        return "gaming", f"game:{cls}", False

    # 2. PDF readers (instant)
    if cls in PDF_CLASSES:
        return "focus", "pdf", False

    # 3. IDEs / editors / office / notes (instant)
    if cls in FOCUS_CLASSES or cls.startswith("jetbrains-") or cls.startswith("libreoffice"):
        return "focus", f"work:{cls}", False

    # 4. Terminals (instant Focus, never screenshotted for privacy)
    if cls in TERMINAL_CLASSES:
        return "focus", "terminal", False

    # 5. Video players
    if cls in VIDEO_PLAYER_CLASSES:
        if any(kw in title for kw in BROWSER_FOCUS_KEYWORDS):
            return "focus", "edu_video", False
        if fullscreen >= 1:
            return "gaming", "video_fullscreen", False
        return "casual", "video", vision_enabled

    # 6. Browsers (use URL bridge when fresh, plus Gemini Vision for ambiguous AI/YouTube/web tabs!)
    if is_browser_class(cls):
        private_now = is_privacy_sensitive(cls, title, tab_info, cfg.get("privacy_exclude_keywords"))
        domain = (tab_info.get("domain") or "").lower() if (tab_info and not tab_info.get("incognito")) else ""
        raw_url = (tab_info.get("url") or "").lower() if (tab_info and not tab_info.get("incognito")) else ""

        # Exact PDF URL in browser
        if raw_url.endswith(".pdf") or ".pdf?" in raw_url or ".pdf#" in raw_url:
            return "focus", "url:pdf", False

        # Exact known Focus domains (GitHub, Docs, NotebookLM, ArXiv, LeetCode, Wiki, etc.)
        if domain and any(domain == d or domain.endswith("." + d) for d in FOCUS_DOMAINS):
            return "focus", f"url:{domain}", False

        # Exact known Casual domains (Telegram, Discord, Reddit, Netflix, Anime, Spotify, etc.)
        if domain and any(domain == d or domain.endswith("." + d) for d in CASUAL_DOMAINS):
            if fullscreen >= 1:
                return "gaming", "browser_fullscreen", False
            return "casual", f"url:{domain}", False

        # Ambiguous domains (Gemini / ChatGPT / Claude / YouTube):
        # If Gemini Vision is enabled and NOT privacy-excluded -> let Vision read the actual context!
        if domain and any(domain == d or domain.endswith("." + d) for d in AMBIGUOUS_DOMAINS):
            if vision_enabled and not private_now:
                return "casual", f"ambiguous:{domain}", True
            # Local-only fallback when no Vision API key
            if "youtube" in domain:
                if any(kw in title for kw in BROWSER_FOCUS_KEYWORDS):
                    return "focus", "edu_video", False
                return "casual", "url:youtube.com", False
            # AI chats in local-only mode: default to Focus if study keywords or sustained dwell
            if any(kw in title for kw in BROWSER_FOCUS_KEYWORDS) or dwell_sec >= 45.0:
                return "focus", f"url:{domain}", False
            return "casual", f"url:{domain}", False

        # Fallback title-based classification when URL bridge isn't installed or domain is generic
        if any(kw in title for kw in BROWSER_CASUAL_KEYWORDS):
            if fullscreen >= 1:
                return "gaming", "browser_fullscreen", False
            return "casual", "browser_casual", False

        if any(kw in title for kw in BROWSER_FOCUS_KEYWORDS):
            if "youtube" in title:
                return "focus", "edu_video", False
            return "focus", "browser_work", False

        if fullscreen >= 1:
            return "gaming", "browser_fullscreen", False

        # Generic web page / unknown AI chat title -> ideal candidate for Vision if enabled!
        if vision_enabled and not private_now:
            return ("focus" if dwell_sec >= 45.0 else "casual"), "browser_ambiguous", True

        if dwell_sec >= 45.0 and "youtube" not in title:
            return "focus", "browser_reading", False
        return "casual", "browser", False

    # 7. Any other unknown fullscreen app -> gaming
    if fullscreen >= 1:
        return "gaming", f"fullscreen:{cls or 'app'}", False

    return "casual", cls or "casual", False


def build_snapshot(cfg, music_playing, music_title, dwell_sec=0.0):
    monitors = hypr_json("monitors") or []
    active_mon = next((m for m in monitors if m.get("focused")), monitors[0] if monitors else None)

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
        if c.get("workspace", {}).get("id", -1) != active_ws:
            continue
        at = c.get("at") or [0, 0]
        sz = c.get("size") or [0, 0]
        if sz[0] < 40 or sz[1] < 40:
            continue
        lx, ly, lw, lh = int(at[0]) - mon_x, int(at[1]) - mon_y, int(sz[0]), int(sz[1])
        if lx + lw <= 0 or ly + lh <= 0 or lx >= mon_w or ly >= mon_h:
            continue
        visible_windows.append({
            "address": c.get("address", ""),
            "class": c.get("class", ""),
            "title": (c.get("title", "") or "")[:60],
            "x": lx, "y": ly, "w": lw, "h": lh,
            "floating": bool(c.get("floating", False)),
            "fullscreen": int(c.get("fullscreen", 0) or 0),
            "focused": c.get("address", "") == active_win.get("address", ""),
        })

    with STATE_LOCK:
        tab_copy = dict(BROWSER_TAB) if (time.monotonic() - BROWSER_TAB["ts"] < 600.0) else None
        v_cache = dict(VISION_CACHE)

    mode, reason, needs_vision = classify_activity(active_win, cfg, tab_info=tab_copy, dwell_sec=dwell_sec)

    # Apply cached Gemini Vision decision if valid for the current window/tab signature
    win_addr = active_win.get("address", "")
    sig = f"{win_addr}|{norm_title(active_win.get('title', ''))}|{tab_copy.get('domain','') if tab_copy else ''}"
    now = time.monotonic()
    cooldown = min(30.0, float(cfg.get("vision_cooldown_sec", 25.0)))
    settle = min(1.5, float(cfg.get("vision_settle_sec", 1.2)))

    if needs_vision:
        same_sig_fresh = (v_cache["sig"] == sig and (now - v_cache["ts"] < cooldown * 3.0))
        same_win_inflight = (v_cache["win_addr"] == win_addr and v_cache["mode"] and (now - v_cache["ts"] < 15.0))
        if same_sig_fresh:
            if v_cache["mode"]:
                mode = v_cache["mode"]
                reason = v_cache["reason"]
            elif v_cache["reason"].startswith("vision_err:"):
                reason = v_cache["reason"]
        elif same_win_inflight:
            # Keep previous classification steady for a moment while new tab check completes
            mode = v_cache["mode"]
            reason = v_cache["reason"]

        should_query = (
            dwell_sec >= settle
            and not v_cache["inflight"]
            and now >= v_cache.get("retry_after", 0.0)
            and (v_cache["sig"] != sig or (now - v_cache["ts"] >= cooldown))
        )
        if should_query:
            with STATE_LOCK:
                VISION_CACHE["inflight"] = True
            threading.Thread(target=query_gemini_vision_async, args=(cfg, sig, win_addr), daemon=True).start()

    return {
        "mode": mode,
        "reason": reason,
        "backend": cfg.get("backend", "url_bridge"),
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
    for path in (
        os.path.join(xdg, "hypr", sig, ".socket2.sock"),
        os.path.join("/tmp", "hypr", sig, ".socket2.sock"),
    ):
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
    cfg = load_config()
    if cfg.get("backend", "url_bridge") in ("url_bridge", "hybrid"):
        start_url_bridge_server(cfg.get("url_bridge_port", 47321))

    sock = connect_hypr_socket2()
    music_playing, music_title = get_music_state()
    last_poll = time.monotonic()
    last_emit = 0.0
    last_tab_ts = 0.0
    last_vision_ts = 0.0
    pending_update = True
    buf = ""

    last_win_sig = ""
    win_dwell_start = time.monotonic()

    while True:
        now = time.monotonic()

        # Check for fresh Browser URL Bridge or Gemini Vision updates immediately
        with STATE_LOCK:
            cur_tab_ts = BROWSER_TAB["ts"]
            cur_vision_ts = VISION_CACHE["ts"]
        if cur_tab_ts > last_tab_ts:
            last_tab_ts = cur_tab_ts
            pending_update = True
        if cur_vision_ts > last_vision_ts:
            last_vision_ts = cur_vision_ts
            pending_update = True

        # Fast 0.6s tick for prompt Vision settle trigger; MPRIS polled every ~2.0s
        if now - last_poll >= 0.6:
            if int(now / 2.0) != int(last_poll / 2.0):
                new_playing, new_title = get_music_state()
                if new_playing != music_playing or new_title != music_title:
                    music_playing, music_title = new_playing, new_title
            pending_update = True
            last_poll = now

        if pending_update and (now - last_emit >= 0.06):
            aw = hypr_json("activewindow") or {}
            with STATE_LOCK:
                dom = BROWSER_TAB["domain"] if (now - BROWSER_TAB["ts"] < 600.0) else ""
            sig = f"{aw.get('address','')}|{norm_title(aw.get('title',''))}|{dom}"
            if sig != last_win_sig:
                last_win_sig = sig
                win_dwell_start = now

            snap = build_snapshot(cfg, music_playing, music_title, dwell_sec=(now - win_dwell_start))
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
            time.sleep(0.6)
            sock = connect_hypr_socket2()
            pending_update = True


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--test-vision":
        cfg = load_config()
        m, r, model_used, err = run_gemini_vision_once(cfg)
        print(json.dumps({"backend": cfg.get("backend"), "model": model_used or cfg.get("gemini_model"), "mode": m, "reason": r, "error": err}))
        sys.exit(0 if not err else 1)
    try:
        main()
    except KeyboardInterrupt:
        pass
