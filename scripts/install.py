#!/usr/bin/env python3
"""Install Dynamic You with a preview, saved app choices and rollback."""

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
import shlex
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "quickshell/scripts/matugen"))
from backups import Backup, backup_root, copy, exists, replace
from shell_release import Releases, atomic_write, outside, plain
import session_health as health
from release_layout import adapt_scripts, adapt_session
import desktop_bootstrap as bootstrap
from desktop_checks import validate_lua, validate_palette
from desktop_manifest import BROWSERS, SKWD


HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
BIN = Path(os.environ.get("XDG_BIN_HOME") or HOME / ".local/bin")
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state")
RELEASES = Releases(CONFIG, STATE, BIN)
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
            print("Ignoring retired Zen color integration. Browser profiles stay untouched.", file=sys.stderr)
        if names == {"all"}:
            names = set(APPS)
        elif names == {"none"}:
            names = set()
        if names - APPS.keys():
            raise ValueError(f"Unknown app integration(s): {', '.join(sorted(names - APPS.keys()))}")
        enabled = {app: app in names for app in APPS}
    if getattr(args, "terminal", None) == "keep":
        enabled.update(kitty=False, starship=False)
    return enabled


def is_tape():
    root = (HOME / ".tapes").resolve()
    return any((CONFIG / name).resolve().is_relative_to(root)
               for name in ("hypr", "quickshell", "active-theme"))


@contextmanager
def locked():
    directory = plain(outside(backup_root(), RELEASES.qs))
    directory.mkdir(parents=True, exist_ok=True)
    with plain(directory / ".lock").open("a") as lock:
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


def installed_pkg_version(pkg):
    if not shutil.which("pkg-config"):
        return ""
    result = subprocess.run(
        ["pkg-config", "--modversion", pkg],
        text=True, capture_output=True, check=False,
    )
    if result.returncode == 0 and result.stdout.strip():
        match = re.search(r"(\d+\.\d+\.\d+)", result.stdout.strip())
        if match:
            return match.group(1)
    return ""


def installed_hyprland_version():
    ver = installed_pkg_version("hyprland")
    if ver:
        return ver
    ver = runtime_version("Hyprland")
    return ".".join(map(str, ver)) if ver else ""


def hyprglass_links_ok(so_path=None):
    target = HYPRGLASS_SO if so_path is None else so_path
    if not shutil.which("ldd"):
        return True
    try:
        result = subprocess.run(
            ["ldd", str(target)], env={**os.environ, "LC_ALL": "C"},
            text=True, capture_output=True, check=False, timeout=8,
        )
    except (OSError, subprocess.SubprocessError):
        return False
    return result.returncode == 0 and "not found" not in result.stdout and "not found" not in result.stderr


def hyprglass_ready(hypr_ver=None):
    if not HYPRGLASS_SO.is_file():
        return False
    ver = installed_hyprland_version() if hypr_ver is None else hypr_ver
    if not ver:
        return False
    # Rebuild if any linked shared library (e.g. libhyprgraphics.so.*) broke after a system upgrade.
    if not hyprglass_links_ok(HYPRGLASS_SO):
        return False
    if HYPRGLASS_META.is_file():
        try:
            meta = json.loads(HYPRGLASS_META.read_text())
            hg_ver = installed_pkg_version("hyprgraphics")
            if isinstance(meta, dict) and meta.get("hyprlandVersion") == ver:
                recorded_hg = meta.get("hyprgraphicsVersion")
                return not (hg_ver and recorded_hg and recorded_hg != hg_ver)
            return False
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
        if not hyprglass_links_ok(built_so):
            raise OSError("New HyprGlass build has unresolved dependencies. Keeping the installed plugin.")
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
            hg_ver = installed_pkg_version("hyprgraphics")
            meta = {"hyprlandVersion": ver, "branch": branch, "commit": commit}
            if hg_ver:
                meta["hyprgraphicsVersion"] = hg_ver
            Path(tmp_meta).write_text(json.dumps(meta, indent=2) + "\n")
            os.replace(tmp_meta, HYPRGLASS_META)
        except BaseException:
            Path(tmp_meta).unlink(missing_ok=True)
            raise
        print(f"Installed hyprglass plugin to {HYPRGLASS_SO}")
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


def session_target(separate):
    return CONFIG / ("dynamic-you/hypr" if separate else "hypr")


def resolve_options(args, prior):
    layout = prior.get("sessionLayout") if prior.get("sessionFiles") else None
    args.separate = (args.separate_session or layout == "separate" or
                     (layout != "standard" and exists(CONFIG / "hypr")))
    if args.terminal is None:
        args.terminal = prior.get("terminal", "studio")
    if args.terminal not in ("studio", "keep"):
        raise ValueError("Invalid terminal preference")
    args.extra_set = bootstrap.extra_choices(args.extras) if args.extras is not None else set(
        prior.get("extras", bootstrap.EXTRAS)) & bootstrap.EXTRAS
    args.languages = (args.ocr_languages.split(",") if args.ocr_languages else prior.get("ocrLanguages", []))
    if not all(re.fullmatch(r"[a-z]{3}(?:[-_][a-z]+)?", lang) for lang in args.languages):
        raise ValueError("Use Tesseract package suffixes such as eng,kor,jpn.")
    if args.ocr_languages:
        args.extra_set.add("ocr")


