"""Inspect a selected Dynamic You release without activating it or changing services."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

from desktop_bootstrap import check_imports
from desktop_checks import qt_tool, validate_lua, validate_palette, validate_qml
from desktop_manifest import FEATURES
from feature_catalog import read_catalog
from session_health import ready
from shell_release import fingerprint

RETRY = "./install.sh --update --no-pull --no-deps"
REPAIR = "./install.sh --deps --update --no-pull"


def query(*cmd):
    try:
        result = subprocess.run(cmd, text=True, capture_output=True, timeout=4)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return (result.stdout or result.stderr).strip() if not result.returncode else ""


def diagnose(root, config, data, releases):
    checks, features = [], []

    def add(name, detail, fix="", *, warning=False):
        checks.append(dict(name=name, detail=detail, fix=fix,
                           status=("warn" if warning else "fail") if fix else "ok"))

    def check(name, test, fix):
        try:
            detail = test()
            add(name, str(detail or "Available"))
            return detail
        except (OSError, RuntimeError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
            add(name, str(error).splitlines()[0][:220] if str(error) else "Invalid data", fix)
            return None

    release = None
    owned = {}
    try:
        releases.validate()
        release = releases.selected()
        owned = releases.ownership()
        if not release:
            add("Selection", "No standalone release. Checking the checkout.",
                "Preview installation with ./install.sh --plan", warning=True)
        elif not release.is_dir():
            add("Selection", f"Missing release {release}", RETRY)
            release = None
        else:
            add("Selection", str(release))
            expected = owned["releases"][str(release.relative_to(releases.qs))]
            def verify_files():
                if fingerprint(release) != expected:
                    raise ValueError("Installed content differs from its recorded fingerprint")
                return "Matches the recorded fingerprint"
            check("Release files", verify_files, RETRY)
            if not os.access(releases.launcher, os.X_OK):
                add("Launcher", "Missing or not executable", RETRY)
            if owned.get("trial"):
                add("First start", "Waiting for a successful startup check",
                    "Start Dynamic You in its Wayland session", warning=True)
    except (OSError, RuntimeError, ValueError, KeyError, TypeError) as error:
        add("Selection", str(error), "Inspect the selector and ownership record with ./install.sh --plan")
    shell = release or root / "quickshell"
    for name, args, minimum in (
        ("Quickshell", ("qs", "--version"), (0, 3, 2)),
        ("Hyprland", ("Hyprland", "--version"), (0, 55, 0)),
        ("Qt", (qt_tool("qtpaths") or "qtpaths6", "--qt-version"), (6, 0, 0)),
    ):
        version = re.search(r"(\d+)\.(\d+)\.(\d+)", query(*args))
        supported = version and tuple(map(int, version.groups())) >= minimum
        add(name, version[0] if version else "Version unavailable",
            "" if supported else "Update the desktop packages and check PATH. Run " + REPAIR)
    check("Qt and Quickshell imports", check_imports, "Install matching Qt and Quickshell builds. Run " + REPAIR)
    count = check("QML sources", lambda: validate_qml(shell), "Check Qt 6 declarative tools and run " + RETRY)
    if count:
        checks[-1]["detail"] = f"{count} files parsed"
    settings = config / "dynamic-you/install.json"
    prefs = {}
    if settings.is_file():
        def read_settings():
            value = json.loads(settings.read_text())
            if not isinstance(value, dict):
                raise ValueError("Expected a JSON settings object")
            prefs.update(value)
        check("Settings", read_settings, "Review " + str(settings))
    session = config / ("dynamic-you/hypr" if prefs.get("sessionLayout") == "separate" else "hypr")
    if owned.get("profile") == "full":
        check("Session Lua", lambda: f"{validate_lua(session)} modules parsed",
              "Review the Lua files under " + str(session))
    catalog = []
    def load_catalog():
        catalog.extend(read_catalog(shell))
        return f"{len(catalog)} routes"
    if check("Catalog", load_catalog, RETRY):
        for item in catalog:
            groups = [item["group"], *item.get("requires", [])]
            missing = sorted({tool for group in groups for tool in FEATURES[group]["executables"]
                              if not shutil.which(tool)})
            features.append(dict(route=item["route"], title=item["title"], missing=missing,
                                 enabled=item.get("enabled", True),
                                 fix=REPAIR if missing else ""))
        missing = sorted({name for feature in features for name in feature["missing"]})
        add("Feature tools", "Missing " + ", ".join(missing) if missing else f"{len(catalog)} routes checked",
            REPAIR if missing else "", warning=True)
    bindings = session / "modules/keybinds.lua"
    if bindings.is_file():
        def binding_check():
            from desktop_plan import parse_hypr_lua
            rows = parse_hypr_lua(bindings)
            registered = set()
            for source in ("shell.qml", "core/Shortcuts.qml", "modules/Pocket.qml"):
                registered.update(re.findall(r'GlobalShortcut\s*\{\s*name:\s*"(\w+)"', (shell / source).read_text()))
            bad = [str(row["lineNum"]) for row in rows for action in re.findall(r"quickshell:(\w+)", row["cmd"])
                   if action not in registered]
            if bad:
                raise ValueError("Unknown shortcut targets on lines " + ", ".join(bad))
            if not rows:
                raise ValueError("No parsed Hyprland bindings")
            return f"{len(rows)} bindings checked"
        check("Keybindings", binding_check, f"Review {bindings}")
    else:
        add("Keybindings", "No Lua binding file", "Check your own bindings or use --separate-session",
            warning=owned.get("profile") != "full")
    if release:
        theme = config / "active-theme"
        check("Material palette", lambda: validate_palette(theme / "material.json"), "Select a preset in Themes")
        if not (data / "fonts/dynamic-you/MaterialSymbolsRounded.ttf").is_file():
            add("Icon font", "Missing Material Symbols", "Restore the Dynamic You font directory and run fc-cache", warning=True)
        if not (theme / "current-wallpaper").is_file():
            add("Wallpaper", "No readable active wallpaper", "Choose an image from ~/Pictures/Wallpapers", warning=True)
        online = bool(os.getenv("WAYLAND_DISPLAY")) and ready(release)
        add("Shell IPC", "Responding" if online else "Not reachable on this display",
            "" if online else "Run dynamic-you start inside Hyprland", warning=True)
    for portal in ("gtk", "hyprland"):
        path = Path("/usr/share/xdg-desktop-portal/portals") / (portal + ".portal")
        add("Portal " + portal, "Installed" if path.is_file() else "Missing",
            "" if path.is_file() else f"Install xdg-desktop-portal-{portal}")
    if query("systemctl", "--user", "show", "-p", "Version", "--value"):
        units = ["pipewire", "wireplumber", "xdg-desktop-portal", "xdg-desktop-portal-hyprland"]
        if owned.get("profile") == "full":
            units.append("hyprpolkitagent")
            if isinstance(prefs.get("extras"), list) and "skwd" in prefs["extras"]:
                units.append("skwd-walld")
        for name in units:
            running = query("systemctl", "--user", "is-active", name + ".service") == "active"
            add(name, "Active" if running else "Inactive or unavailable",
                "" if running else "Check systemctl --user status " + name + ".service", warning=True)
    else:
        add("User services", "No accessible user bus", "Check again inside your graphical session", warning=True)
    return {"checks": checks, "features": features,
            "failures": sum(item["status"] == "fail" for item in checks),
            "warnings": sum(item["status"] == "warn" for item in checks)}


def show(report, as_json):
    if as_json:
        print(json.dumps(report, indent=2))
    else:
        for item in report["checks"]:
            print(f"{item['status'].upper():4}  {item['name']} · {item['detail']}")
            if item["fix"]:
                print("      " + item["fix"])
        print(f"{report['failures']} failures, {report['warnings']} warnings")
    return int(bool(report["failures"]))
