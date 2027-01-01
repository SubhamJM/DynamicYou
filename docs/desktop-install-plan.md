# Dynamic You · Five-phase desktop and installer plan

**Target experience** — On a fresh Arch Linux system with working graphics, network and sudo, run `./install.sh`, choose the full desktop, and log into Dynamic You. On an existing desktop, add the shell alongside existing configurations and choose when to start it. OS installation, disk partitioning and bootloader changes are outside scope.

**Preservation rule** — Under the user's Quickshell directory, the installer may only add Dynamic You in a new location. Never replace, rename, delete, change permissions on, or rewrite any existing file, directory or symlink. This applies to upgrades, rollback and recovery too. Leave Lucid and the current root installation untouched.

## Phase 1 · Inventory the desktop and define what the installer owns

- Start with `install.sh`, `scripts/install.py`, Hyprland's Lua modules, `quickshell/shell.qml`, launch scripts and services. Record each feature's packages, executables, startup owner, settings, shortcuts and verification command in a shared manifest.
- Offer **Full desktop** for a new installation and **Shell only** for an existing setup. Detect existing configs and default to the additive option. Show file destinations, packages, service changes and conflicts in the preview. Keep dry runs read-only.
- Build test homes with an existing root shell, sibling shells, Lucid, custom scripts, a previous Dynamic You install, symlinked folders and non-default XDG paths. Record file hashes, permissions and link targets.

**Pass when** the preview identifies what will be added and what stays untouched, including conflicts, without changing the test home.

### Phase 1 implementation

Run these from the checkout as your desktop user. All four commands are read-only.

| Command | Result |
| --- | --- |
| `./install.sh --plan` | Choose a profile from the current configuration and preview proposed additions and conflicts |
| `./install.sh --profile full --deps` | Review a complete Arch installation including package and service candidates |
| `./install.sh --profile shell-only --no-deps` | Check the proposed shell layout without package or service changes |
| `./install.sh --json` | Inspect every file decision, feature group, keybinding, autostart command and path review location |

The planner reads the shared package and feature inventory in `scripts/desktop_manifest.py`. It joins that data with the checkout's QML routes, global shortcut declarations, Hyprland modules and parsed Lua bindings. It compares local `hypr/modules/keybinds.lua` actions without running Lua or printing local commands. The path review checks the main shell, modules, services and helper directories for references to the old Quickshell location. These are candidates for manual review in phase 2.

The report is static. It cannot see runtime-only bindings, arbitrary Lua expressions, service health or installed package versions. Listed packages are requirements to check, not a transaction. Verification commands in the inventory are never executed by a preview. A namespace collision leaves the destination unresolved pending an ownership check. Use `--dry-run` without preview flags to inspect actual deployment.

Run `python3 -B -m unittest discover -s tests` for the disposable-home checks and existing installer tests. The preservation tests compare file hashes, modes, modification times and symlink targets before and after each preview. Phase 2 extends the checks to deployment and rollback.

## Phase 2 · Make Dynamic You a self-contained, additive install

Replace the whole-directory deployment of Quickshell in `install_plan()` and `prepare()`. Copying extras into a replacement tree still puts matching files at risk. Use this proposed layout, respecting XDG overrides.

```text
~/.config/quickshell/
├── shell.qml                         existing, untouched if present
├── other-shells/                     existing, untouched
└── dynamic-you/                      new, installer-owned namespace
    └── releases/<release-id>/
        ├── shell.qml
        └── …                         complete, self-contained release
~/.config/dynamic-you/                selected release, preferences and overrides
~/.local/state/dynamic-you/           install history, ownership and recovery records
~/.local/bin/dynamic-you              launcher for the selected release
```

