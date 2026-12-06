# Zenith Sway shell

The `zenith-shell` Rust binary provides the GPUI panel, app launcher, command launcher, and search picker. The picker is shared by the theme, wallpaper, clipboard, workspace, layout, controls, power, media, screenshot, and notification menus. They use the existing Sway action dispatcher to carry out the selected action.

The panel opens a 32-pixel Wayland layer surface on each output. It subscribes to Sway for workspace changes and samples system status every five seconds. The panel updates sooner when a control requests a refresh. Workspaces, clock and status readings sit in separate blocks. The current preset supplies the palette and Readex Pro supplies the text. Smaller outputs use tighter spacing and reserve room for the centered clock.

The wallpaper picker shows a preview of the highlighted file. Use the arrow keys or click a filename to browse, then press Enter or click Set wallpaper to apply it.

Sway still handles window placement, shortcuts and gestures. Mako displays notifications, and swayidle, swaylock and swaybg handle idle management, locking and wallpaper. The launcher uses GIO to start desktop entries, Qalculate for expressions, and the default browser for web search.

On Zenith sessions that select a single Intel DRM card, the bar and pickers load Intel Vulkan. If Vulkan cannot open the surface, Zenith retries with the default graphics drivers. Explicit Vulkan or EGL driver overrides take precedence, and launched apps use the session's normal driver selection.

## Rebuild

From this directory, run:

```sh
cargo build --release --locked
install -m 755 target/release/zenith-shell ~/.local/bin/zenith-shell
```

The next picker uses the new binary. Log out and back into **Zenith Sway (minimal)** to replace the panel process too. The Cargo manifest pins the GPUI revision.

## Roll back

Restore `config`, `action`, and `KEYBINDINGS.md` from the backup in `~/.local/state/zenith-sway/backups/before-gpui.wXsM0b` to `~/.config/sway/`. Restore `sway-context-codex.md` from the same backup if you want the original notes. Log out and back into **Zenith Sway (minimal)** to return to swaybar and the GTK picker.
