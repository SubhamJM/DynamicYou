"""Read-only planning. Do not run package managers, user scripts or service probes."""
import json
from pathlib import Path
import re
import shutil
import stat
import sys

from shell_release import Releases
from feature_catalog import read_catalog
from desktop_manifest import BROWSERS, FEATURES, SKWD
import desktop_bootstrap as bootstrap

# Use the same parser as the shortcuts panel, without starting a shell session.
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "quickshell/scripts"))
from keybinds_parser import normalize_key_combo, parse_hypr_lua


def path_kind(path):
    """Classify the first obstruction without traversing a symlink, even a broken one."""
    for entry in (*reversed(path.parents), path):
        try:
            mode = entry.lstat().st_mode
        except FileNotFoundError:
            return "absent"
        except OSError:
            return "inaccessible"
        if stat.S_ISLNK(mode):
            return "symlink" if entry == path else "linked parent"
        if not stat.S_ISDIR(mode):
            return "file" if entry == path and stat.S_ISREG(mode) else "blocked"
    return "directory"


def inventory(root, bindings):
    shell = root / "quickshell"
    entries = read_catalog(shell)
    registered = set()
    for file in (shell / "shell.qml", shell / "core/Shortcuts.qml", shell / "modules/Pocket.qml"):
        registered.update(re.findall(r'GlobalShortcut\s*\{\s*name:\s*"([^"]+)"', file.read_text()))
    features = {name: dict(spec, sources=list(spec["sources"]), routes=[], actions=[], shortcuts=[],
                           missing_tools=[tool for tool in spec["executables"] if not shutil.which(tool)])
                for name, spec in FEATURES.items()}
    issues = []
    owners = {}
    for entry in entries:
        name = entry["group"]
        group = features[name]
        group["routes"].append(entry["route"])
        for key in ("page", "source"):
            if key in entry:
                group["sources"].append("quickshell/" + entry[key])
        for action in entry.get("shortcuts", []):
            if ":" not in action:
                owners[action] = name
                group["actions"].append(action)
        dependencies = [name, *entry.get("requires", [])]
        entry["missing_tools"] = sorted({tool for dep in dependencies for tool in features[dep]["missing_tools"]})
        entry["enabled"] = entry.get("enabled", True)
    for feature in features.values():
        for path in feature["sources"]:
            if not (root / path).is_file():
                issues.append(f"Missing source {path}")
    for action in sorted(owners.keys() - registered):
        issues.append(f"Unregistered shortcut {action}")
    for action in sorted(registered - owners.keys()):
        issues.append(f"Unlisted global shortcut {action}")

    keys = []
    for bind in bindings:
        command = bind["cmd"]
        match = re.search(r'quickshell:(\w+)', command)
        cycle = re.search(r'cycleWindow\("(Next|Prev)"\)', command)
        action = match[1] if match else "cycleWindow" + cycle[1] if cycle else None
        item = {"key": bind["key"], "line": bind["lineNum"], "description": bind["desc"], "action": action}
        keys.append(item)
        if action:
            if action not in registered:
                issues.append(f'{bind["key"]} targets {action} with no matching registration')
            if action in owners:
                features[owners[action]]["shortcuts"].append(bind["key"])
    lua = root / "hypr/hyprland.lua"
    modules = re.findall(r'require\("modules\.(\w+)"\)', lua.read_text())
    for name in modules:
        if not (root / f"hypr/modules/{name}.lua").is_file():
            issues.append(f"Missing Hyprland module {name}")
    startup = [line.strip() for line in (root / "session/autostart.lua").read_text().splitlines()
               if line.strip().startswith("hl.exec_cmd(")]
    # Limit to maintained sources. Skip archived trees and the qs -> . import alias.
    path_users = {}
    for folder in ("quickshell", "quickshell/modules", "quickshell/services", "quickshell/scripts",
                   "quickshell/core", "quickshell/components", "quickshell/surfaces",
                   *(str(p.relative_to(root)) for p in (shell / "features").iterdir() if p.is_dir()),
                   "hypr/modules", "hypr/scripts", "scripts", "session"):
        for file in sorted((root / folder).iterdir()):
            if file.is_symlink() or file.suffix not in (".qml", ".js", ".py", ".sh", ".lua"):
                continue
            if file.name in ("desktop_plan.py", "desktop_manifest.py"):
                continue
            hits = [i for i, line in enumerate(file.read_text(errors="replace").splitlines(), 1)
                    if "/quickshell/" in line or ".config/quickshell" in line]
            if hits:
                path_users[str(file.relative_to(root))] = hits
    return {"features": features, "routes": entries, "shortcuts": keys, "hyprland_modules": modules,
            "path_review": path_users,
            "autostart": startup, "issues": issues}


