<p align="center">
  <img src="assets/banner.png" alt="Capoo Pet Banner" width="100%" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Hyprland-Wayland-56CCF2?style=flat-square&logo=hyprland&logoColor=white" alt="Hyprland" />
  <img src="https://img.shields.io/badge/Quickshell-QML-8E9AEF?style=flat-square&logo=qt&logoColor=white" alt="Quickshell" />
  <img src="https://img.shields.io/badge/Arch_Linux-Supported-1793D1?style=flat-square&logo=archlinux&logoColor=white" alt="Arch Linux" />
  <img src="https://img.shields.io/badge/License-MIT-A3BE8C?style=flat-square" alt="MIT License" />
</p>

A lightweight, zero-UI **Bugcat Capoo** desktop companion for **Hyprland** and **Quickshell**. Capoo roams your desktop, climbs window borders, spring-jumps onto title bars, dances to your music, and quietly tucks into the corner when you're studying, coding, or gaming.

## Quick Install

```bash
curl -fsSL https://raw.githubusercontent.com/tiraq-official/capoo-pet/main/install.sh | bash
```

Start Capoo right away, and optionally autostart him in `~/.config/hypr/hyprland.conf`:

```ini
exec-once = ~/.local/bin/capoo-pet
```

## Features

- **Zero On-Screen UI** — Drag, toss, or poke Capoo directly with your mouse; control everything else via CLI.
- **Window Physics** — Climbs vertical window borders, spring-jumps onto window tops, tumbles with dizzy recovery on hard falls, and never blocks your screen.
- **Context-Aware Modes** — Automatically switches between **Casual**, **Focus** (quiet study/sleep in the corner), and **Gaming** (100% click-through) using Hyprland IPC plus your choice of a local **Browser URL Bridge**, **Gemini Vision API** (in-memory only, strict privacy blocklist), or **Hybrid**.
- **Music Reactive** — Dances and vibes to active MPRIS playback (`playerctl`) in Casual mode, or gently bobs along in Focus mode.

## CLI Commands

| Command | Action |
| :--- | :--- |
| `capoo-pet` | Launch Capoo in the background |
| `capoo-pet stop` / `restart` | Stop or restart the overlay |
| `capoo-pet toggle` | Show or hide Capoo |
| `capoo-pet mode <auto\|casual\|focus\|gaming>` | Override or restore automatic mode |
| `capoo-pet size <tiny\|small\|medium\|large\|px>` | Resize Capoo (default `small` / `92px`) |
| `capoo-pet status` | Print live mode, surface, and animation JSON |
| `capoo-pet test-vision` | Run a one-shot Gemini Vision check |

## Requirements

- **Required:** `hyprland`, `quickshell`, `python3`, `git`
- **Optional:** `playerctl` (music detection), `grim` (only if using Gemini Vision)

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/tiraq-official/capoo-pet/main/uninstall.sh | bash
```

## Credits & Disclaimer

**Bugcat Capoo (貓貓蟲咖波)** is the original character and intellectual property of **Yara (亞拉)**. None of the character designs, drawings, or sprite artwork included in this repository are my own creation; all rights to the Capoo character and artwork belong strictly to their original creator and respective copyright holders.

This is an unofficial, non-commercial fan project created purely for personal desktop customization. The source code in this repository is licensed under the [MIT License](LICENSE), which applies solely to the code and does not extend to third-party character artwork.