def check_session_target(args, prior):
    target = plain(session_target(args.separate))
    if exists(target) and (not target.is_dir() or not prior.get("sessionFiles") or
                           prior.get("sessionLayout") != ("separate" if args.separate else "standard")):
        raise ValueError(f"Preserving unmanaged session at {target}. Choose another XDG_CONFIG_HOME.")


def merge_session(target, stage, prefs):
    # Save the shipped hashes, never a hash of a local edit. A second upgrade
    # must keep recognizing the same user changes.
    old = prefs.get("sessionFiles", {})
    stock = {}
    for path in sorted(stage.rglob("*")):
        rel = path.relative_to(stage)
        existing = target / rel
        if existing.is_symlink():
            raise ValueError(f"Preserving linked session file {existing}. Use --separate-session.")
        if not path.is_file():
            continue
        stock[str(rel)] = hashlib.sha256(path.read_bytes()).hexdigest()
        if existing.is_file() and old.get(str(rel)) != hashlib.sha256(existing.read_bytes()).hexdigest():
            shutil.copy2(existing, path)
    prefs["sessionFiles"] = stock
    retain_extras(target, stage)


def install_plan(deps=False, shell_scale=None, *, preview=False, shell_only=False, separate=False,
                 extras=None, theme=None, terminal="studio"):
    if shell_only:
        changes = []
        if shell_scale is not None:
            changes.append(Change(CONFIG / "dynamic-you/shell-scale", None, "set shell scale"))
        for target, source, action in (
            (SHELL_FONTS, ROOT / "quickshell/assets/fonts", "install"),
            (CONFIG / "themes", ROOT / "themes", "install"),
            (CONFIG / "active-theme", None, "initialize"),
        ):
            if not exists(target):
                changes.append(Change(target, source, action))
        return changes
    extras = bootstrap.EXTRAS if extras is None else extras
    module_names = [
        "scripts", "themes",
        "kitty", "fastfetch", "fish", "nvim", "yazi", "krabby", "eza"
    ]
    if terminal == "keep":
        module_names = [name for name in module_names if name not in {"kitty", "fastfetch", "krabby"}]
    changes = [Change(session_target(separate), ROOT / "hypr", "install")]
    changes.extend(Change(CONFIG / name, ROOT / name, "install")
                   for name in module_names if (ROOT / name).exists())
    skwd_config = CONFIG / "skwd-wall-v2/config.json"
    if "skwd" in extras and not exists(skwd_config):
        changes.append(Change(skwd_config, ROOT / "skwd-wall-v2/config.json", "install"))
    zsh_directory = Path(os.environ.get("ZDOTDIR") or HOME)
    for name in (("zshrc", "zshenv") if terminal == "studio" else ()):
        target = zsh_directory / f".{name}"
        action = "keep" if exists(target) else "install"
        if name == "zshrc" and action == "install" and not separate:
            # Never point a new startup file at someone else's shell modules.
            modules = CONFIG / "zsh/dynamic-you"
            if exists(modules) or (CONFIG / "zsh").is_symlink() or (
                    exists(CONFIG / "zsh") and not (CONFIG / "zsh").is_dir()):
                action = "keep"
            else:
                changes.append(Change(modules, ROOT / "zsh/dynamic-you", "install"))
        changes.append(Change(target, ROOT / "zsh" / name, action))
    if terminal == "studio" and (ROOT / "starship.toml").is_file():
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
    if (not theme or theme == "Afterglow") and not (CONFIG / "active-theme/quickshell-colors.json").is_file():
        shade = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "dynamic-you/shades/Afterglow"
        if not exists(shade):
            changes.append(Change(shade, None, "seed shade"))
    if deps and "ocr" in extras:
        changes.append(Change(OCR_RUNTIME, None, "check OCR" if preview else
                              "keep" if rapid_runtime_ready() else "provision OCR"))
    if deps and "hyprglass" in extras:
        changes.append(Change(HYPRGLASS_SO, None, "check hyprglass" if preview else
                              "keep" if hyprglass_ready() else "build hyprglass"))
    # A standalone desktop must still work after the checkout is moved.
    wallpapers = HOME / "Pictures/Wallpapers"
    changes.append(Change(wallpapers, ROOT / "Wallpapers", "keep" if exists(wallpapers) else "install"))
    if wallpapers.is_dir() and not wallpapers.is_symlink():
        for folder in sorted((ROOT / "Wallpapers").iterdir()):
            if folder.is_dir() and not exists(wallpapers / folder.name):
                changes.append(Change(wallpapers / folder.name, folder, "install"))
    optional_links = {
        BIN / "lock-screen.sh": CONFIG / "hypr/scripts/lock-screen.sh",
        BIN / "hotspot": CONFIG / "scripts/hotspot.sh",
    }
    for name in ("apply-theme.sh", "init-wallpaper.sh", "osd-control.sh", "screenshot.sh"):
        optional_links[BIN / name] = CONFIG / "scripts" / name
    changes.extend(Change(dest, source, "keep" if exists(dest) else "link")
                   for dest, source in optional_links.items())
    # A separate session needs no replacement shell profiles, app configs or global script links.
    result = []
    for change in changes:
        if change.target == session_target(separate) or change.target == SETTINGS:
            result.append(change)
        elif separate and (change.target.name in (set(module_names) - {"themes"}) |
                           {".zshrc", ".zshenv", "gtk-3.0", "gtk-4.0", "starship.toml", "yami-75a868"}
                           or change.action == "link"):
            continue
        elif exists(change.target) and change.action in ("install", "initialize"):
            result.append(Change(change.target, change.source, "keep"))
        else:
            result.append(change)
    return result


