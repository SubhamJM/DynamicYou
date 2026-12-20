#!/usr/bin/env python3
"""Install Dynamic You with a preview, per-application consent and rollback."""

import argparse
from contextlib import contextmanager
from dataclasses import dataclass
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "quickshell/scripts/matugen"))
from backups import Backup, backup_root, copy, exists, replace


HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
BIN = Path(os.environ.get("XDG_BIN_HOME") or HOME / ".local/bin")
SETTINGS = CONFIG / "dynamic-you/install.json"
LEGACY_SETTINGS = CONFIG / "dynamic-you/matugen.json"
OCR_RUNTIME = DATA / "dynamic-you/ocr-venv"
OCR_HELPER = ROOT / "quickshell/scripts/image_text.py"
HYPRGLASS_REPO = "https://github.com/hyprnux/hyprglass.git"
HYPRGLASS_SO = HOME / ".local/lib/hyprglass/hyprglass.so"
HYPRGLASS_META = HOME / ".local/lib/hyprglass/build-meta.json"
HYPRGLASS_CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "dynamic-you/hyprglass"
SHELL_FONTS = DATA / "fonts/dynamic-you"
EXECUTABLE_SUBDIRS = {
    "hypr": ("scripts",),
    "quickshell": ("scripts", "luciddocks", "inir/sdata/dist-arch"),
    "scripts": (".",),
}
APPS = {
    "kitty": "Kitty terminal colors",
    "gtk": "GTK application colors",
    "starship": "the current Starship prompt palette",
    "qt6ct": "a selectable qt6ct palette",
    "kde": "KDE application colors and matching Papirus folder icons",
    "vesktop": "a selectable Vesktop theme",
    "vscode": "VS Code / VSCodium Matugen color caches",
}


def preferences():
    source = SETTINGS if SETTINGS.is_file() else LEGACY_SETTINGS
    if not source.is_file():
        return {}
    data = json.loads(source.read_text())
    if not isinstance(data, dict):
        raise ValueError(f"Expected a JSON object in {source}")
    return data


def confirm(prompt, default=False):
    try:
        answer = input(f"{prompt} {'[Y/n]' if default else '[y/N]'} ").strip().lower()
    except EOFError:
        return False
    return default if not answer else answer in ("yes", "y")


def integration_choices(args, previous):
    saved = previous.get("integrations", {})
    enabled = {app: isinstance(saved, dict) and saved.get(app) is True for app in APPS}
    if args.apps is not None:
        names = {name.strip() for name in args.apps.split(",")}
        if "zen" in names:
            names.remove("zen")
            print("Ignoring retired Zen color integration. Browser profiles stay untouched.")
        if names == {"all"}:
            names = set(APPS)
        elif names == {"none"}:
            names = set()
        if names - APPS.keys():
            raise ValueError(f"Unknown app integration(s): {', '.join(sorted(names - APPS.keys()))}")
        return {app: app in names for app in APPS}
    if sys.stdin.isatty() and not (args.yes or args.dry_run):
        print("Choose which apps should follow the Dynamic You theme.")
        for app, label in APPS.items():
            enabled[app] = confirm(f"Use Dynamic You colors for {label}?", enabled[app])
    return enabled


def is_tape():
    root = (HOME / ".tapes").resolve()
    return any((CONFIG / name).resolve().is_relative_to(root)
               for name in ("hypr", "quickshell", "active-theme"))


@contextmanager
def locked():
    directory = backup_root()
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


@dataclass(frozen=True)
class Change:
    target: Path
    source: Path | None
    action: str


def has_command(name):
    if shutil.which(name):
        return True
    candidate = BIN / name
    return candidate.is_file() and os.access(candidate, os.X_OK)


def installed_hyprland_version():
    if shutil.which("pkg-config"):
        result = subprocess.run(
            ["pkg-config", "--modversion", "hyprland"],
            text=True, capture_output=True, check=False,
        )
        if result.returncode == 0 and result.stdout.strip():
            match = re.search(r"(\d+\.\d+\.\d+)", result.stdout.strip())
            if match:
                return match.group(1)
    ver = runtime_version("Hyprland")
    return ".".join(map(str, ver)) if ver else ""


def hyprglass_ready(hypr_ver=None):
    if not HYPRGLASS_SO.is_file():
        return False
    ver = installed_hyprland_version() if hypr_ver is None else hypr_ver
    if not ver:
        return False
    if HYPRGLASS_META.is_file():
        try:
            meta = json.loads(HYPRGLASS_META.read_text())
            return isinstance(meta, dict) and meta.get("hyprlandVersion") == ver
        except (OSError, ValueError):
            pass
    # Recognize pre-existing manual builds compiled against the same Hyprland release.
    needle = f"\x00v{ver}\x00".encode()
    try:
        overlap = b""
        with HYPRGLASS_SO.open("rb") as handle:
            while chunk := handle.read(1024 * 1024):
                buf = overlap + chunk
                if needle in buf:
                    return True
                overlap = buf[-len(needle):]
    except OSError:
        return False
    return False


