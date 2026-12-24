# Capoo Pet

A zero-UI, context-aware **Bugcat Capoo** desktop companion for **Quickshell** and **Hyprland** on Arch Linux.

Capoo watches your live Hyprland workspace and MPRIS audio stream to adapt automatically—climbing window borders and causing mischief when you're chilling, dancing when music is playing, tucking politely into a corner when you're coding or reading PDFs, and going 100% click-through during fullscreen games.

## Features

- **Zero On-Screen UI**: No floating panels, buttons, or menus—just drag, toss, or poke Capoo directly (with a minimal CLI for overrides).
- **Real-Time Context Engine** (`src/scripts/context_daemon.py`): Connects directly to Hyprland's IPC `socket2` (event-driven, near-zero CPU) + `playerctl` for MPRIS music detection.
  - **Casual / Mischief Mode** *(desktop, browsing, chat, YouTube)*: Roams the floor, climbs vertical window borders, walks along window top edges, tumbles, snacks, and triggers mischief animations.
  - **Music Layer** *(any MPRIS player playing)*: Energetic dancing and DJ vibing in Casual mode; quiet head-bobbing in the corner during Focus mode.
  - **Focus / Work Mode** *(PDF readers, browser PDF/Docs tabs, VSCodium, Helix, terminals, Obsidian, LibreOffice)*: Automatically retreats to the bottom-right corner with quiet study, sleep, and occasional edge-peek loops.
  - **Gaming Mode** *(Steam, Gamescope, Wine/Proton, fullscreen games/video)*: Switches to **100% click-through** (`0x0` input mask), scales down slightly, and cheers quietly from the corner.
- **Hyprland Window Border Physics** (`src/PetPhysics.qml`):
  - Climbs left and right vertical borders of visible windows and hops onto their top edges.
  - Loses grip and tumbles down with gravity if you close, minimize, or yank away the window he's clinging to.
  - Drag and toss Capoo onto any window border or top edge.
- **36 Cleaned Transparent Capoo GIFs**: All 33 uploaded GIFs stripped of white backgrounds and optimized, plus custom-matched `climb.gif`, `grab.gif`, and `fall.gif`.

## Installation

### Requirements
- **Hyprland** (`hyprctl` + IPC socket2)
- **Quickshell** (`qs`)
- **Python 3** (stdlib only, no pip packages required)
- **playerctl** *(optional, for music detection)*: `sudo pacman -S playerctl`

### Install
```bash
chmod +x install.sh uninstall.sh
./install.sh
```

Launch immediately:
```bash
~/.local/bin/capoo-pet
```

### Autostart (Hyprland)
Add to your `hyprland.conf`:
```ini
exec-once = /home/saptak/.local/bin/capoo-pet
```

## CLI Controls (via Quickshell IPC)
```bash
capoo-pet toggle            # Show / hide Capoo
capoo-pet status            # Print live mode, activity reason, music, and surface
capoo-pet mode auto         # Return to automatic context detection
capoo-pet mode casual       # Force Casual / Mischief mode
capoo-pet mode focus        # Force Focus / Polite mode
capoo-pet mode gaming       # Force Gaming (click-through) mode
capoo-pet size small        # tiny (76px) | small (92px, default) | medium (116px) | large (144px) | custom px
capoo-pet stop              # Stop background process
```

## Customizing Activity Rules
Edit the app/keyword lists at the top of `src/scripts/context_daemon.py` (`PDF_CLASSES`, `FOCUS_CLASSES`, `BROWSER_FOCUS_KEYWORDS`, `GAMING_CLASSES`) and restart `capoo-pet` to tailor how your apps are classified.
