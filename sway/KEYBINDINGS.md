# Zenith Sway keybindings

Super is the same key as in Hyprland. All numeric bindings include 0 for slot or group 10.

| Shortcut | Hyprland behavior | Sway behavior |
|---|---|---|
| Super+B | Zen, then Firefox fallback | Same |
| Super+Return / Super+E | Kitty / Yazi in Kitty | Same |
| Super+Q / Super+Shift+Q | Close window / reload shell | Close window / reload Sway |
| Super+F / Super+Shift+F | Fullscreen / float a window | Toggle fullscreen / toggle floating |
| Super+Space / Super+R | App launcher / command launcher | GPUI app and command palettes. Apps launch desktop entries through GIO. In Apps use `= expression` or `? query` with Shift+Enter |
| Super+T | Shell theme picker | Choose a Sway theme preset |
| Super+W, Super+Alt+W, Super+Ctrl+W, Super+Shift+W | Wallpaper picker, engine, or transitions | Static wallpaper picker with image preview |
| Super+Shift+T | Task manager panel | btop in Kitty |
| Super+L, Super+Alt+L, Super+Shift+L | Lock or lockscreen theming | Lock immediately with swaylock |
| Super+Shift+M | Music panel | Media title plus playback controls |
| Super+Grave / Alt+Escape | Dismiss shell overlay | Dismiss the GPUI picker. Escape also closes it while it has focus |
| Super+N | Notification center | Restore, dismiss, or silence notifications via Mako |
| Super+Shift+N | Notes panel | Sway-specific notes file opened in Neovim |
| Super+Slash | Cheatsheet | The Sway keybinding reference in Kitty |
| Super+U | Control Center | On-demand network, audio, brightness, power-profile and refresh controls |
| Super+V | Clipboard history | Existing cliphist and wl-clipboard, with Sway-specific cache |
| Super+P | Power menu | On-demand power menu, with confirmation before logout/reboot/power-off |
| Alt+Tab / Alt+Shift+Tab | Window switcher overlay, commit on Alt release | Switch tabs/windows inside a tabbed/stacked container, or cycle through Sway's window tree |
| Alt release, with either Alt key and the existing Shift variants | Confirm QuickShell switcher | No separate action, since each Tab press already focuses the next window |
| Print / Shift+Print / Super+Shift+S | Region / all displays / region | Same capture and copy |
| Super+Print | Screenshot hub | Region capture plus open image or folder |
| Super+Ctrl+Print | Active-window screenshot | Capture focused window's rectangle |
| Super+Arrow, Super+Ctrl+Left/Right | Focus direction | Same |
| Super+Shift+Arrow, Super+Shift+H/J/K | Move window | Same |
| Super+Number | Slot of current ten-workspace group | Same arithmetic |
| Super+Alt+Number / Super+Shift+Number | Move and follow / move without following | Same |
| Super+Ctrl+Number / Super+Ctrl+Alt+Number | Jump to same slot in another group / move and follow | Same |
| Super+Ctrl+Up/Down, Super+Page Up/Down, Super+Wheel | Step by one workspace | Same, bounded at workspace 1 |
| Super+Ctrl+Shift+Up/Down, Super+Alt+Page Up/Down, Super+Alt+Wheel | Move and follow by one workspace | Same |
| Super+Ctrl+Wheel | Step by ten workspaces | Same |
| Super+Alt+Left/Right bracket | Step among existing workspaces | Previous/next on current output |
| Super+Alt+Grave | Previous workspace | Back-and-forth |
| Super+Ctrl+O | Graphical workspace pager | Choose a workspace from the GPUI picker |
| Super+J | Scrolling column consume/expel | Open Layout menu (maximize column, splith, splitv, tabbed, stacking, floating, resize) |
| Super+D | Cycle column widths | Maximize / restore active column (`tabbed` <-> `splith` toggle) |
| Super+Left/Right bracket | Scrolling preselection | Prepare horizontal/vertical split |
| Super+Ctrl+Backslash | Center scrolling column/window | Center floating window |
| Super+Ctrl+Alt+Backslash | Set size/center | Resize to 55% × 70% and center if floating |
| Super+Ctrl+F | Full size without new UI | Native fullscreen toggle |
| Super+Equals/Minus, Super+Alt+Right/Left | Width ±10% | Native resize ±10 percentage points |
| Super+Shift+Equals/Minus, Super+Alt+Down/Up | Height ±10% | Native resize ±10 percentage points |
| Super+S / M / X / Ctrl+X / O, Ctrl+Shift+Escape | Magic/music/comms/extra/todo/sysmon special workspaces | Named Sway scratchpad entries |
| Super+Ctrl+Shift+S/M/D/T/Escape | Send to magic/music/comms/todo/sysmon | Mark and move to that scratchpad |
| Super+left/right drag, including existing Shift aliases | Drag/move and resize | Native floating modifier, which also works with Shift held |
| XF86 volume, screen/backlight brightness and playback keys | Hardware actions while locked | Same, directly via wpctl, brightnessctl and playerctl |
| Three-finger swipe up/down | Swipe between workspaces | Up goes to the next workspace, down goes to the previous one |
| Three-finger swipe left/right | Pan scrolling columns | Focus left or right |
| Four-finger down/up | Open/close workspace pager | Open/dismiss the GPUI workspace list |

Sway uses standard tiling and discards empty workspaces when you leave them. It does not have Hyprland's scrolling columns or multi-window special workspace overlays. Shell-only theme carousels, wallpaper animation/transitions, annotation surfaces and lockscreen editing have no resident substitute here.
