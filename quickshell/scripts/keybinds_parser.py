#!/usr/bin/env python3
import os
import re
import sys
import json
import shutil
import tempfile
import argparse
import subprocess

SPECIAL_KEYS = {
    "RETURN": "RETURN",
    "ENTER": "RETURN",
    "SPACE": "Space",
    "SLASH": "slash",
    "/": "slash",
    "GRAVE": "grave",
    "`": "grave",
    "TILDE": "grave",
    "TAB": "TAB",
    "ESCAPE": "Escape",
    "ESC": "Escape",
    "PRINT": "Print",
    "PRINTSCREEN": "Print",
    "LEFT": "left",
    "RIGHT": "right",
    "UP": "up",
    "DOWN": "down",
    "BACKSPACE": "BackSpace",
    "DELETE": "Delete",
    "DEL": "Delete",
    "HOME": "Home",
    "END": "End",
    "PAGEUP": "Prior",
    "PAGEDOWN": "Next"
}

def normalize_key_combo(combo):
    raw_tokens = [t.strip() for t in combo.replace("+", " ").split() if t.strip()]
    mods = []
    keys = []
    for t in raw_tokens:
        tu = t.upper()
        if tu in ("SUPER", "WIN", "CMD", "MOD4", "MAINMOD"):
            mods.append("SUPER")
        elif tu in ("SHIFT", "SHFT"):
            mods.append("SHIFT")
        elif tu in ("CTRL", "CONTROL"):
            mods.append("CONTROL")
        elif tu in ("ALT", "MOD1"):
            mods.append("ALT")
        elif tu in SPECIAL_KEYS:
            keys.append(SPECIAL_KEYS[tu])
        elif len(t) == 1:
            keys.append(t.upper())
        elif t.lower().startswith("f") and t[1:].isdigit():
            keys.append(t.upper())
        else:
            keys.append(t)

    ordered_mods = []
    for m in ["SUPER", "CONTROL", "ALT", "SHIFT"]:
        if m in mods and m not in ordered_mods:
            ordered_mods.append(m)

    all_tokens = ordered_mods + keys
    return " + ".join(all_tokens), all_tokens

def loop_rows(source):
    """Read the static tables used by scrolling_keys without evaluating Lua."""
    tables = {}
    for name, body in re.findall(r'local\s+(\w+)\s*=\s*\{\s*\n(.*?)^\}', source, re.M | re.S):
        tables[name] = [re.findall(r'"([^"]*)"', row) for row in body.splitlines()
                        if row.strip().startswith("{")]
    return tables


def expand_binding(table, rows, field, action):
    """Yield the actual key suffix and label for each generated shortcut."""
    if table == "numbers":
        match = re.search(r'scrolling.workspace\("(\w+)",\s*(true|false)', action)
        if match:
            verb = {"focus": "Switch to", "move": "Move window to",
                    "silent": "Send window to"}.get(match[1], "Select")
            target = "group" if match[2] == "true" else "workspace"
            for number in range(1, 11):
                yield str(number % 10), "Workspaces", f"{verb} {target} {number}"
        return
    for row in rows:
        if not row.get(field):
            continue
        key = row[field]
        if table == "directions":
            verb = "Move window" if "window.move" in action else "Focus window"
            yield key, "Window", f"{verb} {row['arrow'].lower()}"
        elif table == "workspaceSteps":
            direction = "previous" if row['nextWorkspace'].startswith("-") else "next"
            target = "group" if "nextGroup" in action else "occupied workspace" if "existing" in action else "workspace"
            verb = "Move window to" if action == "move" else "Switch to"
            yield key, "Workspaces", f"{verb} {direction} {target}"
        elif table == "resizeSteps":
            label = {"Equal": "Increase width", "Minus": "Decrease width",
                     "SHIFT + Equal": "Increase height", "SHIFT + Minus": "Decrease height"}
            yield key, "Window", label.get(row["key"], "Resize window")


