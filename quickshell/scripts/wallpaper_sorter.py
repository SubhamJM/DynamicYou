#!/usr/bin/env python3
"""
DynamicYou Wallpaper Sorter Engine
Uses Material You Chroma-Scoring + CIELAB Color Space Analysis to accurately
classify and partition wallpapers into DynamicYou themes:
  - Abyss     (Deep Ocean / Bioluminescent Cyan / Blue)
  - Verdant   (Emerald Moss / Lush Botanical Forest)
  - Crimson   (Ruby Scarlet / Coral Red / Burgundy)
  - Afterglow (Twilight Sunset Pink / Lavender Purple)
  - Solstice  (Golden Sunlight / Amber Orange / Sand)
  - Frost     (Monochrome / Ice Gray / Slate)

Includes deduplication to ensure unique wallpapers with the same name
are never copied together.
"""

import sys
import os
import argparse
import json
import math
import shutil
import subprocess
import tempfile
from io import BytesIO
from datetime import datetime
from pathlib import Path
from PIL import Image

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
VIDEO_EXTENSIONS = {".mp4", ".webm", ".mkv", ".mov", ".m4v"}

# Exact perceptual theme anchors for CIELAB distance calculations
THEME_ANCHORS = {
    "Abyss": [
        (0, 229, 255),   # #00e5ff (Bright cyan)
        (0, 245, 212),   # #00f5d4 (Aqua)
        (2, 132, 199),   # #0284c7 (Ocean blue)
        (14, 165, 233),  # #0ea5e9 (Sky blue)
    ],
    "Verdant": [
        (5, 223, 114),   # #05df72 (Emerald)
        (52, 211, 153),  # #34d399 (Mint)
        (35, 73, 54),    # #234936 (Deep forest)
        (131, 192, 146), # #83c092 (Sage)
    ],
    "Crimson": [
        (255, 42, 95),   # #ff2a5f (Ruby scarlet)
        (244, 63, 94),   # #f43f5e (Rose red)
        (230, 126, 128), # #e67e80 (Coral red)
        (180, 20, 50),   # Deep wine
    ],
    "Afterglow": [
        (244, 114, 182), # #f472b6 (Twilight pink)
        (196, 181, 253), # #c4b5fd (Lavender)
        (129, 140, 248), # #818cf8 (Violet)
        (214, 153, 182), # #d699b6 (Mauve)
    ],
    "Solstice": [
        (255, 158, 59),  # #ff9e3b (Amber orange)
        (245, 158, 11),  # #f59e0b (Deep amber)
        (219, 188, 127), # #dbbc7f (Golden ochre)
        (254, 215, 170), # #fed7aa (Warm peach)
    ],
    "Frost": [
        (255, 255, 255), # Pure white
        (148, 163, 184), # Cool slate
        (100, 116, 139), # Graphite
        (200, 210, 220), # Ice gray
    ]
}

THEME_HEX = {
    "Abyss": "#00e5ff",
    "Verdant": "#05df72",
    "Crimson": "#ff2a5f",
    "Afterglow": "#f472b6",
    "Solstice": "#ff9e3b",
    "Frost": "#ffffff",
}

