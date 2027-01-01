# Install and recover Dynamic You

**Release status** — The automated checks below pass. A fresh Arch installation still needs two graphical boots and a separate test alongside an existing desktop before the full installer can be called ready.

## Choose an installation

Use an updated Arch Linux system with working Wayland graphics. Run commands from the checkout as your desktop user. Previews and diagnostics require Python 3. The reference environment uses Hyprland 0.57.2, Quickshell 0.3.2 and Qt 6.12.1.

```sh
./install.sh --plan --full --deps
./install.sh --dry-run --full
```

Review the package list before proceeding. Dependency installation uses sudo and can build AUR packages without further confirmation. A clean system may need dependencies before the preview can validate QML and Lua.

| Goal | Command |
| --- | --- |
| Full desktop with TTY login | `./install.sh --full --deps` |
| Separate session in an existing display manager | `./install.sh --separate-session --deps --login menu` |
| Add SDDM if no manager is configured | `./install.sh --full --deps --login sddm` |
| Add the shell with dependencies already installed | `./install.sh --shell-only --no-deps` |

For a minimal full install add `--extras none`. To choose an initial palette add `--theme Verdant`. The installer preserves an active preset.

Start the full session from a TTY with `~/.local/bin/dynamic-you session` or select **Dynamic You** if you added a menu entry. For shell-only, run `~/.local/bin/dynamic-you start` inside Hyprland. Use a separate session if another bar owns the same shortcuts or notification service. Substitute your configured `XDG_BIN_HOME` if needed.

## Check or update

Run `./install.sh --doctor` inside the desktop for the most complete report. Use `./install.sh --doctor --json` for automation. Failures return exit code 1. Warnings alone return 0. Without an installed selector, the report checks the checkout. A TTY may lack access to user services or the running shell.

To apply a reviewed local checkout, run `./install.sh --update --no-pull --no-deps`. Replace `--no-deps` with `--deps` to install missing dependencies. Staging validates the candidate before switching releases. If the new shell fails its startup IPC checks during a running upgrade or at the next launch, the launcher can return to the previous release. Deferred recovery preserves session files edited since installation. A first install has no previous release to start.

## Recover from a TTY

1. If Hyprland responds, **Super + Return** opens Kitty. Otherwise switch to a TTY with **Ctrl + Alt + F3** and sign in as the same user. Use the same XDG paths as during installation and change to the checkout directory.
2. Run `./install.sh --doctor`, then `./install.sh --rollback --dry-run`. Review every path. Save new files in directories marked for removal, including any newly created wallpaper library. Rolling back the first install can remove the launcher and selector.
3. Run `./install.sh --rollback` and confirm the preview. To choose a particular backup, list the IDs with `ls -t "${XDG_STATE_HOME:-$HOME/.local/state}/dynamic-you/install-backups/"` and pass the desired ID after `--rollback`. You can preview that ID with `--dry-run` too.
4. Save work before exiting Hyprland with **Super + Shift + Escape**. Select the previous desktop at login or start the restored session from the TTY. Run the doctor again inside the desktop.

File rollback keeps all Quickshell releases and refuses backups that would replace the Quickshell tree. Leave `~/.config/quickshell` intact. Review package, service and display manager changes separately. File rollback leaves them in place.

## Verification matrix

| Check | Result | Environment |
| --- | --- | --- |
| Clean and repeat install, coexistence, links, collisions, rollback | Passed | Temporary homes with preservation checks |
| Interrupted package installation, failed handoff, failed deferred start, newer edits | Passed | Simulated failures and shell IPC |
| Invalid QML, Lua, palette and shortcut targets | Passed | Installer and doctor tests |
| QML tests at 100% and 125% | 113 passed at each scale | Offscreen Qt |
| Python module tests | 60 passed, 1 skipped | File Shelf QR needs a LAN address |
| Real login, reboot, user services, graphical IPC and recovery | Pending | Clean Arch VM and populated desktop |

For release testing, boot a fresh Arch VM without Hyprland or Quickshell, install the full profile, log in and reboot. On both logins check Kitty, one bar, shortcuts, panels, clipboard, lock and unlock, portals and the doctor report. Repeat the install with optional extras disabled and check for duplicate services and releases. On a populated desktop compare Quickshell entries before and after installation, update and rollback. Confirm both the restored desktop and the original login option still work.
