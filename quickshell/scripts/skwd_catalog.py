#!/usr/bin/env python3
"""Canonical Skwd v2 transition catalog, discovery, and config sync helper.

Mirrors matushell's backend/internal/skwd/transitions.go and EnsureSkwdConfig
while keeping theming and indexing ownership clean for Dynamic You.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

# Canonical 7-family, 45-shader catalog matching wall-proto / matushell.
CANONICAL_FAMILIES: list[dict[str, Any]] = [
    {
        "key": "random",
        "label": "Random",
        "icon": "shuffle",
        "description": "A different transition every time.",
        "shaders": [
            {"id": "random", "label": "Random"},
        ],
    },
    {
        "key": "fade",
        "label": "Fade",
        "icon": "opacity",
        "description": "Dissolves and blends, no geometry.",
        "shaders": [
            {"id": "fade", "label": "Fade"},
            {"id": "crossfade", "label": "Crossfade"},
            {"id": "colour-distance", "label": "Colour Distance"},
            {"id": "fadecolor", "label": "Fadecolor"},
            {"id": "perlin", "label": "Perlin"},
            {"id": "pixelfade-wave", "label": "Pixelfade Wave"},
            {"id": "soft-warp-fade", "label": "Soft Warp Fade"},
        ],
    },
    {
        "key": "wipe",
        "label": "Wipe",
        "icon": "swipe",
        "description": "A shape or edge sweeps across the screen.",
        "shaders": [
            {"id": "circle-crop", "label": "Circle Crop"},
            {"id": "crosshatch", "label": "Crosshatch"},
            {"id": "directional", "label": "Directional"},
            {"id": "directional-scaled", "label": "Directional Scaled"},
            {"id": "directional-wipe", "label": "Directional Wipe"},
            {"id": "iris", "label": "Iris"},
            {"id": "polka-dots-curtain", "label": "Polka Dots Curtain"},
            {"id": "puzzle-right", "label": "Puzzle Right"},
            {"id": "randomsquares", "label": "Randomsquares"},
        ],
    },
    {
        "key": "warp",
        "label": "Warp",
        "icon": "all_inclusive",
        "description": "The image bends, stretches or ripples.",
        "shaders": [
            {"id": "crosswarp", "label": "Crosswarp"},
            {"id": "heat-melt", "label": "Heat Melt"},
            {"id": "morph", "label": "Morph"},
            {"id": "zoom-blur-pull", "label": "Zoom Blur Pull"},
        ],
    },
    {
        "key": "break",
        "label": "Break up",
        "icon": "grid_view",
        "description": "The image shatters, pixelates or smears.",
        "shaders": [
            {"id": "chromatic-bloom", "label": "Chromatic Bloom"},
            {"id": "glitch", "label": "Glitch"},
            {"id": "glitch-displace", "label": "Glitch Displace"},
            {"id": "ink-splash", "label": "Ink Splash"},
            {"id": "inkwell-drop", "label": "Inkwell Drop"},
            {"id": "mosaic-tumble", "label": "Mosaic Tumble"},
            {"id": "parametric-glitch", "label": "Parametric Glitch"},
            {"id": "pixelate", "label": "Pixelate"},
            {"id": "plasma-flow", "label": "Plasma Flow"},
            {"id": "smoke", "label": "Smoke"},
            {"id": "voronoi-shatter", "label": "Voronoi Shatter"},
        ],
    },
    {
        "key": "sand",
        "label": "Sand",
        "icon": "grain",
        "description": "Every pixel becomes a grain and flies into a shape.",
        "shaders": [
            {"id": "sand-bloom", "label": "Sand Bloom"},
            {"id": "sand-donut", "label": "Sand Donut"},
            {"id": "sand-galaxy", "label": "Sand Galaxy"},
            {"id": "sand-globe", "label": "Sand Globe"},
            {"id": "sand-helix", "label": "Sand Helix"},
            {"id": "sand-maelstrom", "label": "Sand Maelstrom"},
            {"id": "sand-mobius", "label": "Sand Mobius"},
            {"id": "sand-murmuration", "label": "Sand Murmuration"},
            {"id": "sand-tornado", "label": "Sand Tornado"},
        ],
    },
    {
        "key": "studio",
        "label": "Studio",
        "icon": "movie",
        "description": "Cut, folded and staged transitions.",
        "shaders": [
            {"id": "crop-relay", "label": "Crop Relay", "duration_ms": 3000},
            {"id": "paper-heart", "label": "Paper Heart", "duration_ms": 3900},
            {"id": "photo-cutout", "label": "Photo Cutout", "duration_ms": 3400},
            {"id": "slat-turn", "label": "Slat Turn", "duration_ms": 3400},
            {"id": "sunlit-arcade", "label": "Sunlit Arcade", "duration_ms": 3100},
        ],
    },
]

# Legacy Dynamic You / awww transition names mapped onto native Skwd shaders.
LEGACY_ALIASES: dict[str, str] = {
    "simple": "crossfade",
    "left": "directional",
    "right": "slat-turn",
    "top": "crop-relay",
    "bottom": "inkwell-drop",
    "wipe": "directional-wipe",
    "wave": "pixelfade-wave",
    "outer": "circle-crop",
}

DEFAULT_PREFS: dict[str, Any] = {
    "wallTransitionEnabled": True,
    "wallTransitionShader": "crossfade",
    "wallTransitionDurationMs": 900,
    "wallTransitionFps": 144,
    "wallTransitionSandFps": 60,
    "wallTransitionPresetTiming": True,
    "wallPauseOnFullscreen": True,
    "wallUseShmPresent": False,
}


def format_shader_label(shader_id: str) -> str:
    return " ".join(part[:1].upper() + part[1:] for part in shader_id.split("-") if part)


def _clone_families() -> list[dict[str, Any]]:
    return [
        {**fam, "shaders": [dict(item) for item in fam["shaders"]]}
        for fam in CANONICAL_FAMILIES
    ]


def _find_binary(name: str) -> str | None:
    found = shutil.which(name)
    if found:
        return found
    candidate = Path.home() / ".local/bin" / name
    return str(candidate) if candidate.is_file() and os.access(candidate, os.X_OK) else None


def discover_transitions() -> list[dict[str, Any]]:
    """Return canonical families merged with presets discovered from skwd-paper-v2."""
    families = _clone_families()
    bin_path = _find_binary("skwd-paper-v2") or _find_binary("skwd-paper")
    if not bin_path:
        return families
    try:
        out = subprocess.check_output(
            [bin_path, "transitions"],
            stderr=subprocess.DEVNULL,
            timeout=2.5,
            text=True,
        )
        presets = json.loads(out)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return families
    if not isinstance(presets, list):
        return families

    studio = next((f for f in families if f["key"] == "studio"), families[0])
    for preset in presets:
        if not isinstance(preset, dict):
            continue
        pid = str(preset.get("id") or "").strip()
        if not pid:
            continue
        label = str(preset.get("label") or "").strip() or format_shader_label(pid)
        dur = preset.get("duration_ms")
        existing = next((s for s in studio["shaders"] if s["id"] == pid), None)
        if existing:
            existing["label"] = label
            if isinstance(dur, (int, float)) and dur > 0:
                existing["duration_ms"] = int(dur)
        else:
            entry: dict[str, Any] = {"id": pid, "label": label}
            if isinstance(dur, (int, float)) and dur > 0:
                entry["duration_ms"] = int(dur)
            studio["shaders"].append(entry)
    return families


def all_shaders(families: list[dict[str, Any]] | None = None) -> dict[str, dict[str, Any]]:
    fams = families if families is not None else discover_transitions()
    mapping: dict[str, dict[str, Any]] = {}
    for fam in fams:
        for shader in fam["shaders"]:
            mapping[shader["id"]] = {**shader, "family": fam["key"]}
    return mapping


def family_for_shader(shader_id: str, families: list[dict[str, Any]] | None = None) -> str:
    fams = families if families is not None else CANONICAL_FAMILIES
    resolved = resolve_shader(shader_id, fams)
    for fam in fams:
        if fam["key"] == resolved or any(s["id"] == resolved for s in fam["shaders"]):
            return fam["key"]
    if resolved.startswith("sand-"):
        return "sand"
    return "fade"


def resolve_shader(name: str, families: list[dict[str, Any]] | None = None) -> str:
    raw = str(name or "").strip().lower()
    if not raw:
        return "crossfade"
    if raw in ("none", "off"):
        return "none"
    if raw == "random":
        return "random"
    if raw in LEGACY_ALIASES:
        return LEGACY_ALIASES[raw]
    known = all_shaders(families)
    if raw in known:
        return raw
    return "crossfade"


def config_home() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))


def read_prefs() -> dict[str, Any]:
    prefs = dict(DEFAULT_PREFS)
    prefs_path = config_home() / "quickshell/lucidprefs/prefs.json"
    try:
        loaded = json.loads(prefs_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return prefs
    if not isinstance(loaded, dict):
        return prefs
    for key, default in DEFAULT_PREFS.items():
        if key not in loaded:
            continue
        val = loaded[key]
        if isinstance(default, bool):
            prefs[key] = bool(val)
        elif isinstance(default, int):
            try:
                prefs[key] = int(val)
            except (TypeError, ValueError):
                pass
        else:
            prefs[key] = str(val)
    return prefs


def ensure_skwd_config(overrides: dict[str, Any] | None = None, extra_folders: list[str] | None = None) -> Path:
    """Atomically write matushell-aligned skwd-wall-v2 config without overwriting unrelated keys."""
    prefs = read_prefs()
    if overrides:
        for key, val in overrides.items():
            if key in DEFAULT_PREFS and val is not None:
                prefs[key] = val

    cfg_path = config_home() / "skwd-wall-v2/config.json"
    cfg_path.parent.mkdir(parents=True, exist_ok=True)

    root: dict[str, Any] = {}
    if cfg_path.is_file():
        try:
            loaded = json.loads(cfg_path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                root = loaded
        except (OSError, json.JSONDecodeError):
            root = {}

    # Preserve Dynamic You palette ownership
    theme = root.setdefault("theme", {})
    if isinstance(theme, dict):
        theme["policy"] = "off"

    features = root.setdefault("features", {})
    if isinstance(features, dict):
        features["matugen"] = False

    general = root.setdefault("general", {})
    if isinstance(general, dict):
        general["notifyOnWallpaperChange"] = False

    # Avoid double-apply on startup (init-wallpaper.sh owns restore)
    root["restoreOnStartup"] = False

    paper = root.setdefault("paper", {})
    if isinstance(paper, dict):
        paper["wallpaperLayer"] = "background"

    playback = root.setdefault("playback", {})
    if isinstance(playback, dict):
        playback["fullscreen"] = bool(prefs["wallPauseOnFullscreen"])
        playback["fullscreenScope"] = "display"

    # Transition engine configuration
    shader = resolve_shader(str(prefs["wallTransitionShader"]), CANONICAL_FAMILIES)
    if shader == "none":
        shader = "crossfade"
    duration_ms = max(150, min(5000, int(prefs["wallTransitionDurationMs"])))
    fps = max(30, min(240, int(prefs["wallTransitionFps"])))
    sand_fps = max(24, min(144, int(prefs["wallTransitionSandFps"])))
    transition = root.setdefault("transition", {})
    if isinstance(transition, dict):
        transition["enabled"] = bool(prefs["wallTransitionEnabled"])
        transition["shader"] = shader
        transition["family"] = family_for_shader(shader, CANONICAL_FAMILIES)
        transition["durationMs"] = duration_ms
        transition["fps"] = fps
        transition["sandFps"] = sand_fps
        transition["presetTiming"] = bool(prefs["wallTransitionPresetTiming"])

    # Index ~/Pictures/Wallpapers (plus any extra folder) so skwd-wall-scan
    # populates fast 640px WebP thumbnails in ~/.cache/skwd-wall-v2/thumbs/.
    library = root.setdefault("library", {})
    if isinstance(library, dict):
        folders: list[str] = []
        default_lib = str((Path.home() / "Pictures/Wallpapers").resolve())
        if os.path.isdir(default_lib):
            folders.append(default_lib)
        existing_folders = library.get("folders")
        if isinstance(existing_folders, list):
            for entry in existing_folders:
                if not isinstance(entry, str) or not entry.strip():
                    continue
                if "skwd-empty" in entry:
                    continue
                expanded = os.path.expanduser(entry.strip())
                if os.path.isdir(expanded) and expanded not in folders:
                    folders.append(expanded)
        if extra_folders:
            for entry in extra_folders:
                expanded = os.path.expanduser(str(entry).strip())
                if os.path.isdir(expanded) and expanded not in folders:
                    folders.append(expanded)
        if folders:
            library["folders"] = folders

    encoded = json.dumps(root, indent=2) + "\n"
    existing_text = ""
    try:
        existing_text = cfg_path.read_text(encoding="utf-8")
    except OSError:
        pass
    if existing_text != encoded:
        fd, tmp_name = tempfile.mkstemp(prefix=".config.", suffix=".json", dir=str(cfg_path.parent))
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(encoded)
            os.chmod(tmp_name, 0o600)
            os.replace(tmp_name, cfg_path)
        except Exception:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
            raise
    return cfg_path


def trigger_scan(extra_folders: list[str] | None = None, wait: bool = False) -> int:
    ensure_skwd_config(extra_folders=extra_folders)
    scanner = _find_binary("skwd-wall-scan")
    if not scanner:
        return 127
    if wait:
        return subprocess.run([scanner], check=False).returncode
    subprocess.Popen(
        [scanner],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        stdin=subprocess.DEVNULL,
        start_new_session=True,
    )
    return 0


def main(argv: list[str]) -> int:
    cmd = argv[1] if len(argv) > 1 else "catalog"
    if cmd == "catalog":
        print(json.dumps(discover_transitions()))
        return 0
    if cmd == "sync-config":
        overrides = None
        if len(argv) > 2:
            raw = sys.stdin.read() if argv[2] == "-" else argv[2]
            if raw.strip():
                overrides = json.loads(raw)
        path = ensure_skwd_config(overrides=overrides)
        print(str(path))
        return 0
    if cmd == "scan":
        wait = "--wait" in argv[2:]
        extras = [a for a in argv[2:] if not a.startswith("--")]
        return trigger_scan(extra_folders=extras or None, wait=wait)
    if cmd == "resolve":
        name = argv[2] if len(argv) > 2 else ""
        print(resolve_shader(name))
        return 0
    print(f"Unknown command: {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
