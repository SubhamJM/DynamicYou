# Dynamic You

A Hyprland desktop built around a Quickshell bar. Open the bar for quick settings, music, reminders, downloads and system controls. Pin widgets to the desktop, follow a song with synced lyrics, or copy text from a screen region.

[Install](#install) · [Update](#update) · [First login](#first-login) · [Modules](#modules) · [Shortcuts](#shortcuts) · [Recovery](#recovery)

See the [TTY recovery guide and verification matrix](docs/install-recovery.md) for diagnostics, rollback and remaining graphical tests.

## Preview the additive layout

Run `./install.sh --plan` for the [desktop inventory and conflict report](docs/desktop-install-plan.md). Compare profiles with `--profile full` or `--profile shell-only`. Use `--json` for machine-readable output. These options always preview. Run `./install.sh --dry-run` to see the actual install targets. Both previews use the local checkout and skip Git fetches.

**Already have a desktop?** Add Dynamic You alongside your current shell with these commands. The second command assumes the runtime dependencies are installed. Add `--import-settings` to copy missing preferences and widgets from your existing root installation once.

```bash
./install.sh --shell-only --no-deps --dry-run
./install.sh --shell-only --no-deps
"${XDG_BIN_HOME:-$HOME/.local/bin}/dynamic-you" start
```

Shell-only keeps your existing Hyprland setup, autostart, shortcuts and services. It seeds missing fonts, themes and an active palette. It does not turn off another running bar. If both bars register the same shortcuts or notification service, run them in separate sessions.

Each release lives in `$XDG_CONFIG_HOME/quickshell/dynamic-you/releases/<id>/` (normally under `~/.config`). A conflicting namespace gets an unused numbered sibling. A linked Quickshell root or an unrelated launcher blocks installation. Repeated installs reuse matching content. Changed copies remain intact. Your selected release is recorded in `~/.config/dynamic-you/current` and user settings are stored alongside it. These paths respect XDG overrides.

With the launcher on your PATH, use `dynamic-you path`, `dynamic-you reload`, `dynamic-you restart`, `dynamic-you ipc show` or `dynamic-you stop` to control just the selected release.

## Install

**Target platform** — Arch Linux with a working Wayland graphics driver. The configuration uses Hyprland's Lua API and Quickshell's NetworkManager integration. The reference versions are Hyprland 0.57.2 and Quickshell 0.3.2. Hardware features depend on the laptop and its drivers.

Run as your desktop user. A fresh home defaults to a full desktop. An existing Hyprland, Quickshell or Dynamic You setup defaults to shell-only. Subsequent installs remember the profile. With `--full`, an existing Hyprland setup gets a separate Dynamic You session under `~/.config/dynamic-you/hypr/`. Both profiles preserve existing Quickshell entries. Eject an active Tapes profile before installing or restoring.

```bash
git clone --depth 1 --branch extras https://github.com/SubhamJM/DynamicYou.git
cd DynamicYou
./install.sh
```

**On Arch, this starts installation immediately.** Run `./install.sh --dry-run` first for a read-only preview if Python is installed. The normal installer can bootstrap Python. Enter your password only at the terminal’s sudo prompt. Packages and AUR builds run without confirmation. Review the installer and AUR packages before running it.

### Start the desktop

From a TTY, run `~/.local/bin/dynamic-you session`. On a clean system you can also select **Hyprland** in an existing display manager. For a dedicated **Dynamic You** menu entry, choose `--login menu`. Use `--login sddm` to add the entry and enable SDDM for the next boot if no other manager is configured. Both menu options install system files and require `--deps`. The default `--login tty` leaves the login manager alone.

**Super + Return** opens Kitty even if the shell fails. **Super + Shift + Escape** exits Hyprland and closes the session, so save work first. Choose your original session at login to go back.

| Goal | Command |
| --- | --- |
| Preview the full desktop | `./install.sh --full --plan --deps` |
| Fresh Arch desktop with a graphical login | `./install.sh --full --deps --login sddm` |
| Separate session with an existing display manager | `./install.sh --separate-session --deps --login menu` |
| Skip optional integrations and AUR wallpaper downloads | `./install.sh --full --deps --extras none` |
| Start with Verdant and install Korean OCR | `./install.sh --full --deps --theme Verdant --ocr-languages kor` |

The initial preset defaults to Afterglow. The installer keeps an existing active theme, custom app configs and edited session files. A separate session skips the global shell profiles and app dotfiles. The launcher uses the selected release and its own Hyprland configuration. Save custom XDG directory settings in your login environment if you use them.

| If you want to… | Run |
| --- | --- |
| Preview a configuration-only install | `./install.sh --dry-run --no-deps` |
| Install with dependencies already available | `./install.sh --no-deps` |
| Install configs without app color integrations | `./install.sh --apps none` |
| Apply colors to selected apps | `./install.sh --apps kitty,gtk,starship` |
| Explicitly choose the browser shortcut | `./install.sh --browser zen` or `--browser helium` |
| Match a larger shell on a 1× display | `./install.sh --shell-scale 1.20` |
| Review all options | `./install.sh --help` |

**App colors** are opt-in through `--apps`. Browser profiles stay untouched. `--browser` selects the Super + B shortcut. Kitty uses Zsh on a clean install without changing your account shell.

**Dependencies** install automatically on Arch. The installer checks storage, network interfaces, graphics devices and package resolution. It verifies the Qt versions and loads the required Quickshell imports offscreen. A failed optional component prints a retry command. Run `./install.sh --full --deps --update --no-pull` to retry from the local checkout. Use `--no-deps` to deploy configuration only.

**Extras** default to `all`. Pass `--extras none` or a comma-separated selection of `skwd,hyprglass,ocr,kdeconnect,battery,bluetooth,power`. Hardware-specific services are conditional. `--ocr-languages kor,jpn` adds Tesseract language packs. Choosing fewer extras on update skips provisioning them and leaves installed packages in place.

**Wallpapers** live in `~/Pictures/Wallpapers`. Skwd Deck and Paper come from the AUR. The installer can bootstrap `yay-bin` if neither `paru` nor `yay` is installed. If Skwd is unavailable at login, the session uses `swaybg` for the initial static wallpaper when available.

**Liquid glass (HyprGlass)** — Dynamic refractive blur on the dock, bar, and mini media player uses [hyprnux/hyprglass](https://github.com/hyprnux/hyprglass) loaded from `~/.local/lib/hyprglass/hyprglass.so`. `--deps` clones and builds the matching `hyprland-X.Y` branch automatically, and `--update` rebuilds it when Hyprland or linked libraries (such as `libhyprgraphics`) bump soname versions. Without the plugin, the shell falls back to standard compositor blur. For a config-only install, clone the branch matching your Hyprland version, run `make`, and copy `hyprglass.so` to `~/.local/lib/hyprglass/hyprglass.so`.

**Storage** — A new wallpaper library uses about 21 MiB (one sample wallpaper per theme). The local RapidOCR runtime installed by `--deps` needs roughly 411 MB and downloads pinned wheels from PyPI. OCR runs during scans. Tesseract provides an English fallback.

**Local package inventory** — Run `scripts/snapshot-desktop.sh` on Arch to save installed versions, explicit repository and foreign packages, Git revision and status, install preferences and the Neovim lock file. Keep the printed private directory with your backups. Save uncommitted changes separately. Compare `versions.txt` with `pacman -Q` on a new system to identify drift. The inventory does not archive package binaries or reproduce the system byte for byte.

**Screen ruler** — Press `Super + Alt + R` or open **More Tools → Workspace → Screen ruler**. Drag an area for width and height or press `L` for distance and angle. Press `A` to return to area mode. Hold `Shift` to lock the axis. Switch between screen pixels and QML layout units with `U`. Arrow keys move the selection, `Ctrl + arrows` resize it, and `Shift` steps by ten. Press `Space` to pin up to six measurements. `Ctrl + C` copies the selection or all pins when no selection is active. Use `Backspace` to undo, `Delete` to clear, `Tab` to move the toolbar, and `Esc` to exit.

**Live translation lens** — Press `Super + C`, select a region inside an app window and choose **Translate**. Pick an installed Tesseract language on the left and the output language on the right. Choose **Translate** to send recognized text to Google Translate, or select **Text only · local** and choose **Read** to stay offline. The images stay on the device. Hover over a line in the crop to find its numbered translation, or hover over a translation to highlight its source. If the translation service merges lines, the lens shows the whole passage together. Pause keeps the last matched frame and text available to review. The arrow docks or detaches the lens, and the three-dot menu lets you reselect or clear the crop. Closing the crop, changing the selection or locking the screen stops the lens.

**Detached player** — In Music, choose Pop out. Click the inward arrows to show only the current lyric. Click the line to expand, drag to move, or scroll over the line to resize. Hold Shift while scrolling to step through untimed lyrics. The track title appears when lyrics are unavailable. In the expanded player, use the lyrics icon to show the current line and the three dots to pin, resize, dock or return to Music. Pinning keeps the player on the current workspace and shows it on empty workspaces too. Unpin to show it everywhere.

## Update

Run updates inside the cloned checkout as your desktop user. The installer backs up changed files and preserves locally edited Hyprland modules. It targets the previous Dynamic You instance for reload and only reloads a compositor running the selected configuration. File rollback leaves installed packages, system services and system login entries in place.

Preview local file changes, then pull and update the selected installation.

```bash
cd DynamicYou
./install.sh --update --dry-run
./install.sh --update
```

| If you want to… | Run |
| --- | --- |
| Update configs and reload automatically | `./install.sh --update` |
| Update configs only, without packages or services | `./install.sh --update --no-deps` |
| Preview a configuration-only update | `./install.sh --update --no-deps --dry-run` |
| Redeploy your current checkout without running `git pull` | `./install.sh --update --no-pull` |
| Preview local changes without fetching | `./install.sh --update --dry-run` |

If you prefer to update manually:

```bash
cd DynamicYou
git pull --ff-only
./install.sh --dry-run
./install.sh
hyprctl reload
dynamic-you restart
```

**What stays untouched on update:** `monitors.lua`, `shell-scale`, `dynamic-you/prefs.json` (including wallpaper picker style, Skwd transition settings and glass options), `dynamic-you/widgets.json`, `skwd-wall-v2/config.json`, custom `.zshrc` files, saved app color choices, and existing wallpaper folders. Missing preset folders are seeded from the checkout. If your checkout has uncommitted edits to tracked files, `--update` stops before pulling—commit or stash them first, or pass `--no-pull`.

## First login

Press **Super + U** to open the control center.

| Feature | Setup |
| --- | --- |
| Hotspot | Click **Hotspot** to review the name, password and 2.4 GHz option. Choose **Start hotspot** when ready. Right-click the tile to toggle directly. Sharing requires NetworkManager, dnsmasq and a Wi-Fi adapter with access point support. Starting it can disconnect Wi-Fi on single-radio devices. |
| Weather | The shell estimates your city from your public IP using ipapi.co or ipwho.is, then requests an Open-Meteo forecast. A VPN may place you in another city. In Date & Time, disable **Auto-detect location** to enter a city manually. Automatic system time-zone changes are off by default. |
| Displays | New setups use each display's preferred mode and automatic placement. Adjust scaling in `~/.config/hypr/modules/monitors.lua`. The shell defaults to 1.00. See [Display scaling](#display-scaling). |
| Battery | Charge limits require a supported kernel interface. The dependency installer skips the limit service on unsupported hardware. |
| Networking | NetworkManager and BlueZ start automatically when eligible. An active competing network manager is preserved. |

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
DYNAMIC_YOU_SCALE=1.10 dynamic-you restart
```

For a persistent **per-user** override, save a multiplier outside the managed shell files. For example, on a 1× laptop display you can use 1.20 for a larger bar and panels.

```bash
mkdir -p ~/.config/dynamic-you
echo 1.20 > ~/.config/dynamic-you/shell-scale
dynamic-you restart
```

Use `1.00` in that file to reset. If you use `XDG_CONFIG_HOME`, put the file under that directory instead. The environment variable takes priority over the file. A QML reload keeps the running process's scale.

### Zsh history

### Studio terminal

Full installs seed missing Kitty and Zsh settings. Choose `--terminal keep` to skip Studio and its terminal color integrations. Updates remember this choice. Use `--terminal studio` to seed missing settings later. Shell-only and separate sessions leave existing terminal files alone.

Open **Settings → Look & Feel → Terminal** to preview changes. **Apply** saves them, **Undo** discards unsaved changes and **Reset** previews the defaults. New windows pick up the greeting. See the [terminal guide](docs/terminal-roadmap.md) for workspaces, alerts and shortcuts.

Type a prefix and use ↑ or ↓ to browse matching commands. The cursor moves to the end so you can edit the result. New terminals share `~/.zsh_history`. Commands starting with a space are excluded. Open a fresh terminal after updating. If you customized `.zshrc`, compare its key bindings with [the shipped Zsh config](zsh/zshrc).

### Customize appearance

Open **Control Center → Quick Settings → Appearance → Customize appearance** or run `dynamic-you ipc call notch openSettingsPage appearance`. Changes apply immediately. Use **Undo changes** to restore the settings from when you opened the panel. The reset icon applies only to the current section.

- **Island, Buttons and Typography** control the bar shape, clock, workspaces, battery, spacing, motion, shared button styles and fonts.
- **Surfaces and Dock** control materials, glass, icon spacing, magnification, running indicators and entrance motion.
- **Lock screen** previews the clock, status area, weather and notifications. Foreground depth blends the lower edge of the clock with the image using brightness. The wallpaper option uses a still image and falls back to the mountain scene for video wallpapers.
- **Visualizer and Notifications** include an animated sample and a replayable notification. These previews work without music or incoming messages.
- **Theme identities** offers a look for each built-in theme. Enable **Follow the selected theme** to apply its styling when you switch themes. Applying a look manually keeps the current color palette and wallpaper.
- **My presets** stores named looks locally in `~/.config/dynamic-you/prefs.json`. Choose **Save preset** or press **Ctrl+S** to save one. To remove it, choose the trash icon and confirm **Delete?**.

### Motion and surfaces

Open **Control Center → Quick Settings → Appearance**.

- **Fluid motion** moves the bar edges and corners together. Switch it off to use the original animation style.
- **Material & surfaces** adjusts tint, warmth, contrast, accent emphasis, elevation, texture and edges. **Reset material** restores these seven choices and keeps the selected theme, glass and motion settings.
- **Glass** offers Dynamic, Wallpaper and Solid. Click the row label to expand it. Dynamic blur and saturation use HyprGlass and apply on release. Wallpaper samples the wallpaper locally. The bar and dock share adjustments when using the same glass source. Choose **Auto** under **Edge** to adjust the rim.

Open either section directly with `dynamic-you ipc call notch openUtility material` or `dynamic-you ipc call notch openUtility glass`.

### Themes and wallpapers

Choose **Abyss**, **Afterglow**, **Crimson**, **Frost**, **Solstice** or **Verdant** with **Super + T**. Open **Super + W** to browse wallpapers. Use the arrow keys to move and **Tab** or **Shift + Tab** to cycle shades. Wallpaper changes keep the selected palette.

Add images or videos to `~/Pictures/Wallpapers`. MP4, WebM, MKV, MOV and M4V wallpapers use FFmpeg and Qt Multimedia. Selecting an image stops video playback.

## Modules

The [feature catalog](quickshell/core/features.json) lists panel routes, search terms and shortcut names. Implementations live in [feature folders](quickshell/features), with shared controls under `components/` and windows under `surfaces/`. The old `modules/` entry points still work.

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
| `phone` | [Phone Link](#phone-link) | KDE Connect pairing, file picker, edge sharing and receipts | More Tools → System → Phone link |
| `deviceHub` | Device Hub (`DeviceHub.qml`) | Connected USB and external devices | `Super + Shift + D` |

### Media, time & productivity

| Mode | Module | What it provides | Default trigger |
| --- | --- | --- | --- |
| `music` | Music (`MusicModule.qml`, `MediaMiniPlayer.qml`) | MPRIS player, synced lyrics, album art, visualizer, queue, and a floating player, a lyrics-only pill and left-side bar docking | `Super + Shift + M` |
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
| `screenRuler` | Screen ruler | Measure widths, heights, gaps, distances and angles on the focused display | `Super + Alt + R` |
| `liveCrop` | Live crop and translation lens | Select part of an app window, detach it, and read or translate changing text | `Super + C` to select, hold `Super + Shift + C` to peek |
| `imageText` | Extract Text (`ImageTextModule.qml`) | Screen region and clipboard OCR (RapidOCR with Tesseract fallback) | Control Center |

#### Keyboard screenshots

For a scrolling screenshot, press `Super + Alt + S` or choose Scrolling screenshot in More. Drag over the scrolling content below the island. Scroll down about half a page, wait for the content to settle, then press the same shortcut or click Add. Repeat as needed. Undo removes the latest section. Finish saves one PNG under `~/Pictures/Screenshots` (or `XDG_SCREENSHOTS_DIR`), copies it and offers annotation in the screenshot island.

Keep a visible overlap between captures. If the island cannot match the new section, scroll back slightly and try again. Avoid animations and repeated patterns. Close the island to discard the session. Unfinished captures stay in memory and expire after five minutes of inactivity. This feature uses grim, slurp, Python with NumPy and Pillow, wl-clipboard and swappy for annotation.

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

The dependency installer builds [Caelestia’s annotation engine](quickshell/scripts/snip-native/README.md) in the user cache. For a configuration-only install or after a Qt upgrade, run `bash "$(dynamic-you path)/scripts/snip-native/build.sh"` with Qt 6 development files, a C++20 compiler and pkg-config installed, then reload the shell. The QML editor remains available without the plugin.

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

- **Pocket** ([Pocket.qml](quickshell/modules/Pocket.qml)) tucks the focused window into an app bubble. Click its icon to show or hide a floating preview over the current workspace. Right-click to return the window to the workspace you are on, keeping its original tiled or floating mode. Drag the stack to either edge and scroll over it if there are more apps than fit.
- **Liquid Notifications** ([DripNotifications.qml](quickshell/modules/DripNotifications.qml)) stretch out of the island and open into a stack of up to three cards. Extra messages queue below the stack. Hover to pause, use the icon to dismiss, or right-click to open history. When another panel is open the stack moves aside.
- **OSD** (`Osd.qml`) — volume, mute, screen brightness and keyboard backlight overlays.
- **Window Switcher** (`WindowSwitcher.qml`) — Alt-Tab switcher across windows and workspaces.
- **Settings** (`SettingsWindow.qml`) — shell preferences and appearance configuration.
- **Desktop Dock** (`DesktopDock.qml`), **Tool Deck** (`ToolDeck.qml`), **Screen Snip / Screenshot Hub** (`ScreenSnip.qml`), **Lock Screen** (`modules/irislock/`) and **Screen Corners** (`ScreenCorners.qml`).
- **Desktop Widgets** (`modules/widgets/`) — pinnable widget sidebar (`dynamic-you ipc call sidebar toggle`) with clock, calendar, weather, media/lyrics, vitals/resources, battery tank, GitHub contributions and image cards (including Nothing, End4, iNiR and NiHiL card faces).

### Pocket windows

Press **Super + Alt + P** with a regular app focused. Pocket keeps the app running on a dedicated Hyprland special workspace. Use **Super + Ctrl + P** to toggle the last preview, or **Super + Alt + Shift + P** to restore it here. When a preview has focus, the original Pocket shortcut tucks it away again.

Pocket skips pinned, grouped, fullscreen and other special-workspace windows. Exit fullscreen or unpin first. Pocket can recover running windows after a Quickshell reload because [the compositor helper](quickshell/scripts/pocket.lua) records their layout in each private workspace name. Closing an app removes its bubble. Logging out ends the session.

## Phone Link

Open **More Tools → System → Phone link**, search for `>phone link` in the launcher, or run `dynamic-you ipc call notch switchMode phone`. The panel uses [KDE Connect](https://kdeconnect.kde.org/) for discovery, device trust and file transport. Dynamic You supplies the island controls, right-edge drop target and receipt animation.

### Pair a phone

1. Install KDE Connect on the phone. Connect both devices to the same trusted local network and open the app. Guest Wi-Fi may prevent devices from talking to each other.
2. Open Phone Link. Use **Find devices** or press **R**. If several devices appear, use the arrows to select yours.
3. Select **Pair device** and compare the code on both screens before accepting. If you started on the phone, choose **Accept pairing** on the laptop only when the codes match. Decline unexpected requests.
4. Check for **Connected**. Battery, charging state, mobile signal, notification count, **Ping** and **Ring** depend on the plugins and permissions available on both devices. Ring makes the phone sound.
5. If discovery fails, click **Copy IP** beside **Find devices**. On the phone, choose **Add devices by IP** in KDE Connect and enter the **computer's** Wi-Fi IPv4 address. With multiple network interfaces, verify it using `ip -br -4 addr`.

The normal Arch install includes `kdeconnect`, `python-dbus` and `python-gobject` through [scripts/install.py](scripts/install.py). For an existing Arch installation that skipped dependencies, install them with `sudo pacman -S --needed kdeconnect python-dbus python-gobject`. Run the shell and KDE Connect as your desktop user.

### Send directly

With the paired phone connected and its **Share and receive** plugin enabled, click **Send files** or press **Ctrl+O** while Phone Link has focus. Pick one or more local files and confirm **Send**. You can also drop files, links or selected text directly on the phone card. The panel stays open while you drag from another app. Use its close button when finished.

Direct sending leaves the edge drop setting alone. The queue keeps the selected recipient even if you close the panel. A three-second countdown lets you cancel before the first handoff. A changed or disconnected phone stops the operation.

### Receive from your phone

Use the phone's Share menu to send a file to this computer through KDE Connect. Phone Link can stay closed and **Edge drop** can stay off. Keep the desktop KDE Connect daemon running.

After a file is saved, a spinning checkmark appears at the right edge. Use the folder icon to open its containing directory. Nearby arrivals in the same directory update the count. Hover to keep the card open or use the close icon to dismiss it. Text and link receipts omit the content. The card stays hidden on the lock screen, in fullscreen and during Do Not Disturb.

### Share from the right edge

1. Select the paired phone and click **Edge drop**. The island closes and a glowing strip appears at the right edge of each screen. Hover over its badge to check the destination.
2. Drag a local file, several files, a web link or selected text to the edge. Release when the target expands. The drop uses a copy action. The original file stays on the computer.
3. A three-second countdown runs before the first handoff. Use the badge's cancel button or **Cancel queue** in Phone Link to stop pending items. The panel also accepts **Esc** while the queue is busy. After a handoff, cancelling cannot recall that item.
4. Check the receiving phone for the file. **Handed to KDE Connect** counts requests accepted by the desktop service. A transfer can still fail after this point. The count measures items, not bytes or confirmed deliveries.
5. Use **Stop sharing** or the edge power button when finished. Closing the panel leaves sharing enabled. Locking the desktop, losing the connection or losing the share plugin turns it off. Reconnecting requires another explicit **Edge drop**.

One batch can contain up to 100 items. Wait for it to finish before dropping another. Zip directories first. The helper accepts readable local files, HTTP(S) links and nonempty text. It limits each text or URI string to 65,536 UTF-8 bytes. File contents travel separately through KDE Connect. A failed item stops the remaining queue, so check what arrived before retrying.

### What failed during setup

| Symptom | Evidence | Fix and result |
| --- | --- | --- |
| The phone and laptop were on Wi-Fi but the device list was empty. | The daemon listened on TCP and UDP 1716. UFW logged 22 blocked UDP discovery packets from the phone. Adding the address directly also failed. | Allowing TCP and UDP 1716 from the phone on the Wi-Fi interface made discovery and pairing work. |
| The phone was paired and showed battery data, but receiving a file failed. | The phone tried to connect back to TCP 1739. UFW blocked that second connection even though the control channel worked. | Allowing TCP 1739–1764 from the same phone let a one-line test file establish a connection on 1739. The phone received the test file. |
| The paired device later showed **Offline**. | KDE Connect retained the pairing record but reported the phone unreachable. No new matching firewall drops appeared during that check. | The helper now retries discovery on startup if no device is online. Check phone connectivity and background restrictions before re-pairing. A later check returned paired, online and share enabled without re-pairing. The reason for the temporary disconnect remains unknown. |
| The popup briefly showed the wrong state or jumped as it closed. | The first device snapshot arrived after the opening animation began. Closing the panel cleared device data before the collapse finished. | The header appears first. Details fade in with the snapshot, and the helper keeps the last frame through the close animation. |

### Diagnose a connection

Run these checks in the logged-in desktop session. The Python check starts KDE Connect if needed, prints only connection flags and exits without pairing or sending anything.

```bash
ip -br -4 addr
ss -lntu | grep ':1716'
dynamic-you script phone_bridge.py </dev/null |
  python3 -c 'import json,sys
for line in sys.stdin:
    msg = json.loads(line)
    print(msg.get("error") or [{k: d[k] for k in ("paired", "online", "share")} for d in msg.get("devices", [])])'
```

| Result | Next check |
| --- | --- |
| Empty list | Open KDE Connect on the phone and try manual discovery. Check Wi-Fi isolation, VPN routing and firewall logs. |
| Paired but offline | Reopen the phone app, check both Wi-Fi addresses, then press **R**. If disconnects only happen with the display off, check whether the phone restricts KDE Connect in the background. |
| Online and paired but `share` is false | Enable **Share and receive** in KDE Connect and check the phone's file permissions. |
| All three flags true, file missing | Test a small text file. Check the phone's receiving folder, free space and the laptop's transfer ports. A successful ping only tests the control channel. |

### UFW rules for one phone

The installer leaves firewall policy alone. Use this example **only if UFW is active and its logs show matching blocks**. These rules match the ports observed on this setup. KDE Connect can use other ports on other systems. See [KDE's troubleshooting guide](https://userbase.kde.org/KDEConnect#Troubleshooting), the [upload port definitions](https://github.com/KDE/kdeconnect-kde/blob/master/core/backends/lan/uploadjob.h) and the [UFW manual](https://manpages.ubuntu.com/manpages/noble/en/man8/ufw.8.html).

```bash
sudo ufw status numbered
sudo journalctl -k --since '10 minutes ago' --no-pager | grep 'UFW BLOCK' | grep 'DPT=17'
```

Match the log's `IN` field to your Wi-Fi interface, `SRC` to the **phone's** current Wi-Fi address and `DPT` to the blocked destination port. Replace both example values below. The first rule covers discovery and pairing over TCP and UDP. Add the second for blocked file transfers.

```bash
WIFI_IF='wlan0'
PHONE_IP='192.0.2.50'
sudo ufw allow in on "$WIFI_IF" from "$PHONE_IP" to any port 1716 comment 'Phone link KDE Connect'
sudo ufw allow in on "$WIFI_IF" proto tcp from "$PHONE_IP" to any port 1739:1764 comment 'Phone link KDE Connect file transfers'
sudo ufw status numbered
```

UFW rules persist after the panel closes. They match an IP address, which a router may later assign to another device. KDE Connect pairing still controls trust. If the phone changes address or you stop using this integration, remove the old rules with the original values. Review the rules before deleting them, especially if another setup also uses KDE Connect.

```bash
sudo ufw delete allow in on "$WIFI_IF" from "$PHONE_IP" to any port 1716
sudo ufw delete allow in on "$WIFI_IF" proto tcp from "$PHONE_IP" to any port 1739:1764
sudo ufw status numbered
```

### How Phone Link works

- [shell.qml](quickshell/shell.qml) owns one bridge so a transfer survives closing the panel. [NotchConfig.qml](quickshell/NotchConfig.qml) sets the panel to 408 × 274 logical pixels. [MoreTools.qml](quickshell/modules/MoreTools.qml) and [Launcher.qml](quickshell/modules/Launcher.qml) both open the `phone` route.
- [PhonePanel.qml](quickshell/modules/PhonePanel.qml) renders a theme-colored battery dial, device information and the available actions. The island opens over 305 ms from rest, switches directly in 255 ms and closes in 205 ms. The detail fade waits for data or a 185 ms fallback.
- [PhoneBridge.qml](quickshell/modules/PhoneBridge.qml) starts the helper on demand and retires it after 420 ms with the panel closed, edge sharing off and no queued sends. It creates a [Quickshell PanelWindow](https://quickshell.org/docs/v0.2.1/types/Quickshell/PanelWindow/) per screen while sharing. The input mask covers the narrow drop strip and badge. The overlay takes no keyboard focus. A queue token prevents late replies from advancing a cancelled batch. Successive handoffs are spaced by 500 ms.
- [live_transfers.py](quickshell/scripts/live_transfers.py) subscribes to KDE Connect’s [shareReceived signal](https://github.com/KDE/kdeconnect-kde/blob/master/plugins/share/shareplugin.cpp) on the session bus. It checks the final file path and forwards the filename and directory to [PhoneArrival.qml](quickshell/modules/PhoneArrival.qml) through [ActivityStatus.qml](quickshell/modules/ActivityStatus.qml). This uses the existing activity monitor. Ordinary downloads do not trigger a phone receipt. KDE Connect reports incoming text through the desktop notification server. The notification history retains its actions.
- [phone_bridge.py](quickshell/scripts/phone_bridge.py) exchanges newline-delimited JSON with QML over standard input and output. It talks to `org.kde.kdeconnect` on the session D-Bus, coalesces device signals over 200 ms and rechecks reachability, pairing and plugin availability before dispatch. It uses `shareUrls` for local file URIs and links, and `shareText` for text.
- The helper reuses a running daemon, then looks for `kdeconnectd` on the system path. The original machine used a user-local copy under `~/.local/lib/dynamic-you/phone/usr` as a fallback. That directory is machine-specific. A normal install uses the distribution package. Retiring the helper leaves KDE Connect running and preserves pairing.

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
| `Super + Alt + P` | [Pocket](#pocket-windows) the focused window or tuck a preview away |
| `Super + Ctrl + P` | Show or hide the last Pocket preview |
| `Super + Alt + Shift + P` | Restore the Pocket window to this workspace |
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
| `Super + Alt + S` | Start a scrolling screenshot or add the next section |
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

Shell IPC targets available via `dynamic-you ipc call <target> ...`:

`notch` · `workspaces` · `sidebar` · `widgets` · `translate` · `lock`

## Recovery

To update an existing installation, see [Update](#update). Backups live under `${XDG_STATE_HOME:-$HOME/.local/state}/dynamic-you/install-backups/`. Each new snapshot has a rollback ID. A repeated shell-only installation with no changes needs no new snapshot.

```bash
./install.sh --dry-run --rollback
./install.sh --rollback
```

Rollback restores the external release selector and other backed-up paths. Every Quickshell release remains on disk. The installer refuses legacy snapshots that would replace a Quickshell tree. Rolling back a first install can remove its launcher and selector. It can remove directories created during installation, including a newly installed wallpaper library. Save any additions first. System packages and service changes are separate from file rollback.

If the bar is missing, check `qs list` and `qs log -n` inside Hyprland. If the hotspot panel reports unavailable hardware, check `nmcli device status` and `nmcli -f WIFI-PROPERTIES.AP device show`.

## Widget credits

Based on iNiR by snowarch (https://github.com/snowarch/inir). Dynamic You includes modified iRiS and NiHiL widget faces for Vitals, Lyrics and Now Playing. The port includes the [upstream notice](quickshell/modules/widgets/cards/inir/NOTICE), [GPL-3.0 license](quickshell/modules/widgets/cards/inir/LICENSE), and [Geist font license](quickshell/modules/widgets/cards/inir/OFL-Geist.txt).
