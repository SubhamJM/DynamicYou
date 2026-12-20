"""Resolve the same wallpaper collection for the cache and carousel.

Prefers Skwd v2's 640px GPU-encoded WebP thumbnail cache (matching matushell's
thumbNameFor convention) and falls back to the Lucid 680x422 JPEG cache.
"""
import json
import os
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
LIBRARY = HOME / "Pictures/Wallpapers"
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache")
ACTIVE = CONFIG / "active-theme"
SKWD_CACHE = CACHE / "skwd-wall-v2"
EXTENSIONS = (".jpg", ".jpeg", ".png", ".webp", ".avif", ".gif", ".mp4", ".webm", ".mkv", ".mov", ".m4v")
VIDEO_EXTS = (".mp4", ".webm", ".mkv", ".mov", ".m4v", ".avi")


def read_value(path):
    try:
        return path.read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def folder_for(theme, library=LIBRARY):
    if not theme or theme in (".", "..") or "/" in theme:
        return library
    for candidate in (library / theme, library / theme.lower()):
        if candidate.is_dir():
            return candidate
    # Unsorted libraries can still show loose files, never other themes.
    return library


def active_wallpaper():
    saved = read_value(ACTIVE / "current-wallpaper.txt")
    if saved and os.path.isfile(saved):
        return saved
    poster = ACTIVE / "current-wallpaper"
    return str(poster.resolve()) if poster.is_file() else ""


def skwd_thumb_for(path: Path, lib_root: Path) -> str:
    """Mirror matushell's thumbNameFor: relative stem with '/' joined by '--'."""
    try:
        rel = path.relative_to(lib_root)
    except ValueError:
        return ""
    stem = str(rel.with_suffix("")).replace(os.sep, "--")
    if not stem:
        return ""
    subdir = "video-thumbs" if path.suffix.lower() in VIDEO_EXTS else "thumbs"
    candidate = SKWD_CACHE / subdir / f"{stem}.webp"
    if candidate.is_file():
        return str(candidate)
    return ""


def scan(theme, custom):
    if not theme or theme.lower() == "default":
        theme = read_value(ACTIVE / "theme-name.txt")
    folder = Path(custom).expanduser().absolute() if custom else folder_for(theme)
    lib_root = LIBRARY.resolve()
    thumbs = CACHE / "lucid/wallpaper-thumbs/680x422"
    index = {p.stem.rpartition("-")[0]: str(p) for p in thumbs.glob("*.jpg")} if thumbs.is_dir() else {}
    entries = []
    for parent, dirs, files in os.walk(folder):
        dirs[:] = [d for d in dirs if not d.startswith(".")] if custom or folder != LIBRARY else []
        for name in files:
            if name.startswith(".") or not name.lower().endswith(EXTENSIONS):
                continue
            path = Path(parent) / name
            try:
                stat = path.stat()
            except OSError:
                continue
            try:
                resolved = path.resolve()
            except OSError:
                resolved = path
            thumb = skwd_thumb_for(resolved, lib_root)
            if not thumb:
                thumb = index.get(f"{stat.st_ino}-{stat.st_size}", "")
            entries.append(dict(name=path.stem, path=str(path), thumb=thumb,
                                mtime=int(stat.st_mtime), temp=False))
    entries.sort(key=lambda item: (-item["mtime"], item["path"]))
    return dict(folder=str(folder), active=active_wallpaper(), entries=entries)


def apply_theme(theme):
    """Restore the last choice within this preset, even after switching away."""
    folder = folder_for(theme)
    if folder == LIBRARY:
        return
    history = ACTIVE / "wallpapers"
    history.mkdir(exist_ok=True)
    current = Path(active_wallpaper())
    if current.is_file() and current.is_relative_to(LIBRARY):
        parts = current.relative_to(LIBRARY).parts
        if len(parts) > 1:
            (history / (parts[0] + ".txt")).write_text(str(current) + "\n", encoding="utf-8")

    saved = read_value(history / (folder.name + ".txt"))
    entries = scan(theme, "")["entries"]
    if not entries:
        return
    paths = [entry["path"] for entry in entries]
    selected = saved if saved in paths else paths[0]
    if Path(selected) == current:
        return
    transition = read_value(ACTIVE / "wallpaper-transition.txt")
    subprocess.run(["bash", str(Path(__file__).with_name("apply_wallpaper.sh")),
                    selected, transition, str(folder)], check=True)


if __name__ == "__main__":
    if sys.argv[1] == "--apply-theme":
        apply_theme(sys.argv[2])
    else:
        print(json.dumps(scan(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "")))
