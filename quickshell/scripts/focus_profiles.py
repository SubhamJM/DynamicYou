"""Persist named app layouts and capture and restore individual windows."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

store = Path(os.getenv("XDG_STATE_HOME") or Path.home()/".local/state")/"dynamic-you/focus-profiles.json"


def load():
    return json.loads(store.read_text()) if store.exists() else []


def save(profiles):
    store.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=store.parent, delete=False) as tmp:
        json.dump(profiles, tmp, indent=2)
    os.replace(tmp.name, store)


def clients():
    windows = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], timeout=3))
    return sorted((w for w in windows if w["mapped"]), key=lambda w: w["focusHistoryID"])


def place(window, workspace):
    address = window["address"]
    if not re.fullmatch(r"0x[0-9a-fA-F]+", address):
        raise ValueError("Invalid window address")
    if window["workspace"]["name"] != str(workspace):
        command = f'hl.dsp.window.move({{window="address:{address}",workspace="{int(workspace)}",follow=false}})'
        subprocess.run(["hyprctl", "dispatch", command], check=True, stdout=subprocess.DEVNULL)


def names_for(app):
    key = app.get_id().removesuffix(".desktop").lower()
    return [key, (app.get_startup_wm_class() or "").lower(), key.split(".")[-1],
            app.get_name().lower()]


def identity(window):
    # Stable IDs are unique only within a compositor instance.
    instance = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    stable = window.get("stableId")
    return f"{instance}/{stable}" if instance and stable else ""


def capture(windows, applications):
    lookup = {}
    for app in applications:
        if not app.should_show() or not app.get_id():
            continue
        for rank, key in enumerate(names_for(app)):
            if key and (key not in lookup or rank < lookup[key][0]):
                lookup[key] = rank, app
    rows = []
    skipped = 0
    for w in windows:
        ws = w["workspace"].get("id", 0)
        if not (1 <= ws <= 999) or w.get("pinned"):
            skipped += 1
            continue
        entry = lookup.get(w["class"].lower()) or lookup.get(w["initialClass"].lower())
        if not entry:
            skipped += 1
            continue
        app = entry[1]
        icon = app.get_icon()
        rows.append(dict(id=app.get_id().removesuffix(".desktop"), name=app.get_name(),
                         icon=icon.to_string() if icon else "", ws=ws, window=identity(w)))
    return {"apps": sorted(rows, key=lambda row: row["ws"]), "skipped": skipped}


def assign(pending, available, used, errors):
    # Reserve live windows before a class fallback can take another row's window.
    for strategy in ("window", "workspace", "any"):
        for key, (row, names, app, pids) in list(pending.items()):
            for w in available:
                if w["address"] in used:
                    continue
                if "window" in row and (w.get("pinned") or w["workspace"].get("id", 0) <= 0):
                    continue
                if w["pid"] not in pids and not names.intersection((w["class"].lower(), w["initialClass"].lower())):
                    continue
                if strategy == "window" and (not row.get("window") or identity(w) != row["window"]):
                    continue
                if strategy == "workspace" and w["workspace"].get("id") != row["ws"]:
                    continue
                try:
                    place(w, row["ws"])
                except (OSError, subprocess.SubprocessError, ValueError):
                    errors.append(row["name"])
                used.add(w["address"])
                del pending[key]
                break


def run(rows):
    from gi.repository import Gio, GioUnix
    pending = {}
    windows = clients()
    used = set()
    errors = []
    for index, row in enumerate(rows):
        key = row["id"].removesuffix(".desktop")
        app = GioUnix.DesktopAppInfo.new(key + ".desktop")
        if not app:
            errors.append(row["name"])
            continue
        pending[index] = (row, set(filter(None, names_for(app))), app, set())

    assign(pending, windows, used, errors)
    for key, (row, names, app, pids) in list(pending.items()):
        context = Gio.AppLaunchContext()
        context.connect("launched", lambda ctx, info, data, ids=pids: ids.add(data.unpack().get("pid", -1)))
        try:
            app.launch([], context)
        except Exception:
            errors.append(row["name"])
            del pending[key]
    deadline = time.monotonic() + 12
    while pending and time.monotonic() < deadline:
        time.sleep(.25)
        assign(pending, clients(), used, errors)
    errors.extend(row["name"] for row, *_ in pending.values())
    if errors:
        subprocess.run(["notify-send", "Could not place these apps", ", ".join(errors)])


if __name__ == "__main__":
    action = sys.argv[1]
    if action == "capture":
        from gi.repository import Gio
        print(json.dumps(capture(clients(), Gio.AppInfo.get_all())))
    elif action == "load":
        print(json.dumps(load()))
    elif action == "save":
        save(json.loads(input()))
    elif action == "run":
        run(load()[int(sys.argv[2])]["apps"])