def describe_action(action, key, cat, desc):
    if ".. browser .." in action:
        return "Launchers", "Web browser"
    if "direction =" in action and "hl.dsp.focus" in action:
        return "Window", "Focus window " + key.split()[-1].lower()
    special = re.search(r'(toggle_special\("|special:)(\w+)', action)
    if special:
        verb = "Toggle" if special[1].startswith("toggle") else "Send window to"
        return "Workspaces", f"{verb} {special[2]} workspace"
    capture = re.search(r'screenshot.sh (\w+)', action)
    if capture:
        label = {"area": "Capture area", "screen": "Capture screen", "snip": "Snip and annotate",
                 "hub": "Screenshot tools", "active": "Capture active window"}
        return "Media", label.get(capture[1], "Screenshot")
    if "quickshell:" in action and desc == action:
        name = re.search(r'quickshell:(\w+)', action)
        if name:
            label = name[1].removesuffix("Notch")
            return cat, re.sub(r'([a-z])([A-Z])', r'\1 \2', label).capitalize()
    if action == "function()" and key == "SUPER + E":
        return "Launchers", "File manager / Zed explorer"
    if "lock-screen.sh" in action:
        return "System", "Lock screen"
    if "workspaces toggle" in action:
        return "Workspaces", "Workspace overview"
    if "cycleWindow(" in action:
        return "Window", "Next window" if "Next" in action else "Previous window"
    if "workspace =" in action and '"previous"' in action:
        return "Workspaces", "Previous workspace"
    labels = {'scrolling.split()': 'Toggle split', 'scrolling.center()': 'Center window',
              'scrolling.preselect("l")': 'Place next window left',
              'scrolling.preselect("r")': 'Place next window right',
              'hl.dsp.layout("colresize +conf")': 'Cycle column width'}
    if action in labels:
        return "Window", labels[action]
    size = re.match(r'scrolling.size\((\d+),\s*(\d+)\)', action)
    if size:
        return "Window", f"Resize to {size[1]}% × {size[2]}%"
    return cat, desc