- Stage outside Quickshell on the same filesystem. Publish only to an unused release path with a no-overwrite operation. Reuse an identical, verified release. Preserve modified releases and choose a fresh ID for new content. If the namespace is occupied by unrelated files or redirects through a symlink, offer an alternate unused location. Never follow links into another shell.
- Make the launcher resolve an absolute entry path and pass it explicitly to Quickshell. Scope launch, IPC, restart and shutdown to that path. Audit `reload.sh`, `launch-quickshell.py`, Hyprland autostart, clipboard watchers, keybindings, wallpaper helpers and post-install hooks. Use [Quickshell.shellPath()](https://quickshell.org/docs/v0.3.2/types/Quickshell/Quickshell/) for bundled files.
- Keep writable preferences, widgets, caches and secrets outside releases. Offer a one-time copy of recognized legacy settings. Keep the originals and never import credentials from the repository. Back up the external release selector before switching it atomically.

**Pass when** a root `shell.qml` and a sibling shell both survive install, update and rollback unchanged. Launching or reloading Dynamic You targets only its own instance.

### Phase 2 implementation

- `scripts/shell_release.py` stages outside Quickshell, checks content and permissions, and publishes with Linux `RENAME_NOREPLACE`. The installer stores ownership and release hashes separately in `$XDG_STATE_HOME/dynamic-you/install-history`. If a locally edited release no longer matches, the installer publishes a new one.
- `scripts/release_layout.py` adapts the staged assets, helpers and Hyprland session. The root checkout stays independently usable. Keep compatibility rules here until phase 3 moves those paths into the individual modules.
- `scripts/dynamic-you` is the installed launcher. Start it with `dynamic-you start`. Use `dynamic-you ipc call notch reloadShell` for a path-scoped reload. The installer only hands a running instance over during an update if the previous selected entry responds.
- `./install.sh --shell-only --no-deps --import-settings` imports existing user preferences and widgets only when missing. If another shell owns the namespace, the installer uses an unused numbered sibling. If the root itself is linked, installation stops before publication.
- `tests/test_shell_release.py` exercises real file operations in disposable homes and records the exact arguments sent to a stand-in Quickshell process. Graphical login and coexistence of runtime services still need phase 5 Wayland checks.

## Phase 3 · Modularize the shell one feature at a time

Keep the active root installation working throughout the migration. Build the new layout in an isolated copy and publish it through phase 2. Preserve public routes, IPC names and shortcuts.

| Proposed folder inside a release | Responsibility |
| --- | --- |
| `shell.qml` | Create the shell and connect the top-level components |
| `core/` | Paths, preferences, theme, motion, navigation and feature registration |
| `surfaces/` | Bar, notch, dock, desktop widgets and overlay windows |
| `components/` | Shared controls, icons, tooltips and typography |
| `services/` | Shared data, IPC, capture, notifications and system integrations |
| `features/<name>/` | Feature UI, local logic, helpers and tests |
| `assets/`, `scripts/` | Shared resources and cross-feature tools |

- Start with Screen Ruler, then Live Crop and Translation Lens. Move music, launcher, settings and the remaining features individually. Keep source files in the legacy installation intact. Maintain import compatibility until all callers migrate.
- Register a feature's name, route, icon, search terms, shortcut, dependencies and availability once. Use this information in the launcher, More Tools, shortcut guide and installer diagnostics. Verify bindings against the user's actual Hyprland configuration.
- Load panels on demand. Keep shared state independent of window lifetimes. Retain the active material preset and the existing wallpaper library at `~/Pictures/Wallpapers`.

**Pass when** each moved feature opens from every entry point, survives reload and passes its functional and visual checks before moving the next one. Check fractional scaling, monitor changes and idle resource use.

### Phase 3 implementation

- `quickshell/core/features.json` lists the 36 routed pages, secondary actions and overlays. `page` selects a lazy-loaded panel. `source` identifies a separate component such as settings or the ruler. `keywords` includes an action in launcher search. `section` and `order` place it in More Tools. The shortcut guide also searches these terms.
- `group` and optional `requires` refer to the dependency groups in `scripts/desktop_manifest.py`. Run `./install.sh --plan --json` to inspect `inventory.routes` and missing executables. A missing optional tool is advisory. Setting `enabled` to false hides an entry from the registry. Release staging rejects duplicate routes, duplicate shortcut IDs, unknown groups and missing targets.
- Edit page implementations under `quickshell/features/`. Existing imports under `modules/` forward to the new types. Keep the shared singletons at their original `qs` import paths and the reloadable player and Pocket state on the shell root. The notch window lives in `surfaces/NotchPanel.qml`, global shortcuts in `core/Shortcuts.qml` and the main IPC handlers in `services/ShellIpc.qml`.
- The two existing `toggleWallpaperEngineNotch` bindings open the radial picker. Super + W keeps its standard picker. Search for Translation Lens to use an existing live crop or select a region.
- Run `python3 -B -m unittest discover -s tests` at the repository root. From `quickshell/`, run `QT_QPA_PLATFORM=offscreen qmltestrunner -input tests` and repeat with `QT_SCALE_FACTOR=1.25`. On a disposable Hyprland session, verify shortcut dispatch, monitor handoff, idle CPU usage, capture and reload with the panel open before switching the daily driver.

## Phase 4 · Bootstrap the full Hyprland session

- Extend the existing Python bootstrap, package installation and service checks. Verify Arch, graphics, networking, available space and package compatibility first. Separate essentials from optional features so a failed plugin or OCR download cannot block login.
- Install and validate Hyprland, Quickshell and compatible Qt libraries, Wayland portals, authentication agent, audio, fonts, terminal, notifications, clipboard, screenshots, lock and idle tools. Configure networking, Bluetooth and power management only where applicable. Preserve working providers.
- Set up the selected theme and wallpaper, Skwd and the chosen app integrations. Offer extras such as HyprGlass, OCR language packs, KDE Connect and hardware-specific helpers. Report missing capabilities and give a retry command.
- On a clean system, create the Hyprland configuration and a login path. Offer SDDM when needed and preserve an existing display manager. On an existing setup, offer a separate Dynamic You session with its own Hyprland config. Keep monitor layouts, bindings, dotfiles and other autostarts untouched.
- Give each daemon one startup owner. Avoid duplicate bars, clipboard watchers, notification servers and shortcut registrations. Defer user-service activation to first login when no user bus exists. Always provide a terminal and a route back to the previous session.

**Pass when** a fresh Arch VM with no Hyprland or Quickshell boots through login into a usable desktop twice. Test startup with optional components unavailable and confirm the original session still works on a populated machine.

### Phase 4 implementation

- `scripts/desktop_bootstrap.py` handles Arch preflight, package groups, an isolated Qt import check and optional system login integration. The full profile uses a TTY launcher by default. The optional login entry delegates to each user’s launcher.
- `scripts/install.py` records the selected session layout and stock file hashes. Fresh installs use `hypr/`. Existing Hyprland configs stay in place and the parallel session uses `dynamic-you/hypr/`. The staged config goes through `Hyprland --verify-config` when Hyprland is available.
- `session/autostart.lua` invokes `session/startup.py` once per compositor instance. It checks the display for existing processes, imports the Wayland environment, starts the selected shell and coordinates clipboard, lock, authentication and wallpaper helpers. Systemd owns Skwd and the authentication agent.
- Run `python3 -B -m unittest discover -s tests` for temporary-home upgrades, simulated logins, provider preservation and optional dependency failures. The clean Arch VM boot and second graphical login remain outstanding. Check terminal access and lock/unlock on each boot, then test the original session on a populated machine.

## Phase 5 · Prove upgrades and recovery work

- Extend `--dry-run`, `--update` and `--rollback`. Add a proposed `--doctor` command to check versions, paths, imports, services, portals, bindings, theme assets and feature availability. Give actionable results for each failed check.
- Validate staged Hyprland Lua and QML before activation. Switch the external selector only after validation. On failed startup restore the prior selector and owned session settings. Leave all releases in place. Report system packages and service changes separately from file rollback.
- Run automated tests for a clean install, repeat install, legacy coexistence, naming collisions, symlinks, interrupted downloads, full disk, no user bus, failed first start, update and rollback. Compare phase 1 snapshots after every operation. Test actual login and interactive controls on Wayland.
- Publish a short install guide, recovery instructions usable from a TTY, supported versions and a tested feature matrix. Mark the full installer ready only when the clean and existing-desktop checks pass.

**Pass when** running the installer twice creates no duplicate services or release copies, every pre-existing Quickshell entry is preserved, and recovery returns to a working session without manual file repair.

### Phase 5 implementation

- `./install.sh --doctor` inspects the selected release or local checkout. Add `--json` for per-check results, fixes and feature availability.
- Preview and installation validate staged files. A running upgrade checks shell IPC before accepting the change. A deferred launch checks the new release on first start and can restore the previous selector and unchanged managed session files.
- File rollback reports system changes separately and retains release directories. See the [install and recovery guide](install-recovery.md) for TTY instructions and the verification matrix.
- Automated checks pass. The clean VM boots and existing-desktop graphical checks remain open before release.
