"""One Hyprland start hook for Dynamic You. Never stop another desktop's processes."""
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

LAUNCH = Path(os.environ.get("XDG_BIN_HOME") or Path.home() / ".local/bin") / "dynamic-you"


def run(*argv):
    try:
        return subprocess.run(argv, timeout=8, capture_output=True).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def spawn(*argv):
    try:
        return subprocess.Popen(argv, start_new_session=True)
    except OSError as exc:
        print(f"Cannot launch {argv[0]}: {exc}", file=sys.stderr)


def active_processes():
    # A process from another seat/display must not suppress this session.
    display = os.fsencode("WAYLAND_DISPLAY=" + os.environ["WAYLAND_DISPLAY"])
    for entry in Path("/proc").glob("[0-9]*"):
        try:
            if entry.stat().st_uid != os.getuid():
                continue
            name = (entry / "comm").read_text().strip()
            if name not in ("hypridle", "wl-paste", "quickshell", "qs", "waybar"):
                continue
            if display in (entry / "environ").read_bytes().split(b"\0"):
                yield name, (entry / "cmdline").read_bytes().split(b"\0")
        except OSError:
            continue


def start_services(prefs, directory):
    variables = ["WAYLAND_DISPLAY", "XDG_CURRENT_DESKTOP", "HYPRLAND_INSTANCE_SIGNATURE", "DYNAMIC_YOU_HYPR_DIR"]
    if os.getenv("DISPLAY"):
        variables.append("DISPLAY")
    if not run("dbus-update-activation-environment", "--systemd", *variables):
        run("systemctl", "--user", "import-environment", *variables)
    running = list(active_processes())
    names = {name for name, _ in running}
    if names.intersection({"qs", "quickshell", "waybar"}):
        print("Keeping the existing bar on this display. Use dynamic-you start after closing it.", file=sys.stderr)
    else:
        # Query the bus without activating a second notification daemon.
        if run("busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
               "org.freedesktop.DBus", "GetNameOwner", "s", "org.freedesktop.Notifications"):
            os.environ["DYNAMIC_YOU_EXTERNAL_NOTIFICATIONS"] = "1"
        spawn(LAUNCH, "start")
    if "hypridle" not in names and shutil.which("hypridle"):
        spawn("hypridle", "-c", directory / "hypridle.conf")
    if shutil.which("wl-paste"):
        for kind in ("text", "image"):
            if not any(n == "wl-paste" and b"--watch" in args and
                       (b"--type" not in args or kind.encode() in args) for n, args in running):
                spawn("wl-paste", "--type", kind, "--watch", LAUNCH, "script", "clipboard_manager.py", "store")
    run("systemctl", "--user", "start", "hyprpolkitagent.service")
    if shutil.which("gnome-keyring-daemon"):
        spawn("gnome-keyring-daemon", "--start", "--components=secrets")
    if ("skwd" in prefs.get("extras", []) and shutil.which("skwd-walld")
            and run("systemctl", "--user", "start", "skwd-walld.service")):
        spawn(LAUNCH, "script", "init-wallpaper.sh")
    elif shutil.which("swaybg"):
        image = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "active-theme/current-wallpaper"
        if image.is_file():
            spawn("swaybg", "-i", image, "-m", "fill")
    if prefs.get("sessionLayout") == "standard" and prefs.get("integrations", {}).get("gtk"):
        spawn(LAUNCH, "script", "apply-pixel-cursor.py")
    if any(prefs.get("integrations", {}).get(k) for k in ("kde", "qt6ct")):
        spawn(LAUNCH, "script", "apply-kde-theme.py")


def main():
    config = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
    directory = Path(os.environ["DYNAMIC_YOU_HYPR_DIR"])
    prefs = json.loads((config / "dynamic-you/install.json").read_text())
    instance = os.environ["HYPRLAND_INSTANCE_SIGNATURE"]
    if not instance or "/" in instance or not os.getenv("WAYLAND_DISPLAY"):
        raise ValueError("Start the desktop from a Hyprland session")
    marker = Path(os.environ["XDG_RUNTIME_DIR"]) / ("dynamic-you-" + instance + ".started")
    with marker.open("a+") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        if file.seek(0, os.SEEK_END):
            return
        start_services(prefs, directory)
        file.write("ready\n")


if __name__ == "__main__":
    main()
