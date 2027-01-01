"""Arch host checks and optional login integration for the installer."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

from desktop_manifest import SESSION_PACKAGES, SHELL_PACKAGES

ROOT = Path(__file__).resolve().parents[1]
MANAGER = Path("/etc/systemd/system/display-manager.service")
NETWORK_PROVIDERS = ("systemd-networkd", "connman", "dhcpcd", "iwd", "netctl")
POWER_PROVIDERS = ("tlp", "tuned", "auto-cpufreq", "system76-power")
# Keep everything needed to log in, open a terminal, render the shell and lock
# the screen in one transaction. Extras can be retried independently.
ESSENTIAL = set("""
hyprland hyprlock hypridle hyprpolkitagent xdg-desktop-portal
xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xorg-xwayland gnome-keyring
kitty zsh quickshell qt6-base qt6-svg qt6-declarative qt6-5compat qt6-multimedia
pixman libdrm wayland wl-clipboard cliphist grim slurp imagemagick playerctl
libpulse pipewire pipewire-pulse wireplumber dbus jq libnotify lua python
python-dbus python-gobject python-pillow papirus-icon-theme noto-fonts
noto-fonts-emoji ttf-jetbrains-mono-nerd inter-font xdg-utils fontconfig
""".split())
EXTRAS = {"skwd", "hyprglass", "ocr", "kdeconnect", "battery", "bluetooth", "power"}


def extra_choices(value):
    if value == "all":
        return EXTRAS.copy()
    if value == "none":
        return set()
    selected = set(value.split(","))
    unknown = selected - EXTRAS
    if unknown:
        raise ValueError("Unknown extras: " + ", ".join(sorted(unknown)))
    return selected


def packages(full, extras, languages, selected, browser):
    names = set(SHELL_PACKAGES + ["quickshell"])
    if full:
        names.update(SESSION_PACKAGES)
    if "ocr" in extras:
        names.update("tesseract-data-" + lang for lang in languages)
    else:
        names.difference_update(("tesseract", "tesseract-data-eng"))
    if "kdeconnect" not in extras:
        names.discard("kdeconnect")
    if "bluetooth" not in extras:
        names.difference_update(("bluez", "bluez-utils"))
    if "power" not in extras:
        names.discard("power-profiles-daemon")
    if selected["kde"]:
        names.add("plasma-integration")
    if selected["qt6ct"]:
        names.add("qt6ct")
    if full and not browser and not any(shutil.which(x) for x in ("helium-browser", "firefox", "zen-browser")):
        names.add("firefox")
    return names


def service_present(names):
    if not shutil.which("systemctl"):
        return False
    return any(subprocess.run(["systemctl", query, "--quiet", name + ".service"],
                              capture_output=True).returncode == 0
               for name in names for query in ("is-active", "is-enabled"))


def hardware(kind):
    if kind == "bluetooth":
        return any(Path("/sys/class/bluetooth").glob("hci*"))
    return (any(Path("/sys/class/power_supply").glob("BAT*")) or
            Path("/sys/firmware/acpi/platform_profile").exists())


def preflight(home, full):
    if not (shutil.which("pacman") and Path("/etc/arch-release").is_file()):
        raise ValueError("--deps needs an Arch-based system with pacman. Use --no-deps for configs only.")
    if not shutil.which("sudo"):
        raise ValueError("Install sudo and configure administrator access before using --deps.")
    for mount, least in ((home, 512), (Path("/"), 1024)):
        free = shutil.disk_usage(mount).free // (1024 * 1024)
        if free < least:
            raise ValueError(f"Insufficient space on {mount} ({free} MiB free, need at least {least} MiB).")
    if full and not any(Path("/dev/dri").glob("card*")):
        print("Graphics warning: no DRM card visible. Check the GPU driver or VM display before login.",
              file=sys.stderr)
    links = Path("/sys/class/net").glob("*/operstate")
    if not any(p.parent.name != "lo" and p.read_text().strip() in ("up", "unknown") for p in links):
        print("Network warning: no active interface. Only cached packages may be available.", file=sys.stderr)


def validate_runtime(full):
    tools = ["qs", "wl-copy", "wl-paste", "cliphist", "grim", "slurp", "notify-send", "fc-cache"]
    if full:
        tools += ["Hyprland", "start-hyprland", "hyprctl", "kitty", "zsh", "hypridle", "hyprlock", "dbus-update-activation-environment"]
    missing = [tool for tool in tools if not shutil.which(tool)]
    if full:
        for file in ("/usr/share/xdg-desktop-portal/portals/hyprland.portal",
                     "/usr/share/xdg-desktop-portal/portals/gtk.portal",
                     "/usr/lib/systemd/user/hyprpolkitagent.service"):
            if not Path(file).is_file():
                missing.append(file)
    if missing:
        raise ValueError("Missing desktop runtime: " + ", ".join(missing))
    # The QML engine and Qt base must be on the same release.
    versions = subprocess.check_output(["pacman", "-Q", "qt6-base", "qt6-declarative"], text=True)
    if len(versions.splitlines()) != 2 or len({line.split()[1].split("-")[0] for line in versions.splitlines()}) != 1:
        raise ValueError("Qt base and declarative versions differ. Fully update Arch and retry.")
    check_imports()
    if not shutil.which("pactl") and not shutil.which("wpctl"):
        raise ValueError("No audio controller found. Check the PipeWire or PulseAudio installation.")


def check_imports():
    with tempfile.TemporaryDirectory(prefix="dy-runtime-") as directory:
        # Check actual QML plugins with neither a live display nor a shell instance.
        env = dict(os.environ, XDG_RUNTIME_DIR=directory, XDG_CACHE_HOME=directory,
                   XDG_CONFIG_HOME=directory, XDG_DATA_HOME=directory, XDG_STATE_HOME=directory,
                   QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
        for key in ("WAYLAND_DISPLAY", "DISPLAY", "QS_CONFIG_PATH", "QS_CONFIG_NAME", "QS_MANIFEST"):
            env.pop(key, None)
        result = subprocess.run(["qs", "-p", str(ROOT / "session/runtime-check.qml")],
                                env=env, timeout=12, capture_output=True, text=True)
        log = result.stdout + result.stderr
        if result.returncode or "Runtime ready" not in log:
            raise ValueError("Quickshell cannot load the required Qt modules. Update Qt and rebuild Quickshell.\n" + log[-900:])


def optional(label, callback, retry="./install.sh --full --deps --update --no-pull"):
    try:
        if callback() is not False:
            return True
        error = "unavailable"
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        error = str(exc)
    print(f"Optional {label} skipped ({error}). Retry with {retry}", file=sys.stderr)
    return False


def install_login_files():
    entries = (
        ("dynamic-you-session", Path("/usr/local/bin/dynamic-you-session"), "755"),
        ("dynamic-you.desktop", Path("/usr/share/wayland-sessions/dynamic-you.desktop"), "644"),
    )
    for name, target, _ in entries:
        source = ROOT / "session" / name
        if target.is_symlink() or (target.exists() and target.read_bytes() != source.read_bytes()):
            raise ValueError(f"Keeping unrelated login file {target}")
    for name, target, mode in entries:
        if not target.exists():
            source = ROOT / "session" / name
            subprocess.run(["sudo", "install", "-Dm" + mode, str(source), str(target)], check=True)


def login_menu(login):
    if login == "tty":
        return
    install_login_files()
    if login == "sddm":
        if os.path.lexists(MANAGER) or service_present(("gdm", "lightdm", "greetd", "sddm", "plasmalogin", "ly")):
            print("Keeping the existing display manager.")
            return
        subprocess.run(["sudo", "pacman", "-S", "--needed", "--noconfirm", "sddm"], check=True)
        subprocess.run(["sudo", "systemctl", "enable", "sddm.service"], check=True)
        print("Enabled SDDM for next boot. The running session is unchanged.")


def system_snapshot():
    """Record only package versions and relevant unit states, never service logs."""
    def read(*argv):
        try:
            proc = subprocess.run(argv, capture_output=True, text=True, timeout=4)
            return proc.stdout.strip()
        except (OSError, subprocess.TimeoutExpired):
            return ""

    packages = {}
    for row in read("pacman", "-Q").splitlines():
        parts = row.split()
        if len(parts) == 2:
            packages[parts[0]] = parts[1]
    units = {}
    for unit in ("NetworkManager", "bluetooth", "power-profiles-daemon", "sddm",
                 "dynamic-you-battery-limit", "skwd-walld"):
        cmd = ["systemctl"] + (["--user"] if unit == "skwd-walld" else [])
        units[unit] = read(*cmd, "show", "-p", "UnitFileState,ActiveState", "--value",
                           unit + ".service").replace("\n", "/") or "unknown"
    return {"packages": packages, "services": units}


def system_changes(before, after):
    changes = {}
    for kind in ("packages", "services"):
        prior, current = before[kind], after[kind]
        if not prior or not current:
            changes[kind] = ["state unavailable"]
            continue
        changes[kind] = [f"{name} ({prior.get(name, 'absent')} → {current.get(name, 'absent')})"
                         for name in sorted(set(prior) | set(current)) if prior.get(name) != current.get(name)]
    return changes


def show_changes(changes):
    for kind, items in changes.items():
        print(f"System {kind} outside file rollback · " + (", ".join(items) if items else "unchanged"))
