"""Persist named app layouts and place one window per desktop entry."""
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
    windows = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"]))
    return sorted((w for w in windows if w["mapped"]), key=lambda w: w["focusHistoryID"])


def place(window, workspace):
    address = window["address"]
    if not re.fullmatch(r"0x[0-9a-fA-F]+", address):
        raise ValueError("Invalid window address")
    if window["workspace"]["name"] != str(workspace):
        command = f'hl.dsp.window.move({{window="address:{address}",workspace="{int(workspace)}",follow=false}})'
        subprocess.run(["hyprctl", "dispatch", command], check=True, stdout=subprocess.DEVNULL)


def run(rows):
    from gi.repository import Gio, GioUnix
    pending = {}
    windows = clients()
    used = set()
    errors = []
    for row in rows:
        key = row["id"].removesuffix(".desktop")
        app = GioUnix.DesktopAppInfo.new(key + ".desktop")
        if not app:
            errors.append(row["name"])
            continue
        names = {key.lower(), key.split(".")[-1].lower(), app.get_name().lower()}
        if app.get_startup_wm_class():
            names.add(app.get_startup_wm_class().lower())
        pending[key] = (row, names, app, set())

    def assign(available):
        for key, (row, names, app, pids) in list(pending.items()):
            for w in available:
                if w["address"] in used:
                    continue
                if w["pid"] in pids or names.intersection((w["class"].lower(), w["initialClass"].lower())):
                    place(w, row["ws"])
                    used.add(w["address"])
                    del pending[key]
                    break

    assign(windows)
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
        assign(clients())
    errors.extend(row["name"] for row, *_ in pending.values())
    if errors:
        subprocess.run(["notify-send", "Could not place these apps", ", ".join(errors)])


if __name__ == "__main__":
    action = sys.argv[1]
    if action == "load":
        print(json.dumps(load()))
    elif action == "save":
        save(json.loads(input()))
    elif action == "run":
        run(load()[int(sys.argv[2])]["apps"])