def parse_hypr_lua(path):
    if not os.path.exists(path):
        return []

    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    vars_map = {"mainMod": "SUPER"}
    full_text = "".join(lines)
    for m in re.finditer(r'local\s+([a-zA-Z0-9_]+)\s*=\s*["\x27](.*?)["\x27]', full_text):
        vars_map[m.group(1)] = m.group(2)

    binds = []

    # Check for workspace loop
    if 'for i = 1, 10 do' in full_text:
        binds.append({
            "id": "loop_ws_focus",
            "lineNum": -1,
            "key": "SUPER + 1..0",
            "keys": ["SUPER", "1..0"],
            "desc": "Switch to Workspace 1 - 10",
            "cat": "Workspaces",
            "cmd": "hyprctl dispatch workspace 1..10",
            "canDelete": False,
            "isCustom": False
        })
        binds.append({
            "id": "loop_ws_move",
            "lineNum": -1,
            "key": "SUPER + SHIFT + 1..0",
            "keys": ["SUPER", "SHIFT", "1..0"],
            "desc": "Move Window to Workspace 1 - 10",
            "cat": "Workspaces",
            "cmd": "hyprctl dispatch movetoworkspace 1..10",
            "canDelete": False,
            "isCustom": False
        })

    tables = loop_rows(full_text)
    table, rows = None, []
    for idx, line_raw in enumerate(lines, 1):
        line = line_raw.strip()
        loop = re.match(r'for _, \w+ in ipairs\((\w+)\) do', line)
        if loop:
            table = loop[1]
            rows = []
        if line == "for n = 1, 10 do":
            table = "numbers"
        if line_raw.rstrip() == "end":
            table = None
        unpack = re.match(r'local (.+?) = table.unpack\(', line)
        if table and unpack:
            fields = [v.strip() for v in unpack[1].split(",")]
            rows = [dict(zip(fields, row)) for row in tables.get(table, [])]

        match = re.match(r'(?:local\s+\w+\s*=\s*)?hl\.bind\s*\(\s*([^,]+),\s*(.*)', line)
        if not match or re.search(r'\brelease\s*=\s*true\s*\}\s*\)$', line):
            continue
        raw_key = match[1].strip()
        raw_dsp = match[2].strip()
        if raw_dsp != "function()":
            raw_dsp = raw_dsp.removesuffix(")").strip()
            raw_dsp = re.sub(r',\s*\{[^{}]*\}$', '', raw_dsp)
        field = re.search(r'\.\.\s*(\w+)$', raw_key)
        if table and field:
            prefix = raw_key[:field.start()].replace("mainMod", vars_map["mainMod"])
            prefix = prefix.replace("..", "").replace('"', "").strip()
            for n, (suffix, category, label) in enumerate(expand_binding(table, rows, field[1], raw_dsp)):
                key = " + ".join(part.strip() for part in (prefix + " " + suffix).split("+"))
                binds.append({"id": f"loop_{idx}_{n}", "lineNum": idx, "key": key,
                              "keys": key.split(" + "), "desc": label, "cat": category,
                              "cmd": raw_dsp, "canDelete": False, "isCustom": False})
            continue

        # Check if preceding line is a custom metadata comment
        custom_desc = None
        custom_cat = None
        is_custom = False
        if idx > 1:
            prev_line = lines[idx - 2].strip()
            if prev_line.startswith("--"):
                if "desc:" in prev_line:
                    dm = re.search(r'desc:\s*([^|]+)', prev_line)
                    if dm:
                        custom_desc = dm.group(1).strip()
                if "cat:" in prev_line:
                    cm = re.search(r'cat:\s*([^|]+)', prev_line)
                    if cm:
                        custom_cat = cm.group(1).strip()
                if "custom:" in prev_line:
                    is_custom = True

        # Substitute variable names in raw_key
        for k, v in vars_map.items():
            raw_key = re.sub(r'\b' + k + r'\b', v, raw_key)

        clean_key = raw_key.replace('..', '').replace('"', '').replace("'", '').strip()
        clean_key = re.sub(r'\s+', ' ', clean_key)

        # Expand command variables only at argument boundaries, never inside user text.
        clean_dsp = re.sub(r'(?<=exec_cmd\()(\w+)(?=\))',
                           lambda m: vars_map.get(m[1], m[1]), raw_dsp)

        # Categorization & human readable descriptions
        cat = custom_cat or "System"
        desc = custom_desc or clean_dsp

        if not custom_desc or not custom_cat:
            # Smart category & description detection
            if "quickshell:toggleNotchLauncher" in clean_dsp:
                desc = "App launcher"
                cat = "Launchers"
            elif "quickshell:toggleThemeNotch" in clean_dsp:
                desc = "Theme picker"
                cat = "Launchers"
            elif "quickshell:toggleWallpaperNotch" in clean_dsp:
                desc = "Wallpaper picker"
                cat = "Launchers"
            elif "quickshell:toggleTransitionNotch" in clean_dsp:
                desc = "Transition picker"
                cat = "Launchers"
            elif "quickshell:toggleMusicInfoNotch" in clean_dsp:
                desc = "Media player"
                cat = "Media"
            elif "quickshell:resetNotchToIdle" in clean_dsp:
                desc = "Collapse Notch to Idle"
                cat = "System"
            elif "quickshell:toggleNotificationsNotch" in clean_dsp:
                desc = "Open Notification Center"
                cat = "System"
            elif "quickshell:toggleUtilityNotch" in clean_dsp:
                desc = "Control Center"
                cat = "System"
            elif "quickshell:cycleWindowNext" in clean_dsp:
                desc = "Alt-Tab: Cycle Next Window"
                cat = "Window"
            elif "quickshell:cycleWindowPrev" in clean_dsp:
                desc = "Alt-Tab: Cycle Previous Window"
                cat = "Window"
            elif "quickshell:toggleClipboardNotch" in clean_dsp:
                desc = "Clipboard history"
                cat = "Launchers"
            elif "quickshell:togglePowerMenuNotch" in clean_dsp:
                desc = "Power menu"
                cat = "System"
            elif "quickshell:toggleNotesNotch" in clean_dsp:
                desc = "Scratchpad and tasks"
                cat = "Launchers"
            elif "quickshell:toggleCheatsheetNotch" in clean_dsp:
                desc = "Keyboard shortcuts"
                cat = "Launchers"
            elif "quickshell:toggleTaskManagerNotch" in clean_dsp:
                desc = "Task Manager"
                cat = "System"
            elif "exec_cmd" in clean_dsp:
                cat = "Launchers"
                if vars_map.get("browser", "zen-browser") in clean_dsp:
                    desc = f"Launch Web Browser ({vars_map.get('browser', 'Zen')})"
                elif vars_map.get("terminal", "kitty") in clean_dsp and "yazi" not in clean_dsp:
                    desc = f"Launch Terminal ({vars_map.get('terminal', 'Kitty')})"
                elif "yazi" in clean_dsp:
                    desc = "Launch Terminal File Manager (Yazi)"
                elif vars_map.get("menu", "hyprlauncher") in clean_dsp:
                    desc = "Launch App Menu"
                elif "grimblast" in clean_dsp:
                    desc = "Screenshot Area (Copy & Save)"
                    cat = "Media"
                elif "grim" in clean_dsp and "activewindow" in clean_dsp:
                    desc = "Screenshot Active Window"
                    cat = "Media"
                elif "grim" in clean_dsp:
                    desc = "Screenshot Full Screen"
                    cat = "Media"
                elif "osd-control.sh volume_up" in clean_dsp:
                    desc = "Raise Master Volume (+5%)"
                    cat = "Media"
                elif "osd-control.sh volume_down" in clean_dsp:
                    desc = "Lower Master Volume (-5%)"
                    cat = "Media"
                elif "osd-control.sh volume_mute" in clean_dsp:
                    desc = "Toggle Audio Mute"
                    cat = "Media"
                elif "osd-control.sh brightness_up" in clean_dsp:
                    desc = "Increase Screen Brightness (+5%)"
                    cat = "Media"
                elif "osd-control.sh brightness_down" in clean_dsp:
                    desc = "Decrease Screen Brightness (-5%)"
                    cat = "Media"
                elif "osd-control.sh kbd_up" in clean_dsp:
                    desc = "Increase Keyboard Backlight"
                    cat = "Media"
                elif "osd-control.sh kbd_down" in clean_dsp:
                    desc = "Decrease Keyboard Backlight"
                    cat = "Media"
                elif "playerctl next" in clean_dsp:
                    desc = "Media: Next Track"
                    cat = "Media"
                elif "playerctl previous" in clean_dsp or "playerctl prev" in clean_dsp:
                    desc = "Media: Previous Track"
                    cat = "Media"
                elif "playerctl play-pause" in clean_dsp:
                    desc = "Media: Play / Pause"
                    cat = "Media"
                elif "reload.sh" in clean_dsp:
                    desc = "Reload Quickshell Dynamic Island"
                    cat = "System"
                else:
                    cmd_match = re.search(r'exec_cmd\(\[?\[?(.*?)\]?\]?\)', clean_dsp)
                    if cmd_match:
                        raw_c = cmd_match.group(1).strip("\"'")
                        desc = f"Run `{raw_c}`"
                    else:
                        desc = clean_dsp

            elif "fullscreen" in clean_dsp:
                desc = "Toggle Maximized / Fullscreen"
                cat = "Window"
            elif "window.close" in clean_dsp:
                desc = "Close Focused Window"
                cat = "Window"
            elif "focus(" in clean_dsp:
                if "direction" in clean_dsp:
                    d = re.search(r'direction\s*=\s*["\x27](\w+)["\x27]', clean_dsp)
                    direction = d.group(1) if d else "relative"
                    desc = f"Move Focus Window ({direction})"
                    cat = "Window"
                elif "workspace" in clean_dsp:
                    desc = "Switch Focus Workspace"
                    cat = "Workspaces"
            elif "window.move" in clean_dsp:
                if "direction" in clean_dsp:
                    d = re.search(r'direction\s*=\s*["\x27](\w+)["\x27]', clean_dsp)
                    direction = d.group(1) if d else "relative"
                    desc = f"Move Window Position ({direction})"
                    cat = "Window"
                elif "workspace" in clean_dsp:
                    desc = "Move Window to Workspace"
                    cat = "Workspaces"
            elif "workspace.toggle_special" in clean_dsp:
                desc = "Toggle Scratchpad Workspace (magic)"
                cat = "Workspaces"
            elif "window.drag" in clean_dsp:
                desc = "Drag / Move Floating Window"
                cat = "Window"
            elif "window.resize" in clean_dsp:
                desc = "Resize Floating Window"
                cat = "Window"
            elif "togglesplit" in clean_dsp:
                desc = "Toggle Layout Split (Horizontal / Vertical)"
                cat = "Window"

        cat, desc = describe_action(clean_dsp, clean_key, cat, desc)
        key_tokens = [k.strip() for k in clean_key.split("+") if k.strip()]

        binds.append({
            "id": f"b_{idx}",
            "lineNum": idx,
            "key": clean_key,
            "keys": key_tokens,
            "desc": custom_desc or desc,
            "cat": custom_cat or cat,
            "cmd": clean_dsp,
            "rawLine": line,
            "canDelete": line.startswith("hl.bind") and raw_dsp != "function()",
            "isCustom": is_custom
        })

    return binds

