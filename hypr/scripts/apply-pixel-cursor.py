"""Tint the installed Yami pixel cursor without resampling Xcursor frames."""
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

home = Path.home()
config = Path(os.getenv("XDG_CONFIG_HOME") or home / ".config")
icons = Path(os.getenv("XDG_DATA_HOME") or home / ".local/share") / "icons"
source = icons / "yami-75a868" / "cursors"


def generate(hex_color, source_dir=source, icons_dir=icons, stage_only=False):
    if not re.fullmatch("#[0-9a-fA-F]{6}", hex_color):
        raise ValueError("Expected an RGB accent")
    name = "DY-Pixel-" + hex_color[1:].lower()
    target = icons_dir / name
    if not stage_only and (target / "cursors/default").is_file():
        return name
    rgb = bytes.fromhex(hex_color[1:])
    fill = rgb[::-1] + b'\xff'
    light = bytes(round(v + (255-v)*0.38) for v in rgb[::-1]) + b'\xff'
    icons_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=icons_dir) as temp:
        stage = Path(temp) / name
        folder = stage / "cursors"
        folder.mkdir(parents=True)
        for file in source_dir.iterdir():
            dest = folder / file.name
            if file.is_symlink():
                dest.symlink_to(os.readlink(file))
                continue
            data = bytearray(file.read_bytes())
            magic, header, _, count = struct.unpack_from("<4sIII", data)
            if magic != b"Xcur":
                raise ValueError(file)
            for i in range(count):
                kind, _, offset = struct.unpack_from("<III", data, header + i*12)
                if kind != 0xfffd0002:
                    continue
                length = struct.unpack_from("<I", data, offset)[0]
                w, h = struct.unpack_from("<II", data, offset+16)
                start = offset + length
                end = start + w*h*4
                pixels = data[start:end]
                data[start:end] = pixels.replace(bytes.fromhex("68a875ff"), fill).replace(bytes.fromhex("87da98ff"), light)
            dest.write_bytes(data)
        (stage / "index.theme").write_text(f"[Icon Theme]\nName={name}\nInherits=Adwaita\n")
        if stage_only:
            if target.exists():
                shutil.rmtree(target)
        stage.rename(target)
    return name


def update_gtk_settings(path, name, size):
    if not path.is_file():
        return
    text = path.read_text()
    for key, value in (("name", name), ("size", size)):
        pattern = r"(?m)^gtk-cursor-theme-" + key + r"\s*=.*$"
        entry = f"gtk-cursor-theme-{key}={value}"
        if re.search(pattern, text):
            text = re.sub(pattern, entry, text)
        elif re.search(r"(?m)^\[Settings\]\s*$", text):
            text = re.sub(r"(?m)^(\[Settings\]\s*)$", r"\1\n" + entry, text, count=1)
        else:
            text = text.rstrip() + ("\n" if text.strip() else "") + "[Settings]\n" + entry + "\n"
    path.write_text(text)


def apply():
    if not source.is_dir():
        return
    name = generate(json.loads((config / "active-theme/material.json").read_text())["primary"])
    size = os.getenv("XCURSOR_SIZE") or "28"
    default = icons / "default/index.theme"
    default.parent.mkdir(parents=True, exist_ok=True)
    default.write_text(f"[Icon Theme]\nName=default\nInherits={name}\n")
    for version in ("3.0", "4.0"):
        update_gtk_settings(config / ("gtk-" + version) / "settings.ini", name, size)
    commands = []
    if os.getenv("DBUS_SESSION_BUS_ADDRESS") and shutil.which("gsettings"):
        commands.append(["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", name])
        commands.append(["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", size])
    if shutil.which("kwriteconfig6"):
        commands.append(["kwriteconfig6", "--file", "kcminputrc", "--group", "Mouse", "--key", "cursorTheme", name])
    if os.getenv("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        commands.append(["hyprctl", "setcursor", name, size])
    for cmd in commands:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


if __name__ == "__main__":
    apply()