def build_hyprglass():
    ver = installed_hyprland_version()
    if not ver:
        print("Skipping hyprglass dynamic blur: could not determine Hyprland version.", file=sys.stderr)
        return False
    if hyprglass_ready(ver):
        return True
    branch = "hyprland-" + ".".join(ver.split(".")[:2])
    probe = subprocess.run(
        ["git", "ls-remote", "--heads", HYPRGLASS_REPO, f"refs/heads/{branch}"],
        text=True, capture_output=True, check=False,
    )
    if probe.returncode != 0 or not probe.stdout.strip():
        print(
            f"Skipping hyprglass dynamic blur: no {branch} branch found for Hyprland {ver}. "
            "Falling back to standard blur.",
            file=sys.stderr,
        )
        return False
    previously_loaded = False
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        loaded = subprocess.run(["hyprctl", "plugin", "list"], text=True, capture_output=True, check=False)
        previously_loaded = loaded.returncode == 0 and "Plugin hyprglass" in loaded.stdout
    try:
        HYPRGLASS_CACHE.parent.mkdir(parents=True, exist_ok=True)
        if (HYPRGLASS_CACHE / ".git").exists():
            subprocess.run(
                ["git", "-C", str(HYPRGLASS_CACHE), "fetch", "--depth", "1", "origin", branch],
                check=True,
            )
            subprocess.run(
                ["git", "-C", str(HYPRGLASS_CACHE), "checkout", "--force", "--detach", "FETCH_HEAD"],
                check=True,
            )
            subprocess.run(["make", "-C", str(HYPRGLASS_CACHE), "clean"], check=True)
        else:
            if HYPRGLASS_CACHE.exists():
                shutil.rmtree(HYPRGLASS_CACHE)
            subprocess.run(
                ["git", "clone", "--depth", "1", "--branch", branch, HYPRGLASS_REPO, str(HYPRGLASS_CACHE)],
                check=True,
            )
        jobs = str(max(1, os.cpu_count() or 2))
        print(f"Building hyprglass ({branch}) for Hyprland {ver}...")
        subprocess.run(["make", "-C", str(HYPRGLASS_CACHE), f"-j{jobs}"], check=True)
        built_so = HYPRGLASS_CACHE / "hyprglass.so"
        if not built_so.is_file():
            raise OSError(f"Build completed without {built_so}")
        commit = subprocess.run(
            ["git", "-C", str(HYPRGLASS_CACHE), "rev-parse", "HEAD"],
            text=True, capture_output=True, check=True,
        ).stdout.strip()
        HYPRGLASS_SO.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_so = tempfile.mkstemp(prefix=".hyprglass-", suffix=".so", dir=HYPRGLASS_SO.parent)
        os.close(fd)
        try:
            shutil.copy2(built_so, tmp_so)
            os.chmod(tmp_so, 0o755)
            os.replace(tmp_so, HYPRGLASS_SO)
        except BaseException:
            Path(tmp_so).unlink(missing_ok=True)
            raise
        fd, tmp_meta = tempfile.mkstemp(prefix=".build-meta-", suffix=".json", dir=HYPRGLASS_META.parent)
        os.close(fd)
        try:
            Path(tmp_meta).write_text(
                json.dumps({"hyprlandVersion": ver, "branch": branch, "commit": commit}, indent=2) + "\n"
            )
            os.replace(tmp_meta, HYPRGLASS_META)
        except BaseException:
            Path(tmp_meta).unlink(missing_ok=True)
            raise
        print(f"Installed hyprglass plugin to {HYPRGLASS_SO}")
        if previously_loaded:
            print("Restart your Hyprland session to load the updated hyprglass plugin.")
        return True
    except (OSError, subprocess.SubprocessError) as error:
        print(
            f"Dynamic liquid glass (hyprglass) unavailable: {error}. Falling back to standard blur.",
            file=sys.stderr,
        )
        return False