def save_config(path, original, updated):
    # Validate off-path so Hyprland never watches a half-written or invalid file.
    path = os.path.realpath(path)
    with tempfile.NamedTemporaryFile("w", dir=os.path.dirname(path), encoding="utf-8", delete=False) as tmp:
        tmp.write(updated)
    try:
        check = subprocess.run(["luac", "-p", tmp.name], capture_output=True, text=True)
        if check.returncode:
            msg = re.sub(r'^luac:\s+.*?:\d+:\s*', '', check.stderr.strip())
            return {"status": "error", "message": f"Invalid Lua syntax: {msg}" if msg else "Invalid Lua syntax."}
        with open(path, encoding="utf-8") as current:
            if current.read() != original:
                return {"status": "error", "message": "Shortcuts changed. Reopen the panel and retry."}
        shutil.copymode(path, tmp.name)
        shutil.copyfile(path, path + ".bak")
        os.replace(tmp.name, path)
    finally:
        if os.path.exists(tmp.name):
            os.unlink(tmp.name)
    reload = subprocess.run(["hyprctl", "reload"], capture_output=True)
    if reload.returncode:
        return {"status": "ok", "message": "Saved. Reload Hyprland to apply."}


def add_keybind(key, cmd, desc="", cat="Custom"):
    path = os.path.expanduser("~/.config/hypr/modules/keybinds.lua")
    if not os.path.exists(path):
        return {"status": "error", "message": "keybinds.lua not found"}

    if not key or not key.strip():
        return {"status": "error", "message": "Key combination cannot be empty"}
    if not cmd or not cmd.strip():
        return {"status": "error", "message": "Command cannot be empty"}

    combo_str, key_tokens = normalize_key_combo(key)

    if (not key_tokens or key_tokens[-1] in {"SUPER", "CONTROL", "SHIFT", "ALT"}
            or any(t not in {"SUPER", "CONTROL", "SHIFT", "ALT"} for t in key_tokens[:-1])
            or not re.fullmatch(r'[\w:./-]+', key_tokens[-1])):
        return {"status": "error", "message": "Enter one key name, such as K, Return or F12."}
    if any("\n" in value or "\r" in value for value in (cmd, desc, cat)) or "|" in desc + cat:
        return {"status": "error", "message": "Use one line and omit | from the label."}
    with open(path, encoding="utf-8") as src:
        original = src.read()
    for bind in parse_hypr_lua(path):
        if normalize_key_combo(bind["key"])[0].lower() == combo_str.lower():
            return {"status": "error", "message": "Already assigned to " + bind["desc"]}

    # Format Lua key definition
    if "SUPER" in key_tokens:
        non_super = [p for p in key_tokens if p != "SUPER"]
        if non_super:
            lua_key = f'mainMod .. " + {" + ".join(non_super)}"'
        else:
            lua_key = 'mainMod'
    else:
        lua_key = f'"{combo_str}"'

    clean_cmd = cmd.strip()
    if clean_cmd.startswith("hl.dsp."):
        lua_cmd = clean_cmd
    else:
        lua_cmd = f'hl.dsp.exec_cmd({json.dumps(clean_cmd, ensure_ascii=False)})'

    desc_str = desc.strip() or f"Run `{clean_cmd}`"
    cat_str = cat.strip() or "Custom"

    prefix = "" if (not original or original.endswith("\n")) else "\n"
    comment_line = f"{prefix}\n-- desc: {desc_str} | cat: {cat_str} | custom: true\n"
    bind_line = f"hl.bind({lua_key}, {lua_cmd})\n"

    error = save_config(path, original, original + comment_line + bind_line)
    if error:
        return error
    return {
        "status": "ok",
        "message": f"Added keybind '{combo_str}'",
        "key": combo_str,
        "cmd": clean_cmd,
        "desc": desc_str,
        "cat": cat_str
    }