def print_plan(changes, selected, deps, shell_only, extras):
    for change in changes:
        backup = " (back up existing)" if change.action not in ("keep", "link") and exists(change.target) else ""
        print(f"  {change.action:16} {change.target}{backup}")
    print("  App colors: " + (", ".join(app for app in APPS if selected[app]) or "none"))
    if deps:
        missing_skwd = "skwd" in extras and bool(skwd_missing())
        aur_helper = shutil.which("paru") or shutil.which("yay")
        print("  Arch packages: install missing packages (sudo required)")
        if missing_skwd:
            how = f"via {Path(aur_helper).name}" if aur_helper else "bootstrapping yay-bin first"
            print(f"  AUR packages: skwd-deck-bin, skwd-paper-bin ({how})")
        print("  Optional features: " + (", ".join(sorted(extras)) or "none"))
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


def initialize_theme(stage, old, theme=None):
    stage.mkdir()
    retain_extras(old, stage)
    preset = ROOT / "themes" / (theme or "Afterglow")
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
        if not chosen and not library.is_symlink():
            target = library / preset.name
            folder = target if exists(target) else ROOT / "Wallpapers" / preset.name
            image = next((f for f in sorted(folder.iterdir()) if f.suffix.lower() in
                          (".jpg", ".jpeg", ".png", ".webp") and f.is_file()), None) if folder.is_dir() else None
            if image:
                chosen = target / image.name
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


def configure_session(target, payload, prefs, browser, separate, *, preview=False):
    adapt_session(payload, separate, "hyprglass" in prefs.get("extras", []) and not preview and hyprglass_ready())
    browser_bin = {"zen": "zen-browser", "helium": "helium-browser"}.get(browser)
    if not browser_bin:
        prior_keybinds = target / "modules/keybinds.lua"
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
    merge_session(target, payload, prefs)


def prepare(changes, stage, prefs, backup, browser, shell_scale=None, *, separate=False, theme=None):
    prepared = []
    for number, change in enumerate(changes):
        if change.action in ("keep", "provision OCR", "build hyprglass"):
            continue
        payload = stage / str(number)
        if change.action == "install":
            if change.target == CONFIG / "scripts":
                # Never deploy local credentials, interpreter caches or the checkout installer.
                ignored = ["__pycache__", "*.pyc", "hotspot.json", "default_vpn", "*.qslog", "*.orig", "*.bak", ".git"]
                ignored += ["install.py", "install-battery-limit.sh", "desktop_manifest.py", "desktop_plan.py", "feature_catalog.py",
                            "dynamic-you", "shell_release.py", "release_layout.py", "desktop_bootstrap.py", "desktop_checks.py", "desktop_doctor.py", "session_health.py"]
                shutil.copytree(change.source, payload, symlinks=True, ignore=shutil.ignore_patterns(*ignored))
                adapt_scripts(payload)
            elif change.target == session_target(separate):
                # The tape switcher targets the legacy root shell. Do not ship it in a standalone session.
                shutil.copytree(change.source, payload, symlinks=True,
                                ignore=shutil.ignore_patterns("switch-tape.sh", "__pycache__", "*.pyc"))
            else:
                copy(change.source, payload)
            if change.target == CONFIG / "kitty" and not Path("/usr/bin/zsh").is_file():
                # Leave Kitty on the user's login shell when installing without Zsh.
                conf = payload / "kitty.conf"
                conf.write_text(conf.read_text().replace("shell /usr/bin/zsh\n", ""))
            for subdir in EXECUTABLE_SUBDIRS.get(change.target.name, ()):
                make_scripts_executable(payload / subdir)
            if change.target == SHELL_FONTS:
                flex = ROOT / "quickshell/modules/lucidwifi"
                for name in ("GoogleSansFlex.ttf", "OFL-GoogleSansFlex.txt"):
                    copy(flex / name, payload / name)
            if change.target == session_target(separate):
                configure_session(change.target, payload, prefs, browser, separate)
            else:
                retain_extras(change.target, payload)
        elif change.action == "set shell scale":
            payload.write_text(f"{shell_scale:.2f}\n")
        elif change.action == "seed shade":
            payload.write_text("tonal-spot\n")
        elif change.action == "initialize":
            initialize_theme(payload, change.target, theme)
        elif change.action == "link":
            payload.symlink_to(change.source)
        else:
            payload.write_text(json.dumps({**prefs, "installId": backup.directory.name}, indent=2) + "\n")
        prepared.append((change.target, payload))
    full = any(dest == session_target(separate) for dest, _ in prepared)
    if full:
        session = next(payload for dest, payload in prepared if dest == session_target(separate))
        validate_lua(session, compositor=True)
    # Seed the theme-tinted pixel cursor and GTK cursor settings atomically so fresh installs match out of the box.
    cursor_source = ROOT / "icons/yami-75a868/cursors"
    active_stage = next((payload for dest, payload in prepared if dest == CONFIG / "active-theme"), None)
    if active_stage:
        validate_palette(active_stage / "material.json")
    if (full and not separate and not exists(DATA / "icons/default") and cursor_source.is_dir()
            and active_stage and (active_stage / "material.json").is_file()):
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
    version = re.search(r"(\d+)\.(\d+)\.(\d+)", (result.stdout or "") + (result.stderr or ""))
    return tuple(map(int, version.groups())) if version else ()


