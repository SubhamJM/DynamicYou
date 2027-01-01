"""Relocate legacy paths in the private staging tree only.

The live root checkout remains usable independently. As modules migrate in phase 3
these small compatibility rules can go away.
"""
import re
import shutil
from pathlib import Path

CONFIG = '(Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")'
LAUNCH = '"${XDG_BIN_HOME:-$HOME/.local/bin}/dynamic-you"'
HELPERS = ("screenshot.sh", "lock-screen.sh", "apply-theme.sh", "init-wallpaper.sh",
           "apply-kde-theme.py", "apply-pixel-cursor.py", "osd-control.sh")


def edit(path, *pairs):
    text = path.read_text()
    for old, new in pairs:
        if old not in text:
            raise ValueError(f"Release path rule no longer matches {path.name}: {old}")
        text = text.replace(old, new)
    path.write_text(text)


def relocate_qml(path):
    text = original = path.read_text()
    # Asset paths belong to the instance. Mutable JSON belongs to the user.
    for base in ('Quickshell.env("HOME")', '(Quickshell.env("HOME") || "")', 'root.home', 'home'):
        text = re.sub(re.escape(base) + r' \+ "/\.config/quickshell/((?:scripts|modules)/[^"]+)"',
                      r'Quickshell.shellPath("\1")', text)
        text = re.sub(re.escape(base) + r' \+ "/\.config/quickshell/(?:lucidprefs|lucidbar)/([^"]+)"',
                      CONFIG + r' + "/dynamic-you/\1"', text)
    text = text.replace('"qs", "ipc", "call"', '"qs", "ipc", "-p", Quickshell.shellPath("shell.qml"), "call"')
    text = text.replace('qs ipc call ', r'qs ipc -p \"$DYNAMIC_YOU_ROOT/shell.qml\" call ')
    text = text.replace('~/.config/quickshell/lucidprefs', '~/.config/dynamic-you')
    if text != original:
        path.write_text(text)


def adapt_release(shell, repo):
    scripts = shell / "scripts"
    shutil.copy2(repo / "scripts/session_health.py", scripts / "session_health.py")
    shutil.copy2(repo / "session/startup.py", scripts / "startup.py")
    for name in HELPERS:
        shutil.copy2(repo / "hypr/scripts" / name, scripts / name)
    for path in shell.rglob("*.qml"):
        relocate_qml(path)
    # The login helper detects a pre-existing notification owner on the user bus.
    edit(shell / "shell.qml",
         ("    NotificationServer {\n        id: notifServer",
          '    LazyLoader {\n        active: Quickshell.env("DYNAMIC_YOU_EXTERNAL_NOTIFICATIONS") !== "1"\n        NotificationServer {\n        id: notifServer'),
         ("    readonly property bool isDashMode:", "    }\n\n    readonly property bool isDashMode:"))
    edit(shell / "NotchConfig.qml",
         ('var localPath = Qt.resolvedUrl("scripts").toString().replace(/^file:\\/\\//, "");', ''),
         ('return (localPath && localPath.length > 0) ? localPath : ((Quickshell.env("HOME") || "") + "/.config/quickshell/scripts");',
          'return Quickshell.shellPath("scripts");'))
    edit(shell / "Theme.qml",
         ("os.path.expanduser('~/.config/quickshell/scripts')", "sys.argv[2]"),
         ("os.path.expanduser('~/.config/quickshell/scripts/apply_wallpaper.sh')", "os.path.join(sys.argv[2], 'apply_wallpaper.sh')"),
         ('            trans\n        ];\n        wallTestProc', '            trans, Quickshell.shellPath("scripts")\n        ];\n        wallTestProc'),
         ('configDir + "/hypr/scripts/apply-theme.sh"', 'Quickshell.shellPath("scripts/apply-theme.sh")'))
    modules = shell / "modules"
    for module in ("lucidbt", "lucidwifi", "lucidlauncher"):
        edit(modules / module / "Theme.qml",
             (f'Quickshell.shellPath("modules/{module}/prefs.json")', CONFIG + ' + "/dynamic-you/prefs.json"'))
    edit(modules / "matusnip/ScreenSnip.qml",
         ('(Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/scripts/export_snip.py"',
          'Quickshell.shellPath("scripts/export_snip.py")'))
    edit(modules / "CavaProcess.qml",
         ('Qt.resolvedUrl("../scripts/cava_runner.sh").toString().replace(/^file:\\/\\//, "") || (Quickshell.shellPath("scripts/cava_runner.sh"))',
          'Quickshell.shellPath("scripts/cava_runner.sh")'))
    edit(shell / "core/FeatureRegistry.qml", (CONFIG + ' + "/hypr/scripts/screenshot.sh"', 'Quickshell.shellPath("scripts/screenshot.sh")'))
    edit(shell / "features/lockscreen/ThemeWallpaperSelector.qml",
         ('$HOME/.config/hypr/scripts/apply-theme.sh', '$DYNAMIC_YOU_ROOT/scripts/apply-theme.sh'),
         ('Quickshell.env("HOME") + "/.config/hypr/scripts/lock-screen.sh"', 'Quickshell.shellPath("scripts/lock-screen.sh")'))
    edit(shell / "features/settings/SettingsWindow.qml",
         ('["bash", "-c", "quickshell kill && sleep 0.4 && quickshell -d &"]',
          '["bash", Quickshell.shellPath("reload.sh"), "--restart"]'))
    edit(modules / "pixiv/PixivWorker.qml", ('~/.config/quickshell/scripts/setup-pixiv.sh', 'dynamic-you script setup-pixiv.sh'))
    # Legacy optional service paths may not fall back to another installed shell.
    for service in ("LocalSend", "ShellUpdates", "SearchRegistry"):
        path = shell / f"services/{service}.qml"
        text = path.read_text().replace("/quickshell/ii", "/dynamic-you/ii")
        path.write_text(text)
    edit(shell / "reload.sh", ('config="$HOME/.config/quickshell/shell.qml"',
                              'config="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/shell.qml"'))
    edit(scripts / "launch-quickshell.py",
         ('    configure_egl()','''    configure_egl()
    root = Path(__file__).resolve().parents[1]
    os.environ["DYNAMIC_YOU_ROOT"] = str(root)
    os.environ["PYTHONDONTWRITEBYTECODE"] = "1"
    if "-p" not in sys.argv and "--path" not in sys.argv:
        sys.argv[1:1] = ["-p", str(root / "shell.qml")]'''))
    for name in ("vpn_manager.py", "utilities_store.py"):
        edit(scripts / name, ('os.path.expanduser("~/.config/quickshell")',
                              'os.path.join(os.getenv("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "dynamic-you")'))
    edit(scripts / "keybinds_parser.py",
         ('os.path.expanduser("~/.config/hypr/modules/keybinds.lua")',
          'os.path.join(os.getenv("DYNAMIC_YOU_HYPR_DIR") or os.path.join(os.getenv("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "hypr"), "modules/keybinds.lua")'))
    edit(scripts / "more_shortcuts.py",
         ('Path(os.getenv("XDG_CONFIG_HOME") or Path.home()/".config")/"hypr/modules/keybinds.lua"',
          'Path(os.getenv("DYNAMIC_YOU_HYPR_DIR") or Path(os.getenv("XDG_CONFIG_HOME") or Path.home()/".config")/"hypr")/"modules/keybinds.lua"'))
    edit(scripts / "lock-screen.sh", ("    exec hyprlock", '    if [[ -n "$DYNAMIC_YOU_HYPR_DIR" ]]; then exec hyprlock -c "$DYNAMIC_YOU_HYPR_DIR/hyprlock.conf"; fi\n    exec hyprlock'))
    edit(scripts / "skwd_catalog.py", ("quickshell/lucidprefs/prefs.json", "dynamic-you/prefs.json"))
    edit(scripts / "hotspot_manager.py", ("quickshell/hotspot.json", "dynamic-you/hotspot.json"))
    edit(scripts / "matugen/update.py", ('CONFIG / "quickshell/scripts/matugen"',
         'CONFIG / "quickshell" / (CONFIG / "dynamic-you/current").read_text().strip() / "scripts/matugen"'))
    for file in scripts.glob("*.sh"):
        text = file.read_text()
        text = text.replace('qs ipc call ', 'qs ipc -p "$DYNAMIC_YOU_ROOT/shell.qml" call ')
        for prefix in ("$config/quickshell", "$CONFIG_DIR/quickshell", "$CONFIG_DIR/hypr", "$HOME/.config/hypr"):
            text = text.replace(prefix + "/scripts/", "$DYNAMIC_YOU_ROOT/scripts/")
        if "$DYNAMIC_YOU_ROOT" in text:
            first, rest = text.split("\n", 1)
            file.write_text(first + '\nDYNAMIC_YOU_ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"\n' + rest)