def match_bind_line(line, combo):
    m = re.match(r'hl\.bind\s*\(\s*(.+?)\s*,\s*(.+)', line.strip())
    if not m:
        return False
    raw_key = m.group(1).replace('mainMod', 'SUPER').replace('"', '').replace("'", '').replace('..', '').replace('+', ' ')
    line_tokens = sorted([t.strip().upper() for t in raw_key.split() if t.strip()])
    target_tokens = sorted([t.strip().upper() for t in combo.replace('+', ' ').split() if t.strip()])
    return line_tokens == target_tokens

def remove_keybind(line_num=None, key_combo=None, raw_line=None):
    path = os.path.expanduser("~/.config/hypr/modules/keybinds.lua")
    if not os.path.exists(path):
        return {"status": "error", "message": "keybinds.lua not found"}

    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    matches = [b for b in parse_hypr_lua(path) if b["canDelete"]
               and (line_num is None or b["lineNum"] == line_num)
               and (not raw_line or b["rawLine"] == raw_line.strip())
               and (not key_combo or match_bind_line(b["rawLine"], key_combo))]
    if len(matches) != 1 or not (line_num or raw_line or key_combo):
        return {"status": "error", "message": "Shortcut changed or protected. Reopen the panel."}
    target_idx = matches[0]["lineNum"] - 1
    if lines[target_idx].strip() != matches[0]["rawLine"]:
        return {"status": "error", "message": "Shortcut changed. Reopen the panel."}

    remove_indices = {target_idx}
    # If the immediately preceding line is a comment metadata header, remove it too
    if target_idx > 0:
        prev = lines[target_idx - 1].strip()
        if prev.startswith("--") and ("desc:" in prev or "cat:" in prev or "custom:" in prev):
            remove_indices.add(target_idx - 1)
            # Also drop the blank separator line added directly above a custom block
            if "custom:" in prev and target_idx > 1 and lines[target_idx - 2].strip() == "":
                remove_indices.add(target_idx - 2)

    new_lines = [l for i, l in enumerate(lines) if i not in remove_indices]

    return save_config(path, "".join(lines), "".join(new_lines)) or {
        "status": "ok", "message": "Shortcut removed"}