def rapid_runtime_ready():
    python = OCR_RUNTIME / "bin/python"
    if not python.is_file():
        return False
    try:
        result = subprocess.run(
            [python, "-B", OCR_HELPER, "check-rapid"], stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, timeout=8,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return result.returncode == 0


def install_plan(deps=False, shell_scale=None):
    module_names = [
        "hypr", "quickshell", "scripts", "themes",
        "kitty", "fastfetch", "fish", "nvim", "yazi", "krabby", "eza"
    ]
    changes = [Change(CONFIG / name, ROOT / name, "install")
               for name in module_names if (ROOT / name).exists()]
    skwd_config = CONFIG / "skwd-wall-v2/config.json"
    if not exists(skwd_config):
        changes.append(Change(skwd_config, ROOT / "skwd-wall-v2/config.json", "install"))
    zsh_directory = Path(os.environ.get("ZDOTDIR") or HOME)
    for name in ("zshrc", "zshenv"):
        target = zsh_directory / f".{name}"
        # Upgrade only the unmodified zshrc shipped before the history key fix.
        stock_rc = (name == "zshrc" and not target.is_symlink() and target.is_file()
                    and hashlib.sha256(target.read_bytes()).hexdigest()
                    == "c1e1ef3278e952e320d0c6d9931245abc3fae5edc3e1ed51e8b9fe6ccc3e307d")
        action = "install" if stock_rc or not exists(target) else "keep"
        changes.append(Change(target, ROOT / "zsh" / name, action))
    if (ROOT / "starship.toml").is_file():
        changes.append(Change(CONFIG / "starship.toml", ROOT / "starship.toml", "install"))
    if (ROOT / "gtk/gtk-3.0").is_dir():
        changes.append(Change(CONFIG / "gtk-3.0", ROOT / "gtk/gtk-3.0", "install"))
    if (ROOT / "gtk/gtk-4.0").is_dir():
        changes.append(Change(CONFIG / "gtk-4.0", ROOT / "gtk/gtk-4.0", "install"))
    icon_fonts = ROOT / "quickshell/assets/fonts"
    if (icon_fonts / "MaterialSymbolsRounded.ttf").is_file():
        changes.append(Change(SHELL_FONTS, icon_fonts, "install"))
    pixel_cursor = ROOT / "icons/yami-75a868"
    if (pixel_cursor / "cursors").is_dir():
        changes.append(Change(DATA / "icons/yami-75a868", pixel_cursor, "install"))
    changes.extend((Change(CONFIG / "active-theme", None, "initialize"),
                    Change(SETTINGS, None, "save app choices")))
    if shell_scale is not None:
        changes.append(Change(CONFIG / "dynamic-you/shell-scale", None, "set shell scale"))
    if not (CONFIG / "active-theme/quickshell-colors.json").is_file():
        shade = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "dynamic-you/shades/Afterglow"
        if not exists(shade):
            changes.append(Change(shade, None, "seed shade"))
    if deps:
        changes.append(Change(OCR_RUNTIME, None, "keep" if rapid_runtime_ready() else "provision OCR"))
        changes.append(Change(HYPRGLASS_SO, None, "keep" if hyprglass_ready() else "build hyprglass"))
    # A standalone desktop must still work after the checkout is moved.
    wallpapers = HOME / "Pictures/Wallpapers"
    changes.append(Change(wallpapers, ROOT / "Wallpapers", "keep" if exists(wallpapers) else "install"))
    optional_links = {
        BIN / "lock-screen.sh": CONFIG / "hypr/scripts/lock-screen.sh",
        BIN / "hotspot": CONFIG / "scripts/hotspot.sh",
    }
    for name in ("apply-theme.sh", "init-wallpaper.sh", "osd-control.sh", "screenshot.sh"):
        optional_links[BIN / name] = CONFIG / "scripts" / name
    changes.extend(Change(dest, source, "keep" if exists(dest) else "link")
                   for dest, source in optional_links.items())
    return changes


def print_plan(changes, selected, deps):
    for change in changes:
        backup = " (back up existing)" if change.action not in ("keep", "link") and exists(change.target) else ""
        print(f"  {change.action:16} {change.target}{backup}")
    print("  App colors: " + (", ".join(app for app in APPS if selected[app]) or "none"))
    if deps:
        missing_skwd = not all(has_command(t) for t in SKWD_TOOLS)
        aur_helper = shutil.which("paru") or shutil.which("yay")
        print("  Arch packages: install missing packages (prompts once for sudo)")
        if missing_skwd:
            how = f"via {Path(aur_helper).name}" if aur_helper else "bootstrapping yay-bin first"
            print(f"  AUR packages: skwd-deck-bin, skwd-paper-bin ({how})")
        print("  User service: skwd-walld.service (daemon-reload + enable --now)")
    else:
        print("  Arch packages: no package changes")
    print(f"  Backups: {backup_root()}")


def retain_extras(source, stage, relative=Path(), skip_legacy=False):
    """Keep unrelated files and named configs when a packaged tree is updated."""
    if not source.is_dir():
        return
    for child in source.iterdir():
        position = stage / child.name
        path = relative / child.name
        if skip_legacy and path == Path("hyprland.conf"):
            # Keep the legacy entry in the backup so the new Lua entry is unambiguous.
            continue
        if not exists(position):
            copy(child, position)
        elif child.is_dir() and position.is_dir() and not (child.is_symlink() or position.is_symlink()):
            retain_extras(child, position, path, skip_legacy)


def initialize_theme(stage, old):
    stage.mkdir()
    retain_extras(old, stage)
    preset = ROOT / "themes/Afterglow"
    previous = old / "theme-name.txt"
    if previous.is_file():
        name = previous.read_text().strip()
        if Path(name).name == name and (ROOT / "themes" / name / "quickshell-colors.json").is_file():
            preset = ROOT / "themes" / name
    fallback = preset
    if preset.name == "Afterglow" and not (old / "quickshell-colors.json").is_file():
        shades = runpy.run_path(str(ROOT / "quickshell/scripts/theme_shades.py"))
        fallback = shades["prepare"]("Afterglow", "tonal-spot", config=ROOT,
                                    output=stage.parent / "initial-shade")
    for name in ("hypr-colors.lua", "hyprland-colors.conf", "kitty-colors.conf",
                 "quickshell-colors.json", "starship-colors.toml", "theme-name.txt"):
        destination = stage / name
        if (old / name).is_file() and destination.is_symlink():
            # Materialize preset files so updates never write through into another config.
            destination.unlink()
            copy((old / name).resolve(), destination)
        elif not destination.is_file():
            destination.unlink(missing_ok=True)
            copy((preset if name == "theme-name.txt" else fallback) / name, destination)
    for name in ("hyprlock-colors.conf", "wallpaper-transition.txt"):
        destination = stage / name
        if not destination.is_file():
            destination.unlink(missing_ok=True)
            copy(ROOT / "active-theme" / name, destination)
    palette_script = ROOT / "quickshell/scripts/theme_palette.py"
    (stage / "material.json").unlink(missing_ok=True)
    (stage / "starship.toml").unlink(missing_ok=True)
    subprocess.run([sys.executable, str(palette_script), str(stage / "quickshell-colors.json"),
                    str(stage / "material.json")], check=True)
    (stage / "starship.toml").write_text(
        (ROOT / "fish/base.toml").read_text() + "\n" + (stage / "starship-colors.toml").read_text()
    )
    wallpaper = stage / "current-wallpaper"
    if (old / wallpaper.name).is_file() and wallpaper.is_symlink():
        wallpaper.unlink()
        wallpaper.symlink_to((old / wallpaper.name).resolve())
    if not wallpaper.is_file():
        wallpaper.unlink(missing_ok=True)
        recorded = stage / "current-wallpaper.txt"
        chosen = Path(recorded.read_text().strip()) if recorded.is_file() else None
        library = HOME / "Pictures/Wallpapers"
        if not chosen and not exists(library) and preset.name == "Afterglow":
            chosen = library / "Afterglow/wallhaven-9o833w_3840x2400.png"
            if (ROOT / "Wallpapers" / chosen.relative_to(library)).is_file():
                recorded.unlink(missing_ok=True)
                recorded.write_text(str(chosen) + "\n")
                wallpaper.symlink_to(chosen)
                return
        if not chosen or not chosen.is_file():
            # The startup helper uses the actual library when no image is selected yet.
            if recorded.is_symlink():
                recorded.unlink()
            elif recorded.is_file():
                recorded.unlink()
        else:
            wallpaper.symlink_to(chosen)


def make_scripts_executable(root_dir):
    for dirpath, _, filenames in os.walk(root_dir):
        for name in filenames:
            if name.endswith((".sh", ".py")) or name in ("hotspot", "lock-screen.sh"):
                p = Path(dirpath) / name
                if p.is_symlink():
                    continue
                try:
                    p.chmod(p.stat().st_mode | 0o755)
                except OSError:
                    pass


def prepare(changes, stage, prefs, backup, browser, shell_scale=None):
    prepared = []
    for number, change in enumerate(changes):
        if change.action in ("keep", "provision OCR", "build hyprglass"):
            continue
        payload = stage / str(number)
        if change.action == "install":
            if change.target in (CONFIG / "scripts", CONFIG / "quickshell"):
                # Never deploy local credentials, interpreter caches or the checkout installer.
                ignored = ["__pycache__", "*.pyc", "hotspot.json", "*.qslog", ".git"]
                if change.target == CONFIG / "scripts":
                    ignored += ["install.py", "install-battery-limit.sh"]
                shutil.copytree(change.source, payload, symlinks=True, ignore=shutil.ignore_patterns(*ignored))
            else:
                copy(change.source, payload)
            for subdir in EXECUTABLE_SUBDIRS.get(change.target.name, ()):
                make_scripts_executable(payload / subdir)
            if change.target == SHELL_FONTS:
                flex = ROOT / "quickshell/modules/lucidwifi"
                for name in ("GoogleSansFlex.ttf", "OFL-GoogleSansFlex.txt"):
                    copy(flex / name, payload / name)
            retain_extras(change.target, payload, skip_legacy=change.target == CONFIG / "hypr")
            if change.target == CONFIG / "quickshell":
                for name in ("prefs.json", "widgets.json"):
                    prior = change.target / "lucidprefs" / name
                    if prior.is_file():
                        shutil.copy2(prior, payload / "lucidprefs" / name)
            if change.target.name == "hypr":
                source = change.target / "modules/monitors.lua"
                if source.is_file():
                    shutil.copy2(source, payload / "modules/monitors.lua")
                browser_bin = {"zen": "zen-browser", "helium": "helium-browser"}.get(browser)
                if not browser_bin:
                    prior_keybinds = change.target / "modules/keybinds.lua"
                    if prior_keybinds.is_file():
                        match = re.search(r'(?m)^local browser\s*=\s*"([^"]+)"', prior_keybinds.read_text())
                        if match and shutil.which(match.group(1)):
                            browser_bin = match.group(1)
                if not browser_bin:
                    browser_bin = next((name for name in ("helium-browser", "firefox", "zen-browser")
                                        if shutil.which(name)), None)
                if browser_bin:
                    bindings = payload / "modules/keybinds.lua"
                    text = bindings.read_text()
                    bindings.write_text(re.sub(r'(?m)^local browser\s*=\s*"[^"]*"', f'local browser = "{browser_bin}"', text))
                    env = payload / "modules/env.lua"
                    env.write_text(re.sub(r'hl\.env\("BROWSER", "[^"]*"\)', f'hl.env("BROWSER", "{browser_bin}")', env.read_text()))
        elif change.action == "set shell scale":
            payload.write_text(f"{shell_scale:.2f}\n")
        elif change.action == "seed shade":
            payload.write_text("tonal-spot\n")
        elif change.action == "initialize":
            initialize_theme(payload, change.target)
        elif change.action == "link":
            payload.symlink_to(change.source)
        else:
            payload.write_text(json.dumps({**prefs, "installId": backup.directory.name}, indent=2) + "\n")
        prepared.append((change.target, payload))
    if shutil.which("Hyprland"):
        config = next(payload for dest, payload in prepared if dest == CONFIG / "hypr") / "hyprland.lua"
        env = os.environ.copy()
        if not env.get("XDG_RUNTIME_DIR"):
            runtime = stage / "runtime"
            runtime.mkdir(mode=0o700)
            env["XDG_RUNTIME_DIR"] = str(runtime)
        check = subprocess.run(["Hyprland", "--verify-config", "-c", str(config)],
                               env=env, text=True, capture_output=True)
        if check.returncode != 0:
            raise ValueError("Staged Hyprland configuration failed validation:\n" + check.stdout + check.stderr)
    # Seed the theme-tinted pixel cursor and GTK cursor settings atomically so fresh installs match out of the box.
    cursor_source = ROOT / "icons/yami-75a868/cursors"
    active_stage = next((payload for dest, payload in prepared if dest == CONFIG / "active-theme"), None)
    if cursor_source.is_dir() and active_stage and (active_stage / "material.json").is_file():
        cursor_mod = runpy.run_path(str(ROOT / "hypr/scripts/apply-pixel-cursor.py"))
        accent = json.loads((active_stage / "material.json").read_text()).get("primary", "")
        if re.fullmatch(r"#[0-9a-fA-F]{6}", accent):
            cursor_stage = stage / "cursor-icons"
            dy_name = cursor_mod["generate"](accent, source_dir=cursor_source, icons_dir=cursor_stage, stage_only=True)
            prepared.append((DATA / "icons" / dy_name, cursor_stage / dy_name))
            default_stage = stage / "cursor-default"
            default_stage.mkdir(parents=True, exist_ok=True)
            (default_stage / "index.theme").write_text(f"[Icon Theme]\nName=default\nInherits={dy_name}\n")
            prepared.append((DATA / "icons/default", default_stage))
            for gtk_dir in (CONFIG / "gtk-3.0", CONFIG / "gtk-4.0"):
                gtk_stage = next((payload for dest, payload in prepared if dest == gtk_dir), None)
                if gtk_stage:
                    cursor_mod["update_gtk_settings"](gtk_stage / "settings.ini", dy_name, "28")
    return prepared


def runtime_version(prog):
    if not shutil.which(prog):
        return ()
    result = subprocess.run([prog, "--version"], text=True, capture_output=True)
    version = re.search(r"(\d+)\.(\d+)\.(\d+)", result.stdout)
    return tuple(map(int, version.groups())) if version else ()


SKWD_TOOLS = ("skwd-walld", "skwd-wall-scan", "skwd-helm", "skwd-wall-still", "skwd-wall-vk", "skwd-paper-v2")


def missing_required_deps():
    return (
        not shutil.which("Hyprland")
        or runtime_version("qs") < (0, 3, 2)
        or not all(has_command(tool) for tool in SKWD_TOOLS)
        or not hyprglass_ready()
    )


def ensure_aur_helper(yes=False):
    helper = shutil.which("paru") or shutil.which("yay")
    if helper:
        return helper
    print("No AUR helper found; bootstrapping yay-bin from the AUR...")
    pac_flags = ["--needed", "--noconfirm"] if yes else ["--needed"]
    subprocess.run(["sudo", "pacman", "-S", *pac_flags, "base-devel", "git"], check=True)
    with tempfile.TemporaryDirectory(prefix="dy-yay-bin-") as tmp:
        yay_dir = Path(tmp) / "yay-bin"
        subprocess.run(
            ["git", "clone", "--depth", "1", "https://aur.archlinux.org/yay-bin.git", str(yay_dir)],
            check=True,
        )
        mk_flags = ["-si", "--needed", "--noconfirm"] if yes else ["-si", "--needed"]
        subprocess.run(["makepkg", *mk_flags], cwd=yay_dir, check=True)
    helper = shutil.which("yay") or shutil.which("paru")
    if not helper:
        raise ValueError("yay-bin build finished, but yay is still not on PATH.")
    return helper


def install_deps(selected, browser, yes=False):
    if not (shutil.which("pacman") and Path("/etc/arch-release").exists()):
        raise ValueError("--deps is available on Arch-based distributions. Install dependencies with your package manager.")
    if not shutil.which("sudo"):
        raise ValueError("sudo is required to install system packages. Install sudo and add your user to wheel.")
    print("Requesting sudo access to install required packages...")
    subprocess.run(["sudo", "-v"], check=True)
    pac_flags = ["--needed", "--noconfirm"] if yes else ["--needed"]
    core = ("hyprland hyprlock hypridle hyprpicker hyprlauncher hyprpolkitagent hyprsunset "
            "xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xorg-xwayland xdg-utils "
            "sddm qt6-svg qt6-declarative gcc make binutils pkgconf pixman libdrm wayland "
            "imagemagick wl-clipboard cliphist grim slurp swappy ffmpeg qt6-5compat qt6-multimedia qt6-multimedia-ffmpeg wf-recorder "
            "kitty yazi playerctl brightnessctl pamixer cava upower networkmanager iw bluez bluez-utils "
            "pipewire pipewire-pulse wireplumber power-profiles-daemon gnome-keyring libsecret dnsmasq iptables "
            "curl dbus jq socat libnotify python python-dbus python-gobject python-pillow python-pygments python-pyudev qrencode translate-shell "
            "tesseract tesseract-data-eng "
            "papirus-icon-theme noto-fonts noto-fonts-emoji ttf-jetbrains-mono-nerd inter-font fastfetch fish "
            "neovim eza git zsh zsh-autosuggestions zsh-syntax-highlighting direnv zoxide lazygit").split()
    if runtime_version("qs") < (0, 3, 2):
        core.append("quickshell")
    if selected["starship"]:
        core.append("starship")
    if selected["kde"]:
        core.append("plasma-integration")
    if selected["qt6ct"]:
        core.append("qt6ct")
    if not browser and not any(shutil.which(name) for name in ("helium-browser", "firefox", "zen-browser")):
        core.append("firefox")
    needed = [pkg for pkg in core if not package_installed(pkg) or
              (pkg == "quickshell" and runtime_version("qs") < (0, 3, 2))]
    for pkg in needed:
        if subprocess.run(["pacman", "-Si", pkg], stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).returncode != 0:
            raise ValueError(f"Arch package {pkg} is unavailable in the configured repositories. Enable Core and Extra and bring Arch fully up to date.")
    browsers = {"zen": ("zen-browser", "zen-browser-bin"), "helium": ("helium-browser", "helium-browser-bin")}
    browser_package = None
    if browser:
        executable, package = browsers[browser]
        if not shutil.which(executable) and not package_installed(package):
            browser_package = package
    if needed:
        subprocess.run(["sudo", "pacman", "-S", *pac_flags, *needed], check=True)
    need_skwd = not all(has_command(tool) for tool in SKWD_TOOLS)
    if need_skwd or browser_package:
        helper = ensure_aur_helper(yes=yes)
        aur_flags = ["-S", "--needed", "--noconfirm"] if yes else ["-S", "--needed"]
        if need_skwd:
            print("Installing Skwd wallpaper backend (skwd-deck-bin, skwd-paper-bin)...")
            subprocess.run([helper, *aur_flags, "skwd-deck-bin", "skwd-paper-bin"], check=True)
            still_missing = [tool for tool in SKWD_TOOLS if not has_command(tool)]
            if still_missing:
                raise ValueError(f"Skwd installation completed but missing tools: {', '.join(still_missing)}")
        if browser_package:
            subprocess.run([helper, *aur_flags, browser_package], check=True)
    if runtime_version("qs") < (0, 3, 2):
        raise ValueError("Install Quickshell 0.3.2 or later with Quickshell.Networking support, then run the installer again.")
    build_hyprglass()
    battery = runpy.run_path(str(ROOT / "quickshell/scripts/battery_telemetry.py"))
    if Path("/run/systemd/system").is_dir() and battery["find_charge_threshold_control"]():
        subprocess.run(["sudo", "bash", str(ROOT / "scripts/install-battery-limit.sh")], check=True)
    else:
        print("Skipping the charge-limit service. No supported battery control or systemd session.")
    sddm_installer = ROOT / "sddm/install.sh"
    if sddm_installer.is_file():
        subprocess.run(["sudo", "bash", str(sddm_installer)], check=True)


def configure_services(explicit, interactive):
    for unit, label in (("NetworkManager.service", "NetworkManager for Wi-Fi"),
                        ("bluetooth.service", "BlueZ for Bluetooth")):
        result = subprocess.run(["systemctl", "is-active", "--quiet", unit], check=False)
        if result.returncode == 0:
            continue
        active_other_network = unit.startswith("NetworkManager") and any(
            subprocess.run(["systemctl", "is-active", "--quiet", other], check=False).returncode == 0
            for other in ("systemd-networkd.service", "connman.service", "dhcpcd.service")
        )
        if active_other_network:
            print(f"Keeping the existing network service. To use Wi-Fi in the bar, configure {unit} when you switch network managers.")
            continue
        if explicit or (interactive and confirm(f"Enable and start {label}?")):
            result = subprocess.run(["sudo", "systemctl", "enable", "--now", unit], check=False)
            if result.returncode:
                print(f"Could not start {label}. Check systemctl status {unit}.", file=sys.stderr)
        else:
            print(f"When ready, start {label} with: sudo systemctl enable --now {unit}")
    user_unit = "skwd-walld.service"
    # skwd-deck-bin does not call daemon-reload on install; reload so systemd sees newly installed units.
    subprocess.run(
        ["systemctl", "--user", "daemon-reload"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False,
    )
    has_user_unit = subprocess.run(
        ["systemctl", "--user", "list-unit-files", user_unit],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False
    ).returncode == 0
    unit_on_disk = (
        Path("/usr/lib/systemd/user", user_unit).is_file()
        or (CONFIG / "systemd/user" / user_unit).is_file()
    )
    if not has_user_unit:
        if unit_on_disk:
            # Enable even without a running user session bus so it starts automatically on login.
            res = subprocess.run(["systemctl", "--user", "enable", user_unit], check=False)
            if res.returncode == 0:
                print(f"Enabled {user_unit} (will start on next graphical login).")
            else:
                print(
                    f"User systemd session is not active yet. After logging in, run: "
                    f"systemctl --user daemon-reload && systemctl --user enable --now {user_unit}"
                )
        else:
            print(
                f"{user_unit} was not found (note the 'd' in {user_unit}). Re-run ./install.sh --deps "
                "to install skwd-deck-bin, then check systemctl --user status skwd-walld.service.",
                file=sys.stderr,
            )
    elif subprocess.run(
        ["systemctl", "--user", "is-active", "--quiet", user_unit], check=False
    ).returncode != 0:
        # skwd-walld is required for Dynamic You wallpapers; enable and start it automatically.
        result = subprocess.run(["systemctl", "--user", "enable", "--now", user_unit], check=False)
        if result.returncode == 0:
            print(f"Enabled and started {user_unit}.")
        else:
            print(f"Could not start {user_unit} right now. Check systemctl --user status {user_unit}.", file=sys.stderr)


def pull_updates(dry_run):
    if not (ROOT / ".git").exists():
        raise ValueError(f"{ROOT} is not a git checkout. Clone the repository or pass --no-pull to deploy local files.")
    if not shutil.which("git"):
        raise ValueError("git is required for --update.")
    branch = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--abbrev-ref", "HEAD"],
                            text=True, capture_output=True, check=True).stdout.strip()
    upstream = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"],
                              text=True, capture_output=True)
    if upstream.returncode != 0:
        raise ValueError(f"Branch '{branch}' has no upstream tracking branch. Pull manually or pass --no-pull.")
    dirty = subprocess.run(["git", "-C", str(ROOT), "status", "--porcelain", "--untracked-files=no"],
                           text=True, capture_output=True, check=True).stdout.strip()
    if dirty:
        raise ValueError(
            "Repository has uncommitted changes to tracked files. Commit or stash them first, "
            "or run with --update --no-pull to deploy local files."
        )
    before = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
                            text=True, capture_output=True, check=True).stdout.strip()
    print(f"Checking {upstream.stdout.strip()} for updates...")
    subprocess.run(["git", "-C", str(ROOT), "fetch", "--quiet"], check=True)
    incoming = subprocess.run(["git", "-C", str(ROOT), "log", "--oneline", "HEAD..@{u}"],
                              text=True, capture_output=True, check=True).stdout.strip()
    if not incoming:
        print(f"Already up to date at {before}.")
        return False
    print("Incoming commits:")
    for line in incoming.splitlines():
        print(f"  {line}")
    if dry_run:
        return False
    subprocess.run(["git", "-C", str(ROOT), "pull", "--ff-only"], check=True)
    after = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
                           text=True, capture_output=True, check=True).stdout.strip()
    print(f"Updated checkout: {before} -> {after}")
    return True