def rgb_to_lab(r, g, b):
    """Converts sRGB (0-255) to CIE L*a*b* coordinates."""
    r, g, b = [x / 255.0 for x in (r, g, b)]
    r = ((r + 0.055) / 1.055) ** 2.4 if r > 0.04045 else r / 12.92
    g = ((g + 0.055) / 1.055) ** 2.4 if g > 0.04045 else g / 12.92
    b = ((b + 0.055) / 1.055) ** 2.4 if b > 0.04045 else b / 12.92
    x = (r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047
    y = (r * 0.2126 + g * 0.7152 + b * 0.0722) / 1.00000
    z = (r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883
    fx, fy, fz = [t ** (1/3) if t > 0.008856 else (7.787 * t) + (16 / 116) for t in (x, y, z)]
    return (116 * fy) - 16, 500 * (fx - fy), 200 * (fy - fz)

def classify_wallpaper(img_path):
    """
    Analyzes an image using Material You Chroma weighting and CIELAB color space.
    Returns: (theme_name, dominant_rgb, hex_color)
    """
    try:
        with Image.open(img_path) as img:
            img = img.convert("RGB")
            img.thumbnail((120, 120))
            quantized = img.quantize(colors=20)
            palette = quantized.getpalette()[:60]
            colors = quantized.getcolors() or []

            total_pixels = sum(c[0] for c in colors)
            theme_scores = {
                "Abyss": 0.0,
                "Verdant": 0.0,
                "Crimson": 0.0,
                "Afterglow": 0.0,
                "Solstice": 0.0,
            }
            frost_weight = 0.0
            dominant_rgb_by_theme = {}

            for count, idx in colors:
                r = palette[idx * 3]
                g = palette[idx * 3 + 1]
                b = palette[idx * 3 + 2]
                L, a, b_val = rgb_to_lab(r, g, b)
                chroma = math.sqrt(a**2 + b_val**2)
                hab = math.degrees(math.atan2(b_val, a)) % 360

                # Monochrome / low-saturation check: pure black/white or low chroma
                if chroma < 9 or L < 6 or L > 94:
                    frost_weight += count
                    continue

                # Material You Chroma weighting formula
                weight = count * (chroma ** 1.25) * (1.0 - abs(L - 50) / 60.0)

                # Map hab angle to target theme
                if 95 <= hab < 185:
                    theme = "Verdant"
                elif 185 <= hab < 275:
                    theme = "Abyss"
                elif 275 <= hab < 350:
                    theme = "Afterglow"
                elif 45 <= hab < 95:
                    theme = "Solstice"
                else:  # 350° to 45°
                    theme = "Crimson"

                theme_scores[theme] += weight
                if theme not in dominant_rgb_by_theme or weight > dominant_rgb_by_theme[theme][0]:
                    dominant_rgb_by_theme[theme] = (weight, (r, g, b))

            best_theme = max(theme_scores, key=lambda t: theme_scores[t])

            # Classify as Frost if mostly desaturated or weak chroma
            if theme_scores[best_theme] <= 0 or (frost_weight / max(1, total_pixels) > 0.86 and theme_scores[best_theme] < 1200):
                return "Frost", (210, 215, 220), THEME_HEX["Frost"]

            chosen_rgb = dominant_rgb_by_theme.get(best_theme, (0, (128, 128, 128)))[1]
            hex_color = f"#{chosen_rgb[0]:02x}{chosen_rgb[1]:02x}{chosen_rgb[2]:02x}"
            return best_theme, chosen_rgb, hex_color

    except (OSError, Image.DecompressionBombError) as error:
        raise ValueError(f"Could not read image: {getattr(img_path, 'name', img_path)}") from error


def classify_video(path):
    """Classify several frames so an opening fade or dark scene cannot decide alone."""
    try:
        probe = subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", str(path)],
            capture_output=True, text=True, timeout=15, check=True)
    except (OSError, subprocess.SubprocessError) as error:
        raise ValueError(f"Could not inspect video: {path.name}") from error
    try:
        duration = float(probe.stdout.strip())
    except ValueError as error:
        raise ValueError(f"Could not read video duration: {path.name}") from error
    if not math.isfinite(duration):
        raise ValueError(f"Invalid video duration: {path.name}")
    samples = [duration * fraction for fraction in (0.25, 0.5, 0.75)] if duration > 2 else [0]
    results = []
    for second in samples:
        try:
            frame = subprocess.run(
                ["ffmpeg", "-v", "error", "-ss", str(second), "-i", str(path),
                 "-frames:v", "1", "-vf", "scale=320:-2", "-f", "image2pipe", "-vcodec", "mjpeg", "-"],
                capture_output=True, timeout=30)
        except (OSError, subprocess.SubprocessError):
            continue
        if frame.returncode == 0 and frame.stdout:
            stream = BytesIO(frame.stdout)
            stream.name = path.name
            results.append(classify_wallpaper(stream))
    if not results:
        raise ValueError(f"Could not decode video: {path.name}")
    # Choose the most frequent theme; a tie favors the middle sample.
    counts = {theme: sum(entry[0] == theme for entry in results) for theme, _, _ in results}
    return max(enumerate(results), key=lambda pair: (counts[pair[1][0]], -abs(pair[0] - len(results) // 2)))[1]

def collect_existing_names(dest_dir):
    """Gathers all existing wallpaper filenames across destination theme subfolders."""
    existing = set()
    dest_path = Path(dest_dir).expanduser().resolve()
    if not dest_path.is_dir():
        return existing

    extensions = IMAGE_EXTENSIONS | VIDEO_EXTENSIONS
    for item in dest_path.glob("*/*"):
        if item.is_file() and item.suffix.lower() in extensions:
            existing.add(item.name.lower())
    return existing


def copy_image(source, destination):
    # Keep the final filename out of the picker until the copy is complete.
    with tempfile.TemporaryDirectory(dir=destination.parent, prefix=".wallpaper-") as directory:
        temporary = Path(directory) / destination.name
        shutil.copy2(source, temporary)
        if destination.exists() or destination.is_symlink():
            raise FileExistsError(destination)
        os.replace(temporary, destination)


def sort_directory(source_dir, dest_dir, mode="copy", as_json=False, in_place=False, videos_only=False, review=False):
    """
    Scans source_dir for images, deduplicates by filename, classifies via Material You,
    and sorts into partitioned theme subdirectories in dest_dir.
    """
    source_path = Path(source_dir).expanduser().resolve()
    dest_path = source_path if in_place else Path(dest_dir).expanduser().resolve()

    if not source_path.is_dir() or (not in_place and source_path.is_relative_to(dest_path)):
        message = (f"Source folder does not exist: {source_path}" if not source_path.is_dir()
                   else "Choose a source folder outside ~/Pictures/Wallpapers.")
        if as_json:
            print(json.dumps({"type": "error", "message": message}), flush=True)
        else:
            print(f"Error: {message}", file=sys.stderr)
        return False

    extensions = VIDEO_EXTENSIONS if videos_only else IMAGE_EXTENSIONS | VIDEO_EXTENSIONS
    files = []
    theme_names = set(THEME_ANCHORS)
    for folder, directories, names in os.walk(source_path):
        folder = Path(folder)
        directories[:] = [name for name in directories
                          if folder / name != dest_path
                          and not (in_place and folder == source_path and name in theme_names)]
        files.extend(folder / name for name in names
                     if Path(name).suffix.lower() in extensions and (folder / name).is_file())
    total_files = len(files)

    existing_names = (collect_existing_names(dest_path) if not in_place else {
        item.name.lower()
        for theme in THEME_ANCHORS
        for item in (dest_path / theme).glob("*")
        if item.is_file() and item.suffix.lower() in extensions
    })
    seen_in_batch = set()

    if as_json:
        print(json.dumps({
            "type": "start",
            "source": str(source_path),
            "dest": str(dest_path),
            "total_files": total_files,
            "existing_count": len(existing_names)
        }), flush=True)
    else:
        print(f"\n🎨 DynamicYou Wallpaper Sorter (Material You Chroma + CIELAB)")
        print(f"📂 Source: {source_path} ({total_files} images found)")
        print(f"🎯 Target: {dest_path}")
        print(f"🔒 Deduplication: Active (Existing in pool: {len(existing_names)})")
        print("─" * 70)

    stats = {t: 0 for t in THEME_ANCHORS}
    duplicates_skipped = 0
    unique_added = 0
    failed = 0
    manifest_path = (source_path / (".wallpaper-sort-" + datetime.now().strftime("%Y%m%d-%H%M%S") + ".jsonl")) if in_place else None

    plan = []

    def place(file_path, theme):
        theme_dir = dest_path / theme
        dest_file = theme_dir / file_path.name
        if theme_dir.is_symlink():
            raise ValueError("Theme folder is a symbolic link")
        theme_dir.mkdir(parents=True, exist_ok=True)
        if dest_file.exists() or dest_file.is_symlink():
            raise FileExistsError(dest_file)
        if in_place:
            shutil.move(file_path, dest_file)
            with manifest_path.open("a", encoding="utf-8") as manifest:
                manifest.write(json.dumps({"from": str(file_path), "to": str(dest_file)}) + "\n")
            active_file = dest_path / "current-wallpaper.txt"
            if not active_file.exists():
                active_file = Path.home() / ".config/active-theme/current-wallpaper.txt"
            try:
                if active_file.read_text(encoding="utf-8").strip() == str(file_path):
                    active_file.write_text(str(dest_file) + "\n", encoding="utf-8")
            except OSError:
                pass
        elif mode == "symlink":
            dest_file.symlink_to(file_path)
        elif mode == "move":
            shutil.move(file_path, dest_file)
        else:  # copy
            copy_image(file_path, dest_file)

    for idx, file_path in enumerate(sorted(files, key=lambda f: f.name.lower()), start=1):
        file_key = file_path.name.lower()

        # Deduplication check: duplicate photos with the same name are skipped
        if file_key in existing_names or file_key in seen_in_batch:
            duplicates_skipped += 1
            if as_json:
                print(json.dumps({
                    "type": "progress",
                    "current": idx,
                    "total": total_files,
                    "filename": file_path.name,
                    "theme": None,
                    "status": "duplicate_skipped"
                }), flush=True)
            else:
                print(f"[{idx:3d}/{total_files:3d}] \033[33m[DUPLICATE]\033[0m {file_path.name} (Skipped)")
            continue

        try:
            theme, rgb, hex_col = (classify_video(file_path) if file_path.suffix.lower() in VIDEO_EXTENSIONS
                                   else classify_wallpaper(file_path))
            if review:
                stat = file_path.stat()
                if file_path.is_symlink() or (dest_path / theme).is_symlink():
                    raise ValueError("Cannot move symbolic links")
                plan.append((file_path, theme, stat))
            else:
                place(file_path, theme)
        except (OSError, ValueError) as e:
            failed += 1
            if as_json:
                print(json.dumps({"type": "progress", "current": idx, "total": total_files,
                                  "filename": file_path.name, "status": "failed"}), flush=True)
            else:
                print(f"Could not place {file_path.name}: {e}", file=sys.stderr)
            continue

        seen_in_batch.add(file_key)
        stats[theme] += 1
        unique_added += 1

        if as_json:
            print(json.dumps({
                "type": "progress",
                "current": idx,
                "total": total_files,
                "filename": file_path.name,
                "theme": theme,
                "hex": hex_col,
                "status": "preview" if review else "sorted"
            }), flush=True)
        else:
            r, g, b = rgb
            ansi_swatch = f"\033[48;2;{r};{g};{b}m  \033[0m"
            print(f"[{idx:3d}/{total_files:3d}] {ansi_swatch} \033[1m{theme:<10}\033[0m -> {file_path.name}")

    if review and plan:
        # Keep the exact preview in memory. Closing the panel cannot approve a move.
        print(json.dumps({"type": "preview", "unique_added": len(plan), "by_theme": stats,
                          "duplicates_skipped": duplicates_skipped, "failed": failed}), flush=True)
        if sys.stdin.readline().strip() != "move":
            return True
        for idx, (file_path, theme, original) in enumerate(plan, 1):
            try:
                current = file_path.lstat()
                if (not os.path.samestat(current, original) or current.st_mtime_ns != original.st_mtime_ns
                        or current.st_size != original.st_size or file_path.resolve() != file_path):
                    raise ValueError("File changed after preview")
                place(file_path, theme)
            except (OSError, ValueError):
                failed += 1
                stats[theme] -= 1
                unique_added -= 1
            print(json.dumps({"type": "progress", "current": idx, "total": len(plan),
                              "filename": file_path.name}), flush=True)

    if as_json:
        print(json.dumps({
            "type": "done",
            "total_found": total_files,
            "unique_added": unique_added,
            "duplicates_skipped": duplicates_skipped,
            "failed": failed,
            "by_theme": stats,
            "manifest": str(manifest_path) if manifest_path else ""
        }), flush=True)
    else:
        print("\n" + "═" * 70)
        print(f"🎉 Sorting Complete!")
        print(f"   • Total Processed    : {total_files}")
        print(f"   • Unique Added       : {unique_added}")
        print(f"   • Duplicates Skipped : {duplicates_skipped}")
        print(f"   • Failed             : {failed}")
        print("─" * 40)
        for t, count in stats.items():
            print(f"   • {t:<10}: +{count}")
        print("═" * 70 + "\n")

    return True

def main():
    parser = argparse.ArgumentParser(description="Sort wallpapers into DynamicYou theme folders.")
    parser.add_argument("source", nargs="?", default=os.path.expanduser("~/customwallpapers"),
                        help="Source folder containing wallpapers (default: ~/customwallpapers)")
    parser.add_argument("--dest", default=os.path.expanduser("~/Pictures/Wallpapers"),
                        help="Destination Wallpapers root folder (default: ~/Pictures/Wallpapers)")
    parser.add_argument("--mode", choices=["copy", "symlink", "move"], default="copy",
                        help="Operation mode: copy (default), symlink, or move")
    parser.add_argument("--json", action="store_true", help="Emit line-by-line JSON events for UI consumers")
    parser.add_argument("--in-place", action="store_true", help="Move images into theme folders inside the source folder")
    parser.add_argument("--videos-only", action="store_true", help="Sort only video wallpapers")

    parser.add_argument("--review", action="store_true", help="Preview in-place moves and wait for confirmation on stdin")
    args = parser.parse_args()
    if args.review and not (args.json and args.in_place):
        parser.error("--review requires --json and --in-place")
    return 0 if sort_directory(args.source, args.dest, mode=args.mode, as_json=args.json,
                               in_place=args.in_place, videos_only=args.videos_only, review=args.review) else 1

if __name__ == "__main__":
    sys.exit(main())
