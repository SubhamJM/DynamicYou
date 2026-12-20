# Dynamic You

A Hyprland desktop built around a Quickshell bar. Open the bar for quick settings, music, reminders, downloads and system controls. Pin widgets to the desktop, follow a song with synced lyrics, or copy text from a screen region.

[Install](#install) · [Update](#update) · [First login](#first-login) · [Modules](#modules) · [Shortcuts](#shortcuts) · [Recovery](#recovery)

## Install

**Target platform** — Arch Linux with a working Wayland graphics driver. The configuration uses Hyprland's Lua API and Quickshell's NetworkManager integration. The reference versions are Hyprland 0.57.2 and Quickshell 0.3.2. Hardware features depend on the laptop and its drivers.

Run as your desktop user. On an existing desktop, review the preview carefully. The installer replaces matching configuration files in Hyprland, Quickshell, Kitty, GTK, Neovim and other included apps. It backs them up first. Eject an active Tapes profile before installing or restoring.

```bash
git clone --depth 1 --branch extras https://github.com/SubhamJM/DynamicYou.git
cd DynamicYou
./install.sh --dry-run --deps
./install.sh --deps
```

The preview needs Python 3. On Arch, the interactive dependency installer can bootstrap Python with sudo. It checks packages, asks which apps should follow the theme, validates the staged Hyprland configuration when Hyprland is installed, then deploys the files and sets the default `ii-pixel` SDDM theme (via [sddm/install.sh](sddm/install.sh)). The built-in Quickshell lockscreen (`irislock`) is the default (`Super + L`), with `hyprlock` as fallback. Select **Hyprland** at the next login.

| If you want to… | Run |
| --- | --- |
| Preview a configuration-only install | `./install.sh --dry-run` |
| Install with dependencies already available | `./install.sh` |
| Install configs without app color integrations | `./install.sh --apps none` |
| Apply colors to selected apps | `./install.sh --apps kitty,gtk,starship` |
| Explicitly choose the browser shortcut | `./install.sh --browser zen` or `--browser helium` |
| Match a larger shell on a 1× display | `./install.sh --shell-scale 1.20` |
| Review all options | `./install.sh --help` |

**App colors** only controls theme integrations. Zen Browser theming has been removed and browser profiles are never modified; `--browser` only sets the **Super + B** shortcut. The configuration files listed in the preview are still installed. The installer updates the previous unmodified Dynamic You Zsh config. It keeps custom Zsh startup files, monitor rules, nonconflicting files, `shell-scale`, and wallpaper libraries. Kitty starts Zsh without changing the account login shell.

**Dependencies** are installed automatically on Arch Linux when required tools are missing (pass `--no-deps` for config-only mode). The installer prompts for your `sudo` password once upfront, installs repo packages via `pacman`, automatically bootstraps `yay-bin` from the AUR if neither `paru` nor `yay` is installed, installs `skwd-deck-bin` and `skwd-paper-bin`, builds `hyprglass`, builds `snip-native`, and enables `skwd-walld.service`. On other distributions, supply compatible packages yourself before using `--no-deps`. See the [package list](scripts/install.py) for the complete set.

**Wallpaper backend** — Dynamic You uses Skwd Deck and Paper v2 for images and video. The user service is **`skwd-walld.service`** (with a `d`, not `skwd-wall.service`). `--deps` installs `skwd-deck-bin` and `skwd-paper-bin` (bootstrapping `yay-bin` if needed), runs `systemctl --user daemon-reload`, and enables/starts `skwd-walld.service` automatically. The picker also starts the service on demand. New installations leave theme colors and indexing to Dynamic You. On recent Intel laptops, install `intel-media-driver` for VAAPI video decoding.

**Liquid glass (HyprGlass)** — Dynamic refractive blur on the dock and bar uses [hyprnux/hyprglass](https://github.com/hyprnux/hyprglass) loaded from `~/.local/lib/hyprglass/hyprglass.so`. `--deps` clones and builds the matching `hyprland-X.Y` branch automatically (and `--update --deps` rebuilds it after Hyprland upgrades). Without the plugin, the shell falls back to standard compositor blur. For a config-only install, clone the branch matching your Hyprland version, run `make`, and copy `hyprglass.so` to `~/.local/lib/hyprglass/hyprglass.so`.

**Storage** — A new wallpaper library uses about 21 MiB (one sample wallpaper per theme). The local RapidOCR runtime installed by `--deps` needs roughly 411 MB and downloads pinned wheels from PyPI. OCR runs during scans. Tesseract provides an English fallback.

## Update

Run updates from inside your cloned `DynamicYou` checkout as your desktop user (without `sudo`). Every update backs up your existing configs first, preserves your preferences, and reloads Hyprland and Quickshell automatically when run inside a Hyprland session.

Preview incoming commits and config changes without writing anything, then update and reload the live session:

```bash
cd DynamicYou
./install.sh --update --dry-run
./install.sh --update
```

| If you want to… | Run |
| --- | --- |
| Update configs and reload automatically | `./install.sh --update` |
| Update and install/rebuild dependencies (`hyprglass`, `snip-native`, RapidOCR; recommended after Hyprland or Qt upgrades) | `./install.sh --update --deps` |
| Unattended update including services (`NetworkManager`, `BlueZ`, `skwd-walld`) | `./install.sh --update --deps --enable-services --yes` |
| Redeploy your current checkout without running `git pull` | `./install.sh --update --no-pull` |
| Preview incoming commits and file changes only | `./install.sh --update --dry-run` |

If you prefer to update manually:

```bash
cd DynamicYou
git pull --ff-only
./install.sh --dry-run
./install.sh
hyprctl reload
~/.config/quickshell/reload.sh --restart
```

**What stays untouched on update:** `monitors.lua`, `shell-scale`, `lucidprefs/prefs.json` (including wallpaper picker style, Skwd transition settings and glass options), `lucidprefs/widgets.json`, `skwd-wall-v2/config.json`, custom `.zshrc` files, saved app color choices, and `~/Pictures/Wallpapers`. If your checkout has uncommitted edits to tracked files, `--update` stops before pulling—commit or stash them first, or pass `--no-pull`.

## First login

Press **Super + U** to open the control center.

| Feature | Setup |
| --- | --- |
| Hotspot | Click **Hotspot** to review the name, password and 2.4 GHz option. Choose **Start hotspot** when ready. Right-click the tile to toggle directly. Sharing requires NetworkManager, dnsmasq and a Wi-Fi adapter with access point support. Starting it can disconnect Wi-Fi on single-radio devices. |
| Weather | The shell estimates your city from your public IP using ipapi.co or ipwho.is, then requests an Open-Meteo forecast. A VPN may place you in another city. In Date & Time, disable **Auto-detect location** to enter a city manually. Automatic system time-zone changes are off by default. |
| Displays | New setups use each display's preferred mode and automatic placement. Adjust scaling in `~/.config/hypr/modules/monitors.lua`. The shell defaults to 1.00. See [Display scaling](#display-scaling). |
| Battery | Charge limits require a supported kernel interface. The dependency installer skips the limit service on unsupported hardware. |
| Networking | The installer offers NetworkManager and BlueZ when inactive. It checks for competing network managers. For unattended service setup, use `--deps --enable-services`. |

### Display scaling

Leave `DYNAMIC_YOU_SCALE` at **1.00** to follow Hyprland on each monitor. [Qt multiplies the display scale by the application scale](https://doc.qt.io/qt-6/highdpi.html#qt-scale-factor). Setting both to 1.50 gives 2.25×, which can make panels too large.

| Hyprland monitor scale | Recommended shell multiplier | Effective scale | Multiplier for roughly the old 1.20× size |
| --- | --- | --- | --- |
| 1.00 | 1.00 | 1.00× | 1.20 |
| 1.25 | 1.00 | 1.25× | 0.96 |
| 1.50 | 1.00 | 1.50× | 0.80 |
| 1.75 | 1.00 | 1.75× | 0.69 |
| 2.00 | 1.00 | 2.00× | 0.60 |

The last column approximates the old size on a **1×** display. To restore the previous behavior at any monitor scale, use 1.20. With mixed-DPI monitors, keep the multiplier at 1.00 and adjust each output in Hyprland.

Check the active monitor scale with `hyprctl monitors`. To try a 10% larger shell for this session, run

```bash
DYNAMIC_YOU_SCALE=1.10 ~/.config/quickshell/reload.sh --restart
```

For a persistent **per-user** override, save a multiplier outside the managed shell files. For example, on a 1× laptop display you can use 1.20 for a larger bar and panels.

```bash
mkdir -p ~/.config/dynamic-you
echo 1.20 > ~/.config/dynamic-you/shell-scale
~/.config/quickshell/reload.sh --restart
```

Use `1.00` in that file to reset. If you use `XDG_CONFIG_HOME`, put the file under that directory instead. The environment variable takes priority over the file. A QML reload keeps the running process's scale.

### Zsh history

Type a prefix and use ↑ or ↓ to browse matching commands. The cursor moves to the end so you can edit the result. New terminals share `~/.zsh_history`. Commands starting with a space are excluded. Open a fresh terminal after updating. If you customized `.zshrc`, compare its key bindings with [the shipped Zsh config](zsh/zshrc).

### Themes and wallpapers

Choose **Abyss**, **Afterglow**, **Crimson**, **Frost**, **Solstice** or **Verdant** with **Super + T**. Open **Super + W** to browse wallpapers. Use the arrow keys to move and **Tab** or **Shift + Tab** to cycle shades. Wallpaper changes keep the selected palette.

Add images or videos to `~/Pictures/Wallpapers`. MP4, WebM, MKV, MOV and M4V wallpapers use FFmpeg and Qt Multimedia. Selecting an image stops video playback.

## Modules

Dynamic You organizes its shell panels as notch modules (mode names in `quickshell/shell.qml`) alongside overlays and desktop widgets.

### Core & navigation

| Mode | Module | What it provides | Default trigger |
| --- | --- | --- | --- |
| `launcher` | App Launcher (`Launcher.qml`) | App search, shell commands (`>`), calculator (`=`), web search (`?`), right-click pin to dock | `Super + Space` |
| `utility` | Control Center (`UtilityModule.qml`) | Wi-Fi, Bluetooth, audio output, screen record, volume/mic/brightness sliders, Caffeine, DND, quick tools | `Super + U` |
| `hover` | Workspace Overview (`MainDash.qml`) | Workspace pager and live preview | `Super + Ctrl + O` or 4-finger swipe |
| `cheatsheet` | Keybinds Guide (`KeybindsModule.qml`) | In-shell shortcut reference | `Super + /` |
| `activities` | Activity Panel (`ActivityPanel.qml`) | Live transfers, downloads, timers and active tasks | Bar indicator |
| `taskmanager` | Task Manager (`TaskManagerModule.qml`) | Live processes and CPU/RAM/GPU/network monitors | `Super + Shift + T` |
| `battery` | Battery (`BatteryModule.qml`) | Charge status, health, power activity and power profiles | Bar battery pill |
| `powermenu` | Power Menu (`PowerMenu.qml`) | Lock, sleep, reboot, shutdown and log out | `Super + P` |

### Connectivity & devices

| Mode | Module | What it provides | Default trigger |
| --- | --- | --- | --- |
| `wifi` | Wi-Fi (`WifiModule.qml`) | Scan, connect, saved networks, forget and auto-connect | Control Center |
| `bluetooth` | Bluetooth (`BluetoothModule.qml`) | Adapter toggle, pair, connect, auto-reconnect, wake, block and rename | Control Center |
| `hotspot` | Hotspot (`HotspotModule.qml`) | Wi-Fi AP sharing with SSID, password and 2.4 GHz option | Control Center |
| `deviceHub` | Device Hub (`DeviceHub.qml`) | Connected USB and external devices | `Super + Shift + D` |

### Media, time & productivity

| Mode | Module | What it provides | Default trigger |
| --- | --- | --- | --- |
| `music` | Music (`MusicModule.qml`) | MPRIS player, synced lyrics, album art, visualizer and queue | `Super + Shift + M` |
| `calendar` | Date & Time (`CalendarModule.qml`) | Calendar, clock, weather, alarms, timers and Pomodoro | Bar clock |
| `notifications` | Notifications (`NotificationModule.qml`) | Notification history, inline actions, DND toggle and clear | `Super + N` |
| `clipboard` | Clipboard (`ClipboardModule.qml`) | Text, syntax-highlighted code and full-preview image history | `Super + V` |
| `shelf` | File Shelf (`FileShelf.qml`) | Drag-and-drop temporary file staging tray | `Super + Shift + V` |
| `notes` | Notes (`NotesModule.qml`) | Persistent quick scratchpad | `Super + Shift + N` |
| `anime` | Anime Tracker (`AnimeTracker.qml`) | Watchlist and episode schedule | Control Center |

### Capture, text & translation

| Mode | Module | What it provides | Default trigger |
| --- | --- | --- | --- |
| `snip` | Screenshot Studio | Select, annotate, redact, copy or save from the top bar | `Print` or `Super + Shift + S` |
| `recorder` | Screen Recorder (`RecorderModule.qml`) | Screen/region recording controls and recordings folder shortcut | Control Center |
| `translate` | Translate (`TranslateModule.qml`) | Highlight and clipboard translation | Control Center / IPC |
| `imageText` | Extract Text (`ImageTextModule.qml`) | Screen region and clipboard OCR (RapidOCR with Tesseract fallback) | Control Center |

#### Keyboard screenshots

Press **Print**, use **Tab** or **Shift + Tab** to choose a window, then press **Enter** to copy or **Shift + Enter** to save a PNG and copy it. Press **?** or **F1** for shortcuts in the top bar.

| Action | Keys |
| --- | --- |
| Select the full screen or return to area selection | `F` or `R` |
| Move the crop or drawing cursor | Arrow keys for 1 pixel, hold `Shift` for 20 |
| Resize from the right or bottom edge | `Ctrl + arrows` |
| Resize from the left or top edge | `Alt + arrows` |
| Select, pen, highlighter, line, arrow | `M`, `P`, `H`, `L`, `D` |
| Rectangle, ellipse, text, numbered pin, pixelate, blur | `E`, `O`, `T`, `N`, `X`, `B` |
| Draw or place a mark | `Space` to start, arrows to draw, `Space` to finish. For text, type and press `Enter` to commit. |
| Color, size and fill | `1–4` for presets, `W` for the wheel, `+` or `-` for size or strength, `G` for shape fill or text background |
| Undo, redo, cancel | `Ctrl + Z`, `Ctrl + Shift + Z`, `Esc` |

The dependency installer builds [Caelestia’s annotation engine](quickshell/scripts/snip-native/README.md) in the user cache. For a configuration-only install or after a Qt upgrade, run `bash ~/.config/quickshell/scripts/snip-native/build.sh` with Qt 6 development files, a C++20 compiler and pkg-config installed, then reload the shell. The QML editor remains available without the plugin.

With the native engine, press **M** and click a mark to select it. Drag to move, double-click text to edit, or use **Delete**, **Ctrl + D** to duplicate and **Ctrl + C/V** to copy and paste a mark. **Esc** deselects. **Enter** copies the whole crop.

### Appearance & wallpapers

| Mode | Module | What it provides | Default trigger |
| --- | --- | --- | --- |
| `theme` | Theme Selector (`ThemeSelector.qml`) | 6 presets (`Abyss`, `Afterglow`, `Crimson`, `Frost`, `Solstice`, `Verdant`) and shades | `Super + T` |
| `wallpaper` | Wallpaper Picker (`WallpaperSelector.qml` / `RadialFanWallpaperPicker.qml`) | Local images and videos from `~/Pictures/Wallpapers` in **Carousel** or **Radial fan** style (switch in Quick Settings → Wallpaper or toolbar) | `Super + W` |
| `wallsort` | Wallpaper Sorter (`WallpaperSorterModule.qml`) | Scan and organize wallpapers into theme-color folders | Wallpaper Picker |
| `lockscreen` | Lockscreen Wallpaper (`ThemeWallpaperSelector.qml`) | Select lockscreen background | `Super + Alt + L` / `Super + Shift + L` |
| `transition` | Wallpaper Transition (`TransitionSelector.qml`) | Choose a Skwd transition | `Super + Shift + W` |
| `pixiv` | Pixiv (`PixivModule.qml`) | Browse and fetch Pixiv wallpapers | `Super + Shift + P` |
| `wallhaven` | Wallhaven (`WallhavenModule.qml`) | Browse and fetch Wallhaven wallpapers | Control Center |

### Overlays & desktop surfaces

- **Liquid Drip Notifications** (`DripNotifications.qml`) — metaball spring-animated toasts under the bar (and docked beside open modules).
- **OSD** (`Osd.qml`) — volume, mute, screen brightness and keyboard backlight overlays.
- **Window Switcher** (`WindowSwitcher.qml`) — Alt-Tab switcher across windows and workspaces.
- **Settings** (`SettingsWindow.qml`) — shell preferences and appearance configuration.
- **Desktop Dock** (`DesktopDock.qml`), **Tool Deck** (`ToolDeck.qml`), **Screen Snip / Screenshot Hub** (`ScreenSnip.qml`), **Lock Screen** (`modules/irislock/`) and **Screen Corners** (`ScreenCorners.qml`).
- **Desktop Widgets** (`modules/widgets/`) — pinnable widget sidebar (`qs ipc call sidebar toggle`) with clock, calendar, weather, media/lyrics, vitals/resources, battery tank, GitHub contributions and image cards (including Nothing, End4, iNiR and NiHiL card faces).

## Shortcuts

All active bindings live in [hypr/modules/keybinds.lua](hypr/modules/keybinds.lua), [hypr/modules/scrolling_keys.lua](hypr/modules/scrolling_keys.lua) and [hypr/modules/gestures.lua](hypr/modules/gestures.lua).

### Apps & shell panels

| Keys | Action |
| --- | --- |
| `Super + Space` | Toggle app launcher |
| `Super + R` | Launch `hyprlauncher` |
| `Super + Return` | Open Kitty terminal |
| `Super + E` | Open Yazi in Kitty (forwards `Super + E` inside Zed) |
| `Super + B` | Open configured browser (falls back to Firefox) |
| `Super + U` | Toggle Control Center |
| `Super + N` | Open Notifications |
| `Super + Shift + N` | Open Notes |
| `Super + V` | Open Clipboard history |
| `Super + Shift + V` | Open File Shelf |
| `Super + Shift + D` | Open Device Hub |
| `Super + Shift + M` | Toggle Music |
| `Super + Shift + T` | Open Task Manager |
| `Super + T` | Open Theme Selector |
| `Super + W` | Open Wallpaper Picker |
| `Super + Shift + W` | Open Wallpaper Transition Selector |
| `Super + Shift + P` | Open Pixiv |
| `Super + Alt + L` / `Super + Shift + L` | Open Lockscreen Wallpaper Selector |
| `Super + L` | Lock screen |
| `Super + P` | Open Power Menu |
| `Super + /` | Open Keybinds Guide |
| `Super + `` ` `` | Reset open panel to idle (also cancels Alt-Tab) |
| `Super + Shift + Q` | Reload Quickshell |

> Note: `Super + Alt + W` and `Super + Ctrl + W` are bound in `keybinds.lua` to `quickshell:toggleWallpaperEngineNotch`, which is not currently registered in `shell.qml`.

### Windows & focus

| Keys | Action |
| --- | --- |
| `Super + Q` | Close focused window |
| `Super + F` | Toggle fullscreen |
| `Alt + Tab` / `Alt + Shift + Tab` | Cycle windows forward / backward (release `Alt` to switch) |
| `Alt + Escape` | Cancel switcher / close open panel |
| `Super + Arrow keys` | Focus window left / down / up / right (`Ctrl + Left/Right` also focuses left/right) |
| `Super + Shift + Arrow keys` | Move window left / down / up / right |
| `Super + Shift + H / J / K` | Move window left / down / up |
| `Super + Left-drag` / `Super + Shift + Left-drag` | Drag window |
| `Super + Right-drag` / `Super + Shift + Right-drag` | Resize window |

### Workspaces & workspace groups

Workspaces are organized into groups of 10 slots (`1–0`).

| Keys | Action |
| --- | --- |
| `Super + 1–0` | Focus slot in current group |
| `Super + Alt + 1–0` | Move focused window to slot (follow) |
| `Super + Shift + 1–0` | Move focused window to slot (silent) |
| `Super + Ctrl + 1–0` | Focus same slot in another group |
| `Super + Ctrl + Alt + 1–0` | Move focused window to same slot in another group |
| `Super + Ctrl + ↑ / ↓` | Previous / next workspace |
| `Super + Page_Up / Page_Down` | Previous / next workspace |
| `Super + Scroll up / down` | Previous / next workspace |
| `Super + Ctrl + Shift + ↑ / ↓` | Move window to previous / next workspace |
| `Super + Alt + Page_Up / Page_Down` | Move window to previous / next workspace |
| `Super + Alt + Scroll up / down` | Move window to previous / next workspace |
| `Super + Ctrl + Scroll up / down` | Jump ±10 workspaces (switch group) |
| `Super + Alt + [ / ]` | Previous / next existing workspace |
| `Super + Alt + `` ` `` | Focus previous workspace |
| `Super + Ctrl + O` | Toggle workspace overview pager |

### Scrolling layout & resizing

Actions adapt automatically when the active layout is `scrolling` vs. standard tiling/floating.

| Keys | Action |
| --- | --- |
| `Super + J` | Consume or expel left (scrolling) / toggle split |
| `Super + D` | Cycle column width (`colresize +conf`) |
| `Super + [` / `Super + ]` | Consume / expel (scrolling) or preselect left / right |
| `Super + Ctrl + \` | Center column / window |
| `Super + Ctrl + Alt + \` | Resize to 55% × 70% and center |
| `Super + Ctrl + F` | Resize to 100% × 100% and center |
| `Super + =` / `Super + Alt + Right` | Widen (+10%, repeatable) |
| `Super + -` / `Super + Alt + Left` | Narrow (-10%, repeatable) |
| `Super + Shift + =` / `Super + Alt + Down` | Taller (+10%, repeatable) |
| `Super + Shift + -` / `Super + Alt + Up` | Shorter (-10%, repeatable) |

### Special workspaces (scratchpads)

Spotify opens silently in `special:music`; Discord, WebCord, Vesktop, Karere and ZapZap open silently in `special:comms`.

| Toggle | Move focused window | Scratchpad |
| --- | --- | --- |
| `Super + S` | `Super + Ctrl + Shift + S` | `magic` |
| `Super + M` | `Super + Ctrl + Shift + M` | `music` |
| `Super + X` | `Super + Ctrl + Shift + D` | `comms` |
| `Super + Ctrl + X` | — | `extra` |
| `Super + O` | `Super + Ctrl + Shift + T` | `todo` |
| `Ctrl + Shift + Escape` | `Super + Ctrl + Shift + Escape` | `sysmon` |

### Screenshots, audio & hardware keys

| Keys | Action |
| --- | --- |
| `Print` | Screenshot Studio (area or window) |
| `Shift + Print` | Full screen screenshot |
| `Super + Print` | Screenshot Studio |
| `Super + Ctrl + Print` | Active window screenshot |
| `Super + Shift + S` | Screenshot Studio |
| `XF86AudioRaiseVolume` / `XF86AudioLowerVolume` / `XF86AudioMute` | Volume up / down / mute (works when locked) |
| `XF86MonBrightnessUp` / `XF86MonBrightnessDown` | Display brightness up / down (works when locked) |
| `XF86KbdBrightnessUp` / `XF86KbdBrightnessDown` | Keyboard backlight up / down (works when locked) |
| `XF86AudioPlay` / `XF86AudioPause` / `XF86AudioNext` / `XF86AudioPrev` | MPRIS play-pause / next / previous (works when locked) |

### Touchpad gestures

| Gesture | Action |
| --- | --- |
| 3-finger swipe vertical | Switch workspace |
| 3-finger swipe horizontal | Pan scrolling layout columns |
| 4-finger swipe down / up | Open / close workspace overview pager |

### Additional unbound shortcuts & IPC

These `GlobalShortcut` names are registered in `quickshell/shell.qml` and can be bound in `hypr/modules/keybinds.lua` with `hl.dsp.global("quickshell:<name>")`:

`toggleBatteryNotch` · `toggleWifiNotch` · `toggleBluetoothNotch` · `toggleRecorderNotch` · `toggleDndNotch` · `toggleHoverNotch` · `togglePomo` · `toggleSettings` · `toggleWidgetSidebar`

Shell IPC targets available via `qs ipc call <target> ...`:

`notch` · `workspaces` · `sidebar` · `widgets` · `translate` · `lock`

## Recovery

To update an existing installation, see [Update](#update). Backups live under `${XDG_STATE_HOME:-$HOME/.local/state}/dynamic-you/install-backups/`. Each successful install or update prints a rollback command with its snapshot ID.

```bash
./install.sh --dry-run --rollback
./install.sh --rollback
```

Rollback saves a recovery copy of the current files, then restores the selected paths. It can remove directories created during installation, including a newly installed wallpaper library. Save any additions first. System packages and service changes are separate from file rollback.

If the bar is missing, check `qs list` and `qs log -n` inside Hyprland. If the hotspot panel reports unavailable hardware, check `nmcli device status` and `nmcli -f WIFI-PROPERTIES.AP device show`.

## Widget credits

Based on iNiR by snowarch (https://github.com/snowarch/inir). Dynamic You includes modified iRiS and NiHiL widget faces for Vitals, Lyrics and Now Playing. The port includes the [upstream notice](quickshell/modules/widgets/cards/inir/NOTICE), [GPL-3.0 license](quickshell/modules/widgets/cards/inir/LICENSE), and [Geist font license](quickshell/modules/widgets/cards/inir/OFL-Geist.txt).
