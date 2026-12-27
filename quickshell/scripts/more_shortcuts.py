"""Map Lua's opaque Hyprland dispatcher IDs to active shell shortcuts."""
import json
import os
from pathlib import Path
import re
import subprocess

from keybinds_parser import normalize_key_combo, parse_hypr_lua

MODS = [(64, "SUPER"), (4, "CONTROL"), (8, "ALT"), (1, "SHIFT")]
LABELS = {"SUPER":"Super", "CONTROL":"Ctrl", "ALT":"Alt", "SHIFT":"Shift",
          "slash":"/", "TAB":"Tab", "grave":"`", "RETURN":"Enter"}


def action(command):
    match = re.search(r"quickshell:(\w+)", command)
    if match:
        return match[1]
    match = re.search(r"screenshot\.sh\s+(\w+)", command)
    if match:
        return "capture:" + match[1]
    match = re.search(r"ipc\s+call\s+notch\s+(switchMode|openClockTab)\s+(\w+)", command)
    if match:
        return ("calendar/" if match[1] == "openClockTab" else "") + match[2]
    return ""


def shortcuts(config, live):
    sources = {}
    for bind in config:
        line = bind.get("rawLine", "")
        name = action(line)
        if name:
            kind = "global" if "dsp.global" in line else "exec_cmd"
            sources[normalize_key_combo(bind["key"])[0], kind] = name
    result = {}
    for bind in live:
        if bind.get("release") or bind.get("submap") or not bind.get("key"):
            continue
        mods = [label for bit, label in MODS if bind["modmask"] & bit]
        combo, tokens = normalize_key_combo("+".join(mods + [bind["key"]]))
        kind = bind["dispatcher"].removeprefix("HL.Dispatcher(").removesuffix(")")
        name = action(bind["arg"])
        if not name and bind["arg"].isdigit():
            name = sources.get((combo, kind))
        if name:
            label = " + ".join(LABELS.get(t, t) for t in tokens)
            group = result.setdefault(name, [])
            if label not in group:
                group.append(label)
    return result


if __name__ == "__main__":
    path = Path(os.getenv("XDG_CONFIG_HOME") or Path.home()/".config")/"hypr/modules/keybinds.lua"
    binds = json.loads(subprocess.check_output(["hyprctl", "-j", "binds"], timeout=2))
    print(json.dumps(shortcuts(parse_hypr_lua(path), binds)))