SKWD_TOOLS = tuple(tool for group in SKWD.values() for tool in group)


def skwd_missing():
    # Local binaries alone do not provide the systemd service used by the picker.
    missing = [name for name in SKWD_TOOLS if not has_command(name)]
    unit = "skwd-walld.service"
    if not any((base / unit).is_file() for base in
               (CONFIG / "systemd/user", Path("/etc/systemd/user"), Path("/usr/lib/systemd/user"))):
        missing.append(unit)
    return missing


def ensure_aur_helper():
    helper = shutil.which("paru") or shutil.which("yay")
    if helper:
        return helper
    print("No AUR helper found; bootstrapping yay-bin from the AUR...")
    pac_flags = ["--needed", "--noconfirm"]
    subprocess.run(["sudo", "pacman", "-S", *pac_flags, "base-devel", "git"], check=True)
    with tempfile.TemporaryDirectory(prefix="dy-yay-bin-") as tmp:
        yay_dir = Path(tmp) / "yay-bin"
        subprocess.run(
            ["git", "clone", "--depth", "1", "https://aur.archlinux.org/yay-bin.git", str(yay_dir)],
            check=True,
        )
        mk_flags = ["-si", "--needed", "--noconfirm"]
        subprocess.run(["makepkg", *mk_flags], cwd=yay_dir, check=True)
    helper = shutil.which("yay") or shutil.which("paru")
    if not helper:
        raise ValueError("yay-bin build finished, but yay is still not on PATH.")
    return helper


def install_deps(selected, browser, updating=False, *, shell_only=False, extras=None, languages=()):
    extras = bootstrap.EXTRAS if extras is None else extras
    bootstrap.preflight(HOME, not shell_only)
    names = bootstrap.packages(not shell_only, extras, languages, selected, browser)
    if package_installed("pulseaudio"):
        names.difference_update(("pipewire-pulse", "wireplumber"))
        print("Keeping the existing PulseAudio server.")
    if package_installed("pipewire-media-session"):
        names.discard("wireplumber")
    if not bootstrap.hardware("power") or bootstrap.service_present(bootstrap.POWER_PROVIDERS):
        names.discard("power-profiles-daemon")
    needed = {pkg for pkg in names if not package_installed(pkg)}
    if bootstrap.service_present(bootstrap.NETWORK_PROVIDERS):
        needed.discard("networkmanager")
    if runtime_version("qs") >= (0, 3, 2):
        needed.discard("quickshell")
    else:
        needed.add("quickshell")
    core = sorted(needed & bootstrap.ESSENTIAL)
    flags = ["--needed", "--noconfirm"]
    # Ask pacman to resolve the transaction, including virtual providers and
    # dependencies, before requesting sudo or writing any desktop files.
    if core:
        subprocess.run(["pacman", "-Sp", "--needed", *core], stdout=subprocess.DEVNULL, check=True)
    print("Requesting sudo access to install required packages...")
    subprocess.run(["sudo", "-v"], check=True)
    if core:
        subprocess.run(["sudo", "pacman", "-S", *flags, *core], check=True)
    if runtime_version("qs") < (0, 3, 2):
        raise ValueError("Install Quickshell 0.3.2 or later with Quickshell.Networking support and retry.")
    bootstrap.validate_runtime(not shell_only)
    retry = "./install.sh " + ("--shell-only" if shell_only else "--full") + " --deps --update --no-pull"
    extra_packages = sorted(needed - bootstrap.ESSENTIAL)
    if extra_packages:
        def add(packages):
            subprocess.run(["sudo", "pacman", "-S", *flags, *packages], check=True)
        try:
            add(extra_packages)
        except subprocess.CalledProcessError:
            # One unavailable language pack must not prevent unrelated installs.
            for pkg in extra_packages:
                bootstrap.optional(pkg, lambda: add([pkg]), "sudo pacman -S --needed " + pkg)

    if "skwd" in extras:
        missing = skwd_missing()
        if missing:
            def install_skwd():
                packages = [name for name, tools in SKWD.items()
                            if set(tools).intersection(missing) or
                            (name == "skwd-deck-bin" and "skwd-walld.service" in missing)]
                subprocess.run([ensure_aur_helper(), "-S", "--noconfirm", *packages], check=True)
                remaining = skwd_missing()
                if remaining:
                    raise ValueError("Still missing " + ", ".join(remaining))
            bootstrap.optional("Skwd wallpapers", install_skwd, retry)
    if shell_only:
        return
    if browser:
        executable, package = BROWSERS[browser]
        if not shutil.which(executable) and not package_installed(package):
            bootstrap.optional(browser, lambda: subprocess.run(
                [ensure_aur_helper(), "-S", *flags, package], check=True), retry + " --browser " + browser)
    if "hyprglass" in extras:
        bootstrap.optional("HyprGlass", build_hyprglass, retry)
    if "battery" in extras and Path("/run/systemd/system").is_dir():
        def battery_limit():
            battery = runpy.run_path(str(ROOT / "quickshell/scripts/battery_telemetry.py"))
            if battery["find_charge_threshold_control"]():
                subprocess.run(["sudo", "bash", str(ROOT / "scripts/install-battery-limit.sh")], check=True)
        bootstrap.optional("charge limit", battery_limit, retry)