def post_deploy_refresh(updating, deps):
    skwd_helper = CONFIG / "quickshell/scripts/skwd_catalog.py"
    if skwd_helper.is_file() and (CONFIG / "skwd-wall-v2/config.json").is_file():
        subprocess.run([sys.executable, "-B", str(skwd_helper), "sync-config"],
                       stdout=subprocess.DEVNULL, check=False)
    if shutil.which("fc-cache"):
        subprocess.run(["fc-cache", "-f"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    if deps:
        # Optional Qt plugin. Keep the QML/Pillow tools usable if compilation fails.
        builder = CONFIG / "quickshell/scripts/snip-native/build.sh"
        if subprocess.run(["bash", str(builder)]).returncode:
            print("Native screenshot tools unavailable. Using the built-in editor.", file=sys.stderr)
    if updating and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        if shutil.which("hyprctl"):
            res = subprocess.run(["hyprctl", "reload"], capture_output=True, text=True, check=False)
            if res.returncode == 0:
                print("Reloaded Hyprland configuration.")
            else:
                print("Could not reload Hyprland automatically; run 'hyprctl reload'.", file=sys.stderr)
        reloader = CONFIG / "quickshell/reload.sh"
        if reloader.is_file():
            res = subprocess.run(["bash", str(reloader), "--restart"], check=False)
            if res.returncode == 0:
                print("Restarted Quickshell.")
            else:
                print("Could not restart Quickshell automatically; run '~/.config/quickshell/reload.sh --restart'.", file=sys.stderr)


def package_installed(name):
    return subprocess.run(["pacman", "-Qq", name], stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).returncode == 0


def select_backup(name):
    root = backup_root()
    if name == "latest":
        for directory in sorted(root.glob("install-*"), reverse=True):
            if (directory / "manifest.json").is_file():
                candidate = Backup(directory)
                if candidate.data["status"] == "complete":
                    return candidate
        raise ValueError(f"No completed install backup in {root}")
    if Path(name).name != name or not re.fullmatch(r"install-[\w-]+", name):
        raise ValueError("Use an install snapshot ID or 'latest'")
    candidate = Backup(root / name)
    if candidate.data["status"] not in ("complete", "pending") or not candidate.data["paths"]:
        raise ValueError(f"Install backup {name} is {candidate.data['status']} and has no restorable installation.")
    return candidate


def rollback(name, dry_run, yes):
    backup = select_backup(name)
    print(f"Restore from {backup.directory}:")
    for target, original in backup.data["paths"].items():
        print(f"  {'restore' if original else 'remove':9} {target}")
    if dry_run:
        return
    if not yes and not confirm("Restore these paths and keep a recovery copy of their current contents?"):
        print("Rollback cancelled.")
        return
    recovery = Backup.create("pre-rollback")
    for target in backup.data["paths"]:
        recovery.remember(Path(target))
    try:
        backup.restore()
    except BaseException:
        recovery.restore()
        raise
    recovery.status("complete")
    backup.status("restored")
    print(f"Restored. The previous installed state was saved in {recovery.directory}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true", help="show the changes without writing files")
    parser.add_argument("--yes", "-y", action="store_true", help="accept the preview and retain saved app choices by default")
    parser.add_argument("--update", "-u", action="store_true",
                        help="pull latest changes (fast-forward), redeploy configs preserving preferences, and reload the live session")
    parser.add_argument("--no-pull", action="store_true",
                        help="with --update, skip git pull and redeploy the current checkout")
    parser.add_argument("--from-pull", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--deps", "--install", "-i", dest="deps", action="store_true",
                        help="install missing Arch/AUR dependencies, build hyprglass and enable skwd-walld (default on fresh Arch installs)")
    parser.add_argument("--no-deps", dest="deps", action="store_false", help="deploy configs only")
    parser.set_defaults(deps=None)
    parser.add_argument("--enable-services", action="store_true",
                        help="after --deps, start NetworkManager, BlueZ and skwd-walld if eligible")
    parser.add_argument("--browser", "-b", choices=("zen", "helium"), help="set the Dynamic You browser shortcut")
    parser.add_argument("--shell-scale", type=float, help="set this user's Quickshell multiplier (default 1.00 on fresh installs)")
    parser.add_argument("--apps", help=f"comma-separated choices ({', '.join(APPS)}), all, or none")
    parser.add_argument("--rollback", nargs="?", const="latest", metavar="INSTALL_ID", help="restore a previous install")
    args = parser.parse_args()
    if args.shell_scale is not None and not 0.01 <= args.shell_scale <= 10:
        parser.error("Use a positive shell scale between 0.01 and 10.")
    if args.deps is None:
        on_arch = bool(shutil.which("pacman") and Path("/etc/arch-release").exists())
        args.deps = bool(on_arch and not args.update and missing_required_deps())
    if args.enable_services and not args.deps:
        parser.error("--enable-services requires --deps")
    if args.no_pull and not args.update:
        parser.error("--no-pull requires --update")
    if os.geteuid() == 0:
        raise ValueError("Run the installer as the desktop user, without sudo.")
    if is_tape() and not args.dry_run:
        raise ValueError("A Tapes-managed desktop is active. Eject the tape before installing or restoring a standalone desktop.")
    if args.rollback:
        if args.dry_run:
            rollback(args.rollback, True, args.yes)
        else:
            with locked():
                rollback(args.rollback, False, args.yes)
        return

    if args.update and not args.no_pull and not args.from_pull:
        if pull_updates(args.dry_run):
            # Re-exec the newly pulled installer so updates always use current logic and package lists.
            os.execv(sys.executable, [sys.executable, str(ROOT / "scripts/install.py"), *sys.argv[1:], "--from-pull"])

    mode_label = "update" if args.update else "install"
    print(f"Dynamic You · extras ({mode_label}) · {ROOT}")
    if args.shell_scale is not None:
        print(f"  Shell scale: {args.shell_scale:.2f}")
    prefs = preferences()
    choices = integration_choices(args, prefs)
    browser = args.browser or prefs.get("browserShortcut")
    if browser not in ("zen", "helium"):
        browser = None
    changes = install_plan(args.deps, args.shell_scale)
    print_plan(changes, choices, args.deps)
    if args.update:
        print("  Live reload: reload Hyprland and restart Quickshell if running")
    if browser:
        print(f"  Browser shortcut: {browser}")
    if args.dry_run:
        return
    if not args.yes and not confirm(f"{'Update' if args.update else 'Install'} Dynamic You using this plan?", default=True):
        print(f"{'Update' if args.update else 'Installation'} cancelled.")
        return
    if args.deps:
        install_deps(choices, browser, yes=args.yes)

    with locked():
        changes = install_plan(args.deps, args.shell_scale)
        state = backup_root().resolve()
        if any(change.action != "keep" and state.is_relative_to(change.target.resolve())
               for change in changes):
            raise ValueError("The backup directory must be outside the paths being installed.")
        backup = Backup.create("install")
        print(f"Saving originals in {backup.directory}")
        with tempfile.TemporaryDirectory(prefix="stage-", dir=backup.directory) as directory:
            try:
                current = preferences()
                settings = {**current, "integrations": choices}
                if browser:
                    settings["browserShortcut"] = browser
                prepared = prepare(changes, Path(directory), settings, backup, browser, args.shell_scale)
                if any(change.action == "provision OCR" for change in changes):
                    backup.remember(OCR_RUNTIME)
                    replace(OCR_RUNTIME)
                    subprocess.run([sys.executable, OCR_HELPER, "setup-rapid"], check=True)
                    if not rapid_runtime_ready():
                        raise ValueError("RapidOCR was installed but failed its runtime check.")
                for target, payload in prepared:
                    backup.remember(target)
                    replace(target, payload)
            except BaseException:
                backup.restore()
                backup.status("failed")
                raise
            backup.status("complete")
    post_deploy_refresh(args.update, args.deps)
    if args.deps:
        configure_services(args.enable_services, sys.stdin.isatty() and not args.yes)
    if args.update:
        print("Updated. Live changes reload automatically when inside Hyprland.")
    else:
        print("Installed. Start a Hyprland session to apply the desktop and selected app colors.")
    print(f"Rollback: ./install.sh --rollback {backup.directory.name}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Dynamic You: {error}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)
