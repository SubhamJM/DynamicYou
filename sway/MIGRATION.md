# Minimal Sway session

Use **Zenith Sway (minimal)** from the login screen, or `~/.local/bin/zenith-sway` from a standalone TTY after logging out of your other desktop. Exit via Super+P → Log out. Select Hyprland to return. The regular packaged Sway session exists too, but the Zenith entry selects the Intel GPU and owns a separate process scope.

## Scope

The initial Sway palette was copied from Afterglow. Super+T → Choose theme applies any installed desktop preset to Sway, swaybar, wmenu, Mako, and swaylock. The wallpaper defaults to the active wallpaper link and supports a Sway-only override. Reload reapplies the selected wallpaper. Readex Pro, one-pixel borders and 6/10 px gaps carry over. Kitty, Zsh, and application configs are shared as before. Rounded window edges are unavailable on upstream Sway.

- swaybar and i3status provide workspaces, clock, battery, network and volume. i3status samples every 30 seconds. There are no bar helper scripts or tray.
- swaybg displays one static wallpaper. swayidle dims at 150 seconds, locks at 300, blanks at 330 and locks before suspend. The lock screen only runs when needed.
- Mako receives notifications and keeps a small history. The already-installed KDE polkit agent handles authorization prompts.
- One event-driven wl-paste watcher keeps clipboard history, without a polling loop. Rofi, Waybar and Quickshell do not start in this session.
- PipeWire, WirePlumber, session D-Bus, NetworkManager, polkit and app credential services use the existing system setup. Portals select WLR for screen sharing/screenshots and GTK for other requests. They are activated on demand.
- The launcher does not dispatch XDG autostart or start Hyprland's wallpaper, clipboard, KDE theming, lock/idle or panel commands. iNiR is wired to other compositor units and is excluded. The existing default-target ydotoold and system-wide WARP remain eligible to run independently. KDE services and existing GPG/keyring/PipeWire sockets were not disabled.
- The active system power manager is power-profiles-daemon. TLP was not installed. The 60 Hz rule applies on Sway startup if the laptop is discharging and its current resolution has a mode near 60 Hz. The controls menu can apply it after unplugging. No continuous display or profile monitor was added.
- This launcher defaults to the Intel device. To use a monitor physically routed through NVIDIA, launch with the appropriate WLR_DRM_DEVICES override or use Hyprland.

## Benchmark

Run `~/.config/sway/measure-idle 120` in each desktop after reaching the same state on battery. Use the internal panel at the same refresh rate and brightness, the same network and a similar set of open apps. It measures total per-user PSS, user process count, system CPU busy percentage, idle-state entry rate as a wake-up proxy, and measured battery discharge if unplugged. These samples should be taken from real, separate login sessions. An isolated headless config test is not an equivalent workload.

## Revert

Select Hyprland at login. To remove the isolated session permanently, remove its `zenith-sway.desktop` file from `/usr/share/wayland-sessions`, `~/.local/bin/zenith-sway`, `~/.config/xdg-desktop-portal/sway-portals.conf` and the new `~/.config/sway` directory. Optional user state is in the Sway wallpaper override, the zenith-sway cache and the zenith-sway data directory. Shared tools and the system power profile do not need to be removed. See KEYBINDINGS.md for the full migration table.

## Installed packages

- sway 1:1.12-4, i3status 2.15-1, wmenu 0.2.0-1, mako 1.11.0-1, swaybg 1.2.2-1, and xdg-desktop-portal-wlr 0.8.4-1.
- The package transaction also installed confuse, libliftoff, wlroots0.20, and yajl.
- The launch menu uses the Python GObject bindings already installed. It reads visible desktop entries at invocation and uses GIO to launch the chosen app. Command search uses wmenu-run. Super+Space also supports `= expression` for Qalculate and `? query` for Google. Press Shift+Enter to submit either prefix. Press Enter on a calculator result to copy it. Qalculate and the browser launch only when invoked.

## Audit

| Class | Components |
|---|---|
| Essential system | logind, SDDM, NetworkManager, D-Bus, polkit, and the existing power-profiles-daemon. Bluetooth, UPower, and WARP retain their existing system configuration. |
| Persistent Sway session | Sway, swaybar, i3status, swaybg, swayidle, Mako, the KDE polkit agent, and the event-driven clipboard watcher. |
| Shared or on demand | PipeWire and WirePlumber supply audio. Desktop portals, the keyring, application helpers, and XWayland are activated as needed. wmenu, swaylock, grim/slurp and the command helpers run in response to user actions or idle events. |
| Excluded from Sway startup | QuickShell, iNiR, Hyprland's panel, idle and wallpaper components, Hyprland's theming hooks, and its clipboard watchers. No Waybar, Rofi, SwayNC, AGS, or Eww startup entries. |
| Independent of compositor | Existing ydotoold user startup and WARP system service. These were observed in the audit and left alone. |

The 30-second Hyprland snapshot used the live desktop workload at 50% panel brightness. It recorded 3.78% whole-system CPU busy, 60 user processes, 5,214.5 MiB aggregate PSS, and 9,527.1 CPU idle-state entries/s. Three processes had no readable memory map. The hardware reported no discharge data during the sample. Idle-state entries count CPU state transitions and do not attribute wakeups to individual processes. There is no comparable Sway login sample yet.

## Files

- `~/.config/sway/config`, `i3status.conf`, `mako.conf`, `idle.conf`, `lock.conf`, `menu-colors`, `palette.conf`, and `theme-name`
- `~/.config/sway/action`, `theme`, `launch-app`, and `measure-idle`
- `~/.config/sway/KEYBINDINGS.md`, `MIGRATION.md`, and the source `zenith-sway.desktop`
- `~/.config/xdg-desktop-portal/sway-portals.conf`
- `~/.local/bin/zenith-sway`
- `/usr/share/wayland-sessions/zenith-sway.desktop`

Backups of files revised during setup are under `~/.local/state/zenith-sway/backups`.