def configure_services(extras=None, separate=False):
    extras = bootstrap.EXTRAS if extras is None else extras
    units = []
    if not bootstrap.service_present(bootstrap.NETWORK_PROVIDERS):
        units.append("NetworkManager.service")
    if "bluetooth" in extras and bootstrap.hardware("bluetooth"):
        units.append("bluetooth.service")
    if "power" in extras and bootstrap.hardware("power") and not bootstrap.service_present(bootstrap.POWER_PROVIDERS):
        units.append("power-profiles-daemon.service")
    for unit in units:
        if bootstrap.service_present((unit.removesuffix(".service"),)):
            continue
        bootstrap.optional(unit, lambda: subprocess.run(
            ["sudo", "systemctl", "enable", "--now", unit], check=True))
    # A parallel desktop starts Skwd only inside its own session.
    if separate or "skwd" not in extras:
        return
    unit = "skwd-walld.service"
    online = subprocess.run(["systemctl", "--user", "daemon-reload"], check=False).returncode == 0
    if online:
        subprocess.run(["systemctl", "--user", "enable", "--now", unit], check=True)
        subprocess.run(["systemctl", "--user", "is-active", "--quiet", unit], check=True)
    else:
        subprocess.run(["systemctl", "--user", "--no-reload", "enable", unit], check=True)
        print(f"Enabled {unit} for next login. No user bus is available yet.")


def pull_updates():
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
    subprocess.run(["git", "-C", str(ROOT), "pull", "--ff-only"], check=True)
    after = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
                           text=True, capture_output=True, check=True).stdout.strip()
    print(f"Updated checkout: {before} -> {after}")
    return True


def post_deploy_refresh(updating, deps, release, previous, shell_only, extras, separate):
    skwd_helper = release / "scripts/skwd_catalog.py"
    if not shell_only and not separate and "skwd" in extras and skwd_helper.is_file() and (CONFIG / "skwd-wall-v2/config.json").is_file():
        subprocess.run([sys.executable, "-B", str(skwd_helper), "sync-config"],
                       stdout=subprocess.DEVNULL, check=False)
    if shutil.which("fc-cache") and SHELL_FONTS.is_dir():
        subprocess.run(["fc-cache", str(SHELL_FONTS)], stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, check=False)
    if deps:
        builder = release / "scripts/snip-native/build.sh"
        if subprocess.run(["bash", str(builder)]).returncode:
            print("Native screenshot tools unavailable. Using the built-in editor.", file=sys.stderr)
        if not shell_only:
            bootstrap.optional("desktop services", lambda: configure_services(extras, separate))
    if updating and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        if not shell_only and os.getenv("DYNAMIC_YOU_HYPR_DIR") == str(session_target(separate)) and shutil.which("hyprctl"):
            subprocess.run(["hyprctl", "reload"], capture_output=True, check=False)


def switch_running(previous, release):
    """Only hand off a responding instance, scoped to its exact path."""
    if previous == release or not previous or not os.getenv("HYPRLAND_INSTANCE_SIGNATURE"):
        return False
    if not health.ready(previous):
        return False
    health.stop(previous)
    if release:
        health.start(release)
    return True


def write_history(owned):
    atomic_write(RELEASES.record, json.dumps(owned, indent=2).encode())


def recover_running(release, previous):
    if release:
        try:
            health.stop(release)
        except (OSError, subprocess.SubprocessError):
            pass
    if previous and not health.ready(previous):
        health.start(previous)


def package_installed(name):
    return subprocess.run(["pacman", "-Qq", name], stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).returncode == 0