def adapt_session(hypr, separate=False, glass=True):
    """Bind session entry points to the external selector, never to the default shell."""
    modules = hypr / "modules"
    startup = (Path(__file__).resolve().parents[1] / "session/autostart.lua").read_text()
    (modules / "autostart.lua").write_text(startup.replace("@SESSION@", "dynamic-you/hypr" if separate else "hypr"))
    edit(hypr / "hypridle.conf", ("~/.config/hypr/scripts/lock-screen.sh", LAUNCH + " script lock-screen.sh"))
    if not glass:
        edit(modules / "windowrules.lua", ('local hg_file = io.open(hyprglass_so, "r")', "local hg_file = nil"))
    edit(modules / "windowrules.lua", ("/quickshell/lucidprefs/prefs.json", "/dynamic-you/prefs.json"))
    for name in ("keybinds.lua", "gestures.lua"):
        path = modules / name
        command = LAUNCH.replace('"', r'\"')
        text = path.read_text().replace('~/.config/quickshell/reload.sh', command + ' reload')
        for quote in ("'", '"'):
            text = text.replace('os.getenv("HOME") .. ' + quote + '/.config/hypr/scripts/',
                                quote + command + ' script ')
        text = text.replace('~/.config/hypr/scripts/', command + ' script ')
        path.write_text(text.replace('qs ipc call ', command + ' ipc call '))
    for name in HELPERS:
        if name.endswith(".sh"):
            helper = hypr / "scripts" / name
            helper.write_text(f'#!/bin/bash\nexec {LAUNCH} script {name} "$@"\n')


def adapt_scripts(folder):
    edit(folder / "screenshot.sh",
         ('if [ -f "${HOME}/.config/quickshell/scripts/screenshot_hub.sh" ]; then', f'if [ -x {LAUNCH} ]; then'),
         ('bash "${HOME}/.config/quickshell/scripts/screenshot_hub.sh"', LAUNCH + ' script screenshot_hub.sh'))
    for target, name in (("hotspot.sh", "hotspot_manager.py"), ("osd-control.sh", "osd-control.sh")):
        (folder / target).write_text(f'#!/bin/bash\nexec {LAUNCH} script {name} "$@"\n')