def main():
    parser = argparse.ArgumentParser(description="Hyprland keybindings manager and parser")
    subparsers = parser.add_subparsers(dest="subcommand")

    # list
    subparsers.add_parser("list", help="List all keybindings as JSON")

    # add
    add_p = subparsers.add_parser("add", help="Add a new keybinding")
    add_p.add_argument("--key", required=True, help="Key combination, e.g. 'SUPER + ALT + K'")
    add_p.add_argument("--cmd", required=True, help="Command to run, e.g. 'pavucontrol'")
    add_p.add_argument("--desc", default="", help="Description of the keybinding")
    add_p.add_argument("--cat", default="Custom", help="Category: Launchers, Window, Media, System, Custom")

    # remove
    rem_p = subparsers.add_parser("remove", help="Remove a keybinding")
    rem_p.add_argument("--line", type=int, default=None, help="1-based line number")
    rem_p.add_argument("--key", default=None, help="Key combination to match")
    rem_p.add_argument("--raw", default=None, help="Raw line content to match")

    args = parser.parse_args()

    if args.subcommand == "add":
        res = add_keybind(args.key, args.cmd, args.desc, args.cat)
        print(json.dumps(res))
    elif args.subcommand == "remove":
        res = remove_keybind(line_num=args.line, key_combo=args.key, raw_line=args.raw)
        print(json.dumps(res))
    else:
        # Default: list
        lua_path = os.path.expanduser("~/.config/hypr/modules/keybinds.lua")
        results = parse_hypr_lua(lua_path)
        print(json.dumps(results))

if __name__ == "__main__":
    main()
