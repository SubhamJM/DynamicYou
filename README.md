# Dynamic You

A Hyprland desktop built around a Quickshell bar. Open the bar for quick settings, music, reminders, downloads and system controls. Pin widgets to the desktop, follow a song with synced lyrics, or copy text from a screen region.

[Install](#install) · [First login](#first-login) · [Shortcuts](#shortcuts) · [Recovery](#recovery)

## Install

**Target platform** — Arch Linux with a working Wayland graphics driver. The configuration uses Hyprland's Lua API and Quickshell's NetworkManager integration. The reference versions are Hyprland 0.57.2 and Quickshell 0.3.2. Hardware features depend on the laptop and its drivers.

Run as your desktop user. On an existing desktop, review the preview carefully. The installer replaces matching configuration files in Hyprland, Quickshell, Kitty, GTK, Neovim and other included apps. It backs them up first. Eject an active Tapes profile before installing or restoring.

```bash
git clone --branch extras https://github.com/SubhamJM/DynamicYou.git
cd DynamicYou
./install.sh --dry-run --deps
./install.sh --deps
```

The preview needs Python 3. On Arch, the interactive dependency installer can bootstrap Python with sudo. It checks packages, asks which apps should follow the theme, validates the staged Hyprland configuration when Hyprland is installed, then deploys the files. Keep your current login manager and select **Hyprland** at the next login.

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

**Dependencies** are installed by pacman on supported Arch systems. Explicitly requesting a missing Zen or Helium with `--deps` also requires paru or yay. Otherwise the installer looks for Helium, Firefox, then Zen. On other distributions, supply compatible packages yourself before using config-only mode. See the [package list](scripts/install.py) for the complete set.

**Storage** — A new wallpaper library uses about 322 MiB. The local RapidOCR runtime installed by `--deps` needs roughly 411 MB and downloads pinned wheels from PyPI. OCR runs during scans. Tesseract provides an English fallback.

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

## Shortcuts

| Super + | Action |
| --- | --- |
| Space · Return · E · B | Launcher · Kitty · Yazi · browser |
| U · N · V | Control center · notifications · clipboard |
| T · W · Shift + W | Theme · wallpaper · transition |
| Shift + M · Shift + T | Music · task manager |
| Ctrl + ↑ / ↓ | Switch workspace. Add Shift to move the focused window |
| D | Cycle column width in the scrolling layout |
| Print · L · P | Screenshot tools · lock · power menu |
| / | Shortcut guide |

See [all keybindings](hypr/modules/keybinds.lua). Three-finger swipes switch workspaces vertically and pan columns horizontally.

## Recovery

For updates, pull the same branch and preview the installer again. Backups live under `${XDG_STATE_HOME:-$HOME/.local/state}/dynamic-you/install-backups/`. Each successful install prints a rollback command with its snapshot ID.

```bash
./install.sh --dry-run --rollback
./install.sh --rollback
```

Rollback saves a recovery copy of the current files, then restores the selected paths. It can remove directories created during installation, including a newly installed wallpaper library. Save any additions first. System packages and service changes are separate from file rollback.

If the bar is missing, check `qs list` and `qs log -n` inside Hyprland. If the hotspot panel reports unavailable hardware, check `nmcli device status` and `nmcli -f WIFI-PROPERTIES.AP device show`.

## Widget credits

Based on iNiR by snowarch (https://github.com/snowarch/inir). Dynamic You includes modified iRiS and NiHiL widget faces for Vitals, Lyrics and Now Playing. The port includes the [upstream notice](quickshell/modules/widgets/cards/inir/NOTICE), [GPL-3.0 license](quickshell/modules/widgets/cards/inir/LICENSE), and [Geist font license](quickshell/modules/widgets/cards/inir/OFL-Geist.txt).