def existing_shortcuts(config, bindings):
    path = config / "hypr/modules/keybinds.lua"
    if path_kind(path) != "file":
        return [], []

    def commands(rows):
        actions = {}
        for bind in rows:
            key = normalize_key_combo(bind["key"])[0]
            actions.setdefault(key, set()).add(bind["cmd"])
        return actions

    # Compare parsed actions locally. Never evaluate Lua or print personal commands.
    local = commands(parse_hypr_lua(path))
    shipped = commands(bindings)
    common = sorted(local.keys() & shipped.keys())
    return common, [key for key in common if local[key] != shipped[key]]


def dependencies(profile, selected, browser, args):
    if not args.deps:
        return {"arch": [], "aur": [], "services": []}
    full = profile == "full"
    arch = bootstrap.packages(full, args.extra_set, args.languages, selected, browser)
    aur = list(SKWD) if "skwd" in args.extra_set else []
    services = []
    if full:
        if browser:
            aur.append(BROWSERS[browser][1])
        services.append("NetworkManager.service if no other network provider")
        if args.login == "sddm":
            arch.add("sddm")
            services.append("sddm.service only without another display manager")
        for name, unit in (("battery", "dynamic-you-battery-limit"), ("power", "power-profiles-daemon"),
                           ("bluetooth", "bluetooth"), ("skwd", "skwd-walld")):
            if name in args.extra_set:
                services.append(unit + ".service where applicable")
    return {"arch": sorted(arch), "aur": sorted(aur), "services": services}


