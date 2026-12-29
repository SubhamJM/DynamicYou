#!/usr/bin/env python3
import ctypes
import os
from pathlib import Path
import sys


def shell_scale():
    value = os.environ.get("DYNAMIC_YOU_SCALE")
    if not value:
        config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
        try:
            value = (config / "dynamic-you/shell-scale").read_text().strip()
        except (OSError, UnicodeError):
            return "1.00"
    try:
        if 0 < float(value) < float("inf"):
            return value
    except ValueError:
        pass
    print("Invalid shell scale, using 1.00", file=sys.stderr)
    return "1.00"


def configure_egl(drm=Path("/sys/class/drm"), vendors=Path("/usr/share/glvnd/egl_vendor.d")):
    # shell.qml uses a shell-only Mesa default to skip loading both drivers
    # on hybrid laptops. Keep all vendors available for other display setups.
    key = "__EGL_VENDOR_LIBRARY_FILENAMES"
    if key in os.environ:
        return
    try:
        displays = {
            port.parent.name.split("-", 1)[0]
            for port in drm.glob("card*-*/enabled")
            if port.read_text().strip() == "enabled"
        }
        if (displays and (vendors / "50_mesa.json").is_file()
                and all((drm / card / "device/vendor").read_text().strip() == "0x8086"
                        for card in displays)
                and os.environ.get("__NV_PRIME_RENDER_OFFLOAD") != "1"):
            return
    except OSError:
        pass
    manifests = sorted(vendors.glob("*.json"))
    if manifests:
        os.environ[key] = os.pathsep.join(map(str, manifests))


def main():
    configure_egl()
    # Let Hyprland handle output scaling unless the user requests a shell multiplier.
    os.environ["QT_SCALE_FACTOR"] = shell_scale()
    # Drop idle jemalloc pages promptly after closing QML panels.
    os.environ.setdefault(
        "MALLOC_CONF",
        "background_thread:true,narenas:2,dirty_decay_ms:500,muzzy_decay_ms:0,tcache_max:4096,thp:never",
    )
    os.environ.setdefault("QSG_ATLAS_WIDTH", "1024")
    os.environ.setdefault("QSG_ATLAS_HEIGHT", "1024")
    # Qt checks presence, even for "0". Keep image data for recreated surfaces.
    os.environ.pop("QSG_TRANSIENT_IMAGES", None)

    # Skip implicit huge pages while keeping explicitly requested ones available.
    pr_set_thp_disable = 41
    pr_thp_disable_except_advised = 2
    libc = ctypes.CDLL(None, use_errno=True)
    libc.prctl(pr_set_thp_disable, 1, pr_thp_disable_except_advised, 0, 0)
    os.execvp("qs", ["qs", *sys.argv[1:]])


if __name__ == "__main__":
    main()