def select_backup(name):
    root = backup_root()
    if name == "latest":
        for directory in sorted(root.glob("install-*"), key=lambda p: p.stat().st_mtime_ns, reverse=True):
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
    # Old installer snapshots could replace an entire shell tree. Never restore those.
    for name in [*backup.data["paths"], *backup.data.get("created_dirs", [])]:
        if "quickshell" in Path(name).parts:
            raise ValueError(f"Refusing legacy rollback into a Quickshell tree: {name}")
        outside(Path(name), RELEASES.qs)
    previous = RELEASES.selected() if "release" in backup.data else None
    print(f"Restore from {backup.directory}:")
    print("File rollback keeps every release. System packages, services and login menu entries are unchanged.")
    bootstrap.show_changes(backup.data.get("system_changes", {}))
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
    history = RELEASES.ownership()
    restored = None
    running = previous and os.getenv("HYPRLAND_INSTANCE_SIGNATURE") and health.ready(previous)
    try:
        backup.restore()
        if "release" in backup.data:
            restored = RELEASES.selected()
            if restored and not (restored / "shell.qml").is_file():
                raise ValueError("The prior release is missing. Keeping the current installation.")
            updated = dict(history)
            health.restore_profile(updated, backup)
            write_history(updated)
            if running:
                switch_running(previous, restored)
    except BaseException:
        recovery.restore()
        if history:
            write_history(history)
        if running and restored != previous:
            recover_running(restored, previous)
        raise
    recovery.status("complete")
    backup.status("restored")
    print(f"Restored. The previous installed state was saved in {recovery.directory}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--shell-only", action="store_true", help="add just Dynamic You alongside existing shells")
    mode.add_argument("--full", action="store_true", help="deploy the full desktop, including Hyprland and app configs")
    parser.add_argument("--separate-session", action="store_true",
                        help="install the full desktop in a separate Hyprland directory (automatic on existing desktops)")
    parser.add_argument("--login", choices=("tty", "menu", "sddm"), default="tty",
                        help="TTY launcher, system login menu, or menu plus SDDM if no manager is present")
    parser.add_argument("--terminal", choices=("studio", "keep"),
                        help="Standard full install only. Seed missing Studio configs or keep terminal settings untouched.")
    parser.add_argument("--extras", help="all, none, or comma-separated " + ", ".join(sorted(bootstrap.EXTRAS)))
    parser.add_argument("--ocr-languages", help="extra Tesseract package suffixes, e.g. kor,jpn")
    parser.add_argument("--theme", choices=sorted(p.name for p in (ROOT / "themes").iterdir() if p.is_dir()),
                        help="initial preset and wallpaper for a new installation")
    parser.add_argument("--import-settings", action="store_true", help="copy missing user preferences and widgets once")
    parser.add_argument("--doctor", action="store_true", help="inspect the selected desktop and report fixes without installing")
    parser.add_argument("--plan", action="store_true", help="preview the proposed additive layout only (never deploy)")
    parser.add_argument("--profile", choices=("auto", "full", "shell-only"),
                        help="select a proposed installation profile (implies --plan)")
    parser.add_argument("--json", action="store_true", help="print the read-only plan and full inventory as JSON")
    parser.add_argument("--dry-run", action="store_true", help="show the changes without writing files")
    parser.add_argument("--yes", "-y", action="store_true", help="skip confirmation when restoring a backup")
    parser.add_argument("--update", "-u", action="store_true",
                        help="pull latest changes (fast-forward), redeploy configs preserving preferences, and reload the live session")
    parser.add_argument("--no-pull", action="store_true",
                        help="with --update, skip git pull and redeploy the current checkout")
    parser.add_argument("--from-pull", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--deps", "--install", "-i", dest="deps", action="store_true",
                        help="install missing Arch/AUR dependencies, build hyprglass and enable skwd-walld (default on Arch installs and updates)")
    parser.add_argument("--no-deps", dest="deps", action="store_false", help="deploy configs only")
    parser.set_defaults(deps=None)
    parser.add_argument("--enable-services", action="store_true",
                        help="after --deps, start NetworkManager, BlueZ and skwd-walld if eligible")
    parser.add_argument("--browser", "-b", choices=("zen", "helium"), help="set the Dynamic You browser shortcut")
    parser.add_argument("--shell-scale", type=float, help="set this user's Quickshell multiplier (default 1.00 on fresh installs)")
    parser.add_argument("--apps", help=f"comma-separated choices ({', '.join(APPS)}), all, or none")
    parser.add_argument("--rollback", nargs="?", const="latest", metavar="INSTALL_ID", help="restore a previous install")
    args = parser.parse_args()
    if args.doctor:
        if args.rollback or args.update or args.plan or args.profile or args.full or args.shell_only or args.separate_session:
            parser.error("Use --doctor alone or with --json.")
        import desktop_doctor
        report = desktop_doctor.diagnose(ROOT, CONFIG, DATA, RELEASES)
        raise SystemExit(desktop_doctor.show(report, args.json))
    if args.separate_session:
        if args.shell_only or args.profile == "shell-only":
            parser.error("A separate session requires the full desktop.")
        if args.profile:
            args.profile = "full"
        else:
            args.full = True
    if args.shell_scale is not None and not 0.01 <= args.shell_scale <= 10:
        parser.error("Use a positive shell scale between 0.01 and 10.")
    if args.profile and (args.shell_only or args.full):
        parser.error("--profile is a preview option. Use --shell-only or --full to install.")
    if args.rollback and (args.shell_only or args.full or args.import_settings):
        parser.error("Choose installation or rollback, not both.")
    if args.deps is None:
        args.deps = bool(shutil.which("pacman") and Path("/etc/arch-release").exists())
    if args.login != "tty" and not args.deps:
        parser.error("A system login menu requires --deps. With --no-deps use the TTY launcher.")
    if args.enable_services and not args.deps:
        parser.error("--enable-services requires --deps")
    if args.no_pull and not args.update:
        parser.error("--no-pull requires --update")
    if args.plan or args.profile or args.json:
        if args.rollback:
            parser.error("Use --rollback --dry-run to preview an existing backup.")
        import desktop_plan
        args.profile = args.profile or ("shell-only" if args.shell_only else "full" if args.full else "auto")
        # Do not follow settings links or load private preferences into the public inventory.
        prior = {}
        settings_issue = None
        for path in (SETTINGS, LEGACY_SETTINGS):
            kind = desktop_plan.path_kind(path)
            if kind == "absent":
                continue
            if kind == "file":
                try:
                    prior = preferences()
                except (OSError, ValueError):
                    settings_issue = f"Unreadable settings at {path}. Using preview defaults."
            else:
                settings_issue = f"Skipped {kind} at {path}. Using preview defaults."
            break
        resolve_options(args, prior)
        selected = integration_choices(args, prior)
        browser = args.browser or prior.get("browserShortcut")
        if browser not in ("zen", "helium"):
            browser = None
        report = desktop_plan.build(ROOT, CONFIG, DATA, BIN, STATE, install_plan(False, args.shell_scale, separate=args.separate, extras=args.extra_set, theme=args.theme, terminal=args.terminal),
                                    args, selected, browser)
        if settings_issue:
            report["conflicts"].append(settings_issue)
        desktop_plan.show(report, args.json)
        return
    if os.geteuid() == 0:
        raise ValueError("Run the installer as the desktop user, without sudo.")
    if not args.dry_run and is_tape():
        raise ValueError("A Tapes-managed desktop is active. Eject the tape before installing or restoring a standalone desktop.")
    if args.rollback:
        if args.dry_run:
            rollback(args.rollback, True, args.yes)
        else:
            with locked():
                rollback(args.rollback, False, args.yes)
        return

    if args.update and not args.no_pull and not args.from_pull and not args.dry_run:
        if pull_updates():
            # Re-exec the newly pulled installer so updates always use current logic and package lists.
            os.execv(sys.executable, [sys.executable, str(ROOT / "scripts/install.py"), *sys.argv[1:], "--from-pull"])

    RELEASES.validate()
    previous = RELEASES.selected()
    prefs = preferences()
    profile = "shell-only" if args.shell_only else "full" if args.full else (
        RELEASES.ownership().get("profile", "shell-only") if previous else
        "shell-only" if any(exists(CONFIG / p) for p in ("hypr", "quickshell", "dynamic-you")) else "full")
    shell_only = profile == "shell-only"
    resolve_options(args, prefs)
    if shell_only and args.login != "tty":
        parser.error("Use --full with --login to install a desktop session.")
    if not shell_only:
        check_session_target(args, prefs)
    if shell_only and args.enable_services:
        parser.error("Shell-only keeps existing services. Use --full to configure services.")
    mode_label = "update" if args.update else "install"
    print(f"Dynamic You · extras ({mode_label}) · {ROOT}")
    if args.shell_scale is not None:
        print(f"  Shell scale: {args.shell_scale:.2f}")
    choices = integration_choices(args, prefs)
    browser = args.browser or prefs.get("browserShortcut")
    if browser not in ("zen", "helium"):
        browser = None
    if args.dry_run:
        print("Current installer preview · local checkout only, no fetch")
    print(f"Profile: {profile}")
    if not shell_only:
        print(f"  Hyprland session {session_target(args.separate)} ({args.login})")
        if args.login != "tty":
            print("  System login menu: Dynamic You" + (" and SDDM if no manager is installed" if args.login == "sddm" else ""))
        if args.theme and exists(CONFIG / "active-theme"):
            print("Keeping the existing active theme.")
    print(f"  add or reuse     {RELEASES.namespace()}/releases/<release-id>")
    print(f"  launcher         {RELEASES.launcher}")
    print(f"  select           {RELEASES.current}")
    if args.import_settings:
        print("  import missing   prefs.json and widgets.json from the existing root shell")
    if not shell_only and not args.separate:
        print(f"  Terminal settings: {args.terminal} (preserve existing files)")
    options = dict(shell_only=shell_only, separate=args.separate, extras=args.extra_set, theme=args.theme, terminal=args.terminal)
    changes = install_plan(args.deps, args.shell_scale, preview=True, **options)
    print_plan(changes, choices, args.deps, shell_only, args.extra_set)
    if args.update:
        print("  Live reload: switch only the previous Dynamic You instance if running")
    if browser:
        print(f"  Browser shortcut: {browser}")
    if args.dry_run:
        with tempfile.TemporaryDirectory(prefix="dy-preview-") as tmp:
            digest = RELEASES.stage(Path(tmp) / "payload", ROOT, make_scripts_executable)
            if not shell_only:
                session = Path(tmp) / "hypr"
                shutil.copytree(ROOT / "hypr", session, symlinks=True,
                                ignore=shutil.ignore_patterns("switch-tape.sh", "__pycache__", "*.pyc"))
                configure_session(session_target(args.separate), session, dict(prefs), browser,
                                  args.separate, preview=True)
                validate_lua(session)
        print(f"Validated candidate {digest[:20]}. The current selection stays unchanged.")
        if previous:
            print(f"Previous selection for recovery: {previous}")
        return
    system_before = bootstrap.system_snapshot() if args.deps else None
    if args.deps:
        try:
            install_deps(choices, browser, args.update, shell_only=shell_only,
                         extras=args.extra_set, languages=args.languages)
        except BaseException:
            bootstrap.show_changes(bootstrap.system_changes(system_before, bootstrap.system_snapshot()))
            raise

    with locked():
        RELEASES.validate()
        previous = RELEASES.selected()
        if not shell_only:
            check_session_target(args, preferences())
        changes = install_plan(args.deps, args.shell_scale, **options)
        for change in changes:
            if change.action != "keep":
                outside(change.target, RELEASES.qs)
        state = backup_root().resolve()
        if any(change.action != "keep" and state.is_relative_to(change.target.resolve())
               for change in changes):
            raise ValueError("The backup directory must be outside the paths being installed.")
        release = RELEASES.publish(ROOT, make_scripts_executable)
        print(f"Release: {release}")
        pending_import = args.import_settings and any(
            (RELEASES.qs / "lucidprefs" / name).is_file() and not exists(RELEASES.current.parent / name)
            for name in ("prefs.json", "widgets.json"))
        if not pending_import and shell_only and previous == release and not changes and RELEASES.ownership().get("profile") == profile and RELEASES.launcher.exists() and (
                RELEASES.launcher.read_bytes() == (ROOT / "scripts/dynamic-you").read_bytes()):
            if system_before:
                bootstrap.show_changes(bootstrap.system_changes(system_before, bootstrap.system_snapshot()))
            print("Already selected. Existing shells and settings are unchanged.")
            return
        history = RELEASES.ownership()
        had_live = bool(args.update and previous and previous != release and
                        os.getenv("HYPRLAND_INSTANCE_SIGNATURE") and health.ready(previous))
        switching = False
        backup = Backup.create("install")
        print(f"Saving originals in {backup.directory}")
        with tempfile.TemporaryDirectory(prefix="stage-", dir=backup.directory) as directory:
            try:
                current = preferences()
                settings = {**current, "integrations": choices}
                if browser:
                    settings["browserShortcut"] = browser
                if not shell_only:
                    settings.update(sessionLayout="separate" if args.separate else "standard",
                                    extras=sorted(args.extra_set), ocrLanguages=args.languages, terminal=args.terminal)
                prepared = prepare(changes, Path(directory), settings, backup, browser, args.shell_scale,
                                   separate=args.separate, theme=args.theme)
                if any(change.action == "provision OCR" for change in changes):
                    def setup_ocr():
                        plain(OCR_RUNTIME)
                        backup.remember(OCR_RUNTIME)
                        replace(OCR_RUNTIME)
                        try:
                            subprocess.run([sys.executable, OCR_HELPER, "setup-rapid"], check=True, timeout=360)
                            if not rapid_runtime_ready():
                                raise ValueError("RapidOCR failed its runtime check.")
                        except (OSError, ValueError, subprocess.SubprocessError):
                            original = backup.data["paths"][str(OCR_RUNTIME)]
                            replace(OCR_RUNTIME, backup.directory / original if original else None)
                            raise
                    bootstrap.optional("RapidOCR", setup_ocr)
                for target, payload in prepared:
                    outside(target, RELEASES.qs)
                    backup.remember(target)
                    replace(target, payload)
                if pending_import:
                    RELEASES.import_settings(ROOT, backup)
                RELEASES.activate(ROOT, release, backup, profile)
                if had_live:
                    switching = True
                    if not switch_running(previous, release):
                        raise RuntimeError("The previous shell stopped responding before handoff")
                    current_history = RELEASES.ownership()
                    current_history.pop("trial", None)
                    write_history(current_history)
                backup.status("complete")
            except BaseException:
                backup.restore()
                write_history(history)
                backup.status("failed")
                if system_before:
                    bootstrap.show_changes(bootstrap.system_changes(system_before, bootstrap.system_snapshot()))
                if switching:
                    print("Startup failed. Restored the previous selector and session files.", file=sys.stderr)
                    recover_running(release, previous)
                raise
    post_deploy_refresh(args.update, args.deps, release, previous, shell_only, args.extra_set, args.separate)
    if not shell_only and args.login != "tty":
        bootstrap.optional("login menu", lambda: bootstrap.login_menu(args.login),
                           f"./install.sh --full --deps --login {args.login}")
    if system_before:
        changes = bootstrap.system_changes(system_before, bootstrap.system_snapshot())
        bootstrap.show_changes(changes)
        with locked():
            # A concurrent first login may have already marked this snapshot failed.
            record = Backup(backup.directory)
            record.data["system_changes"] = changes
            record.save()
    if shell_only:
        print(f"Installed. Run {RELEASES.launcher} start when ready.")
    else:
        print(f"Start from a TTY with {shlex.quote(str(RELEASES.launcher))} session")
        print("Super + Return opens Kitty. Super + Shift + Escape exits to the login screen or TTY.")
        print("File rollback leaves packages, system services and system login menu entries unchanged.")
    print(f"Rollback: ./install.sh --rollback {backup.directory.name}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"Dynamic You: {error}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)