def build(root, config, data, bin_dir, state, changes, args, selected, browser):
    qs = config / "quickshell"
    hypr = config / "hypr"
    existing = [path for path in (qs, hypr, config / "dynamic-you") if path_kind(path) != "absent"]
    releases = Releases(config, state, bin_dir)
    issue = None
    owned = {}
    try:
        releases.validate()
        if releases.current.exists():
            owned = releases.ownership()
    except (OSError, ValueError, RuntimeError) as exc:
        issue = str(exc)
    profile = args.profile
    if profile == "auto":
        profile = owned.get("profile", "shell-only" if existing else "full")
    bindings = parse_hypr_lua(root / "hypr/modules/keybinds.lua")
    catalog = inventory(root, bindings)
    report = {"preview_only": True, "profile": profile, "detected": [str(p) for p in existing],
              "files": [], "conflicts": [], "inventory": catalog,
              "dependencies": dependencies(profile, selected, browser, args),
              "app_colors": [app for app, enabled in selected.items() if enabled],
              "browser": browser, "shell_scale": args.shell_scale}

    if profile == "full":
        report["session"] = {"path": str(config / ("dynamic-you/hypr" if args.separate else "hypr")),
                             "login": args.login, "theme": args.theme or "Afterglow",
                             "extras": sorted(args.extra_set)}

    def record(path, preserve=False):
        kind = path_kind(path)
        action = "keep" if preserve else "add" if kind == "absent" else "backup + replace"
        report["files"].append({"path": str(path), "action": action, "kind": kind})
        if not preserve and kind != "absent":
            report["conflicts"].append(f"Occupied {kind} at {path}. Review the replacement with --dry-run.")

    if path_kind(qs) == "directory":
        try:
            for child in sorted(qs.iterdir()):
                record(child, preserve=True)
        except OSError:
            report["conflicts"].append(f"Could not list {qs}. Check permissions before installation.")
        if path_kind(qs / "shell.qml") != "absent":
            report["conflicts"].append("Root shell detected. Launch Dynamic You by explicit entry path.")
    elif path_kind(qs) != "absent":
        record(qs, preserve=True)
    requested = qs / "dynamic-you"
    if issue:
        for path in (releases.current, releases.history, releases.launcher):
            record(path, preserve=True)
        report["conflicts"].append(f"Cannot claim {requested}. {issue}")
    else:
        namespace = releases.namespace()
        if namespace != requested:
            report["conflicts"].append(f"Cannot claim {requested}. Using {namespace} instead.")
        record(namespace / "releases/<release-id>")
        for path in (releases.current, releases.history, releases.launcher):
            kind = path_kind(path)
            report["files"].append({"path": str(path), "action": "add" if kind == "absent" else "manage", "kind": kind})
        if args.import_settings:
            for name in ("prefs.json", "widgets.json"):
                if path_kind(qs / "lucidprefs" / name) == "file":
                    record(releases.current.parent / name)
    for path in (data / "fonts/dynamic-you", config / "active-theme", config / "themes"):
        record(path, preserve=path_kind(path) != "absent")
    if path_kind(hypr) != "absent":
        record(hypr, preserve=profile == "shell-only" or args.separate)
        if profile == "full" and args.separate:
            report["conflicts"].append("Existing Hyprland config preserved. Dynamic You uses a separate session.")
        startup = hypr / "modules/autostart.lua"
        if path_kind(startup) == "file" and "quickshell" in startup.read_text(errors="replace"):
            report["conflicts"].append("Existing Quickshell autostart. Avoid duplicate shell and clipboard watchers.")
    if profile == "full":
        if not args.separate and path_kind(hypr) == "absent":
            record(hypr)
        for change in changes:
            if change.target not in (qs, hypr, config / "active-theme", config / "themes", data / "fonts/dynamic-you"):
                record(change.target, preserve=change.action == "keep")
    if args.shell_scale is not None and profile == "shell-only":
        record(config / "dynamic-you/shell-scale")
    try:
        shared, different = existing_shortcuts(config, bindings)
    except (OSError, ValueError, IndexError, re.error) as exc:
        shared, different = [], []
        report["conflicts"].append(f"Could not compare the existing Lua shortcuts ({type(exc).__name__}).")
    report["shared_keys"] = shared
    report["different_bindings"] = different
    if different:
        report["conflicts"].append("Different actions on shared keys · " + ", ".join(different))
    return report


def show(report, as_json):
    if as_json:
        print(json.dumps(report, indent=2))
        return
    print(f"Dynamic You · {report['profile']} · additive installation preview")
    print("No files, packages or services will change. Existing Quickshell entries stay untouched.")
    if report["profile"] == "shell-only":
        print("Uses your existing Hyprland session. No autostart or keybinding changes.")
    if "session" in report:
        print(f"Hyprland · {report['session']['path']} · {report['session']['login']}")
    print("App colors · " + (", ".join(report["app_colors"]) or "none"))
    preserved = [f for f in report["files"] if f["action"] == "keep" and
                 Path(f["path"]).parent.name == "quickshell"]
    if preserved:
        print(f"  keep  {Path(preserved[0]['path']).parent} ({len(preserved)} existing entries, see --json)")
    for f in report["files"]:
        if f in preserved:
            continue
        print(f"  {f['action']:5} {f['path']}" + (f" ({f['kind']})" if f["kind"] != "absent" else ""))
    for group, items in report["dependencies"].items():
        print(f"  {group.upper()} candidates · " + (", ".join(items) or "none"))
    for issue in report["conflicts"]:
        print(f"  Review · {issue}")
    if report["shared_keys"]:
        print(f"  {len(report['shared_keys'])} shared combinations, "
              f"{len(report['different_bindings'])} different parsed actions. See --json for keys.")
    catalog = report["inventory"]
    print(f"Inventory · {len(catalog['features'])} feature groups, {len(catalog['shortcuts'])} bindings, "
          f"{len(catalog['autostart'])} startup commands")
    print(f"Path review · {len(catalog['path_review'])} files reference the Quickshell directory")
    for issue in catalog["issues"]:
        print(f"  Audit · {issue}")
