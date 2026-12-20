#!/usr/bin/env python3
"""Render annotated ScreenSnip captures at native resolution using Pillow."""
import base64
import datetime
import json
import math
import os
import subprocess
import sys
import shutil
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT_CANDIDATES = [
    Path(__file__).resolve().parent.parent / "modules/lucidwifi/GoogleSansFlex.ttf",
    Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share") / "fonts/dynamic-you/GoogleSansFlex.ttf",
    "/usr/share/fonts/noto/NotoSans-Bold.ttf",
    "/usr/share/fonts/noto/NotoSans-Regular.ttf",
    "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
]


def parse_color(value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    s = str(value or "#ffffff").strip().lstrip("#")
    if len(s) == 3:
        s = "".join(ch * 2 for ch in s)
    if len(s) == 8:
        a = int(s[0:2], 16)
        r = int(s[2:4], 16)
        g = int(s[4:6], 16)
        b = int(s[6:8], 16)
        return (r, g, b, min(a, alpha))
    if len(s) != 6:
        return (255, 255, 255, alpha)
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), alpha)


def contrast_ink(rgba: tuple[int, int, int, int]) -> tuple[int, int, int, int]:
    r, g, b, _ = rgba
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    return (16, 16, 20, 255) if luma > 145 else (255, 255, 255, 255)


def load_font(size_px: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in FONT_CANDIDATES:
        if os.path.isfile(candidate):
            try:
                return ImageFont.truetype(candidate, max(8, int(round(size_px))))
            except OSError:
                continue
    return ImageFont.load_default()


def clamp_rect(x: float, y: float, w: float, h: float, max_w: int, max_h: int) -> tuple[int, int, int, int] | None:
    x0 = max(0, min(max_w, int(round(min(x, x + w)))))
    y0 = max(0, min(max_h, int(round(min(y, y + h)))))
    x1 = max(0, min(max_w, int(round(max(x, x + w)))))
    y1 = max(0, min(max_h, int(round(max(y, y + h)))))
    if x1 - x0 < 2 or y1 - y0 < 2:
        return None
    return (x0, y0, x1, y1)


def apply_redactions(base: Image.Image, annotations: list[dict]) -> None:
    cw, ch = base.size
    for ann in annotations:
        kind = ann.get("type")
        if kind not in ("pixelate", "blur"):
            continue
        box = clamp_rect(ann.get("x", 0), ann.get("y", 0), ann.get("w", 0), ann.get("h", 0), cw, ch)
        if not box:
            continue
        strength = max(0.05, min(1.0, float(ann.get("strength", 0.55))))
        region = base.crop(box)
        rw, rh = region.size
        if kind == "pixelate":
            block = max(4, int(round(4 + strength * 28)))
            sw = max(1, rw // block)
            sh = max(1, rh // block)
            mosaic = region.resize((sw, sh), Image.Resampling.NEAREST).resize((rw, rh), Image.Resampling.NEAREST)
            base.paste(mosaic, box)
        else:
            radius = max(2.0, 2.0 + strength * 22.0)
            blurred = region.filter(ImageFilter.GaussianBlur(radius=radius))
            base.paste(blurred, box)


def draw_annotations(base: Image.Image, annotations: list[dict]) -> Image.Image:
    if not any(a.get("type") not in ("blur", "pixelate") for a in annotations):
        return base
    cw, ch = base.size
    ss = 2 if cw * ch <= 4_500_000 else 1
    overlay = Image.new("RGBA", (cw * ss, ch * ss), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")

    for ann in annotations:
        kind = ann.get("type")
        if kind in ("pixelate", "blur"):
            continue

        if kind in ("pen", "highlighter"):
            pts = ann.get("points") or []
            if len(pts) < 1:
                continue
            alpha = 110 if kind == "highlighter" else 255
            color = parse_color(ann.get("color"), alpha)
            width = max(1, int(round(float(ann.get("width", 4)) * ss)))
            if kind == "highlighter":
                # Composite highlighter onto its own layer so overlaps stay even.
                layer = Image.new("RGBA", overlay.size, (0, 0, 0, 0))
                ld = ImageDraw.Draw(layer, "RGBA")
                scaled = [(float(p[0]) * ss, float(p[1]) * ss) for p in pts]
                if len(scaled) == 1:
                    x, y = scaled[0]
                    r = width / 2
                    ld.ellipse((x - r, y - r, x + r, y + r), fill=color)
                else:
                    ld.line(scaled, fill=color, width=width, joint="curve")
                    r = width / 2
                    for x, y in (scaled[0], scaled[-1]):
                        ld.ellipse((x - r, y - r, x + r, y + r), fill=color)
                overlay = Image.alpha_composite(overlay, layer)
                draw = ImageDraw.Draw(overlay, "RGBA")
            else:
                scaled = [(float(p[0]) * ss, float(p[1]) * ss) for p in pts]
                r = width / 2
                if len(scaled) == 1:
                    x, y = scaled[0]
                    draw.ellipse((x - r, y - r, x + r, y + r), fill=color)
                else:
                    draw.line(scaled, fill=color, width=width, joint="curve")
                    for x, y in scaled:
                        draw.ellipse((x - r, y - r, x + r, y + r), fill=color)

        elif kind in ("line", "arrow"):
            x1 = float(ann.get("x1", 0)) * ss
            y1 = float(ann.get("y1", 0)) * ss
            x2 = float(ann.get("x2", 0)) * ss
            y2 = float(ann.get("y2", 0)) * ss
            width = max(1, int(round(float(ann.get("width", 4)) * ss)))
            color = parse_color(ann.get("color"))
            dx, dy = x2 - x1, y2 - y1
            length = math.hypot(dx, dy)
            if kind == "arrow" and length > 1:
                head_len = max(10 * ss, width * 3.8)
                head_w = head_len * 0.52
                ux, uy = dx / length, dy / length
                bx, by = x2 - ux * head_len * 0.78, y2 - uy * head_len * 0.78
                draw.line([(x1, y1), (bx, by)], fill=color, width=width)
                px, py = -uy, ux
                p1 = (x2, y2)
                p2 = (x2 - ux * head_len + px * head_w, y2 - uy * head_len + py * head_w)
                p3 = (x2 - ux * head_len - px * head_w, y2 - uy * head_len - py * head_w)
                draw.polygon([p1, p2, p3], fill=color)
            else:
                draw.line([(x1, y1), (x2, y2)], fill=color, width=width)
            r = width / 2
            draw.ellipse((x1 - r, y1 - r, x1 + r, y1 + r), fill=color)
            if kind == "line":
                draw.ellipse((x2 - r, y2 - r, x2 + r, y2 + r), fill=color)

        elif kind in ("rect", "circle"):
            x = float(ann.get("x", 0)) * ss
            y = float(ann.get("y", 0)) * ss
            w = float(ann.get("w", 0)) * ss
            h = float(ann.get("h", 0)) * ss
            x0, x1 = min(x, x + w), max(x, x + w)
            y0, y1 = min(y, y + h), max(y, y + h)
            if x1 - x0 < 1 or y1 - y0 < 1:
                continue
            width = max(1, int(round(float(ann.get("width", 4)) * ss)))
            color = parse_color(ann.get("color"))
            filled = bool(ann.get("filled", False))
            if kind == "rect":
                radius = min(10 * ss, (x1 - x0) / 4, (y1 - y0) / 4)
                if filled:
                    draw.rounded_rectangle((x0, y0, x1, y1), radius=radius, fill=color)
                else:
                    draw.rounded_rectangle((x0, y0, x1, y1), radius=radius, outline=color, width=width)
            else:
                if filled:
                    draw.ellipse((x0, y0, x1, y1), fill=color)
                else:
                    draw.ellipse((x0, y0, x1, y1), outline=color, width=width)

        elif kind == "text":
            txt = str(ann.get("text") or "")
            if not txt:
                continue
            x = float(ann.get("x", 0)) * ss
            y = float(ann.get("y", 0)) * ss
            size = max(10, int(round(float(ann.get("size", 24)) * ss)))
            color = parse_color(ann.get("color"))
            font = load_font(size)
            bbox = draw.multiline_textbbox((x, y), txt, font=font, spacing=max(2, int(size * 0.18)))
            if ann.get("bgFill", False):
                bg_color = parse_color(ann.get("bgColor") or "#141318", 220)
                pad_x = max(6 * ss, int(size * 0.34))
                pad_y = max(3 * ss, int(size * 0.22))
                draw.rounded_rectangle(
                    (bbox[0] - pad_x, bbox[1] - pad_y, bbox[2] + pad_x, bbox[3] + pad_y),
                    radius=max(6 * ss, int(size * 0.25)),
                    fill=bg_color,
                )
            draw.multiline_text((x, y), txt, font=font, fill=color, spacing=max(2, int(size * 0.18)))

        elif kind == "step":
            x = float(ann.get("x", 0)) * ss
            y = float(ann.get("y", 0)) * ss
            size = max(16, float(ann.get("size", 28))) * ss
            r = size / 2
            color = parse_color(ann.get("color") or "#e11d48")
            ink = parse_color(ann.get("textColor")) if ann.get("textColor") else contrast_ink(color)
            label = str(ann.get("num", 1))
            draw.ellipse((x - r, y - r, x + r, y + r), fill=color, outline=(255, 255, 255, 65), width=max(1, ss))
            font = load_font(int(round(size * 0.54)))
            draw.text((x, y), label, font=font, fill=ink, anchor="mm")

    if ss > 1:
        overlay = overlay.resize((cw, ch), Image.Resampling.LANCZOS)
    return Image.alpha_composite(base.convert("RGBA"), overlay)


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: export_snip.py < - | base64-json | @path >", file=sys.stderr)
        return 2

    arg = sys.argv[1]
    if arg == "-":
        job = json.loads(sys.stdin.read())
    elif arg.startswith("@"):
        job_path = Path(arg[1:])
        job = json.loads(job_path.read_text(encoding="utf-8"))
        try:
            job_path.unlink(missing_ok=True)
        except OSError:
            pass
    else:
        job = json.loads(base64.b64decode(arg).decode("utf-8"))

    source = job.get("source") or ""
    monitor = job.get("monitor") or ""
    cleanup_source = bool(job.get("cleanupSource", False))
    runtime_dir = Path(os.getenv("XDG_RUNTIME_DIR") or "/tmp") / "matushell/snip"
    runtime_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    temp_dir = tempfile.TemporaryDirectory(dir=runtime_dir)
    tmp_frame = Path(temp_dir.name) / "frame.png"
    out_path = runtime_dir / "crop.png"

    try:
        # Never recapture a different desktop if the requested snapshot disappeared.
        if source:
            img_path = Path(source)
        else:
            cmd = ["grim", "-l", "0"]
            if monitor:
                cmd += ["-o", monitor]
            cmd.append(str(tmp_frame))
            subprocess.run(cmd, check=True, timeout=8)
            img_path = tmp_frame

        with Image.open(img_path) as im:
            im = im.convert("RGBA")
            iw, ih = im.size
            cx, cy, cw, ch = [int(round(v)) for v in job.get("crop", [0, 0, iw, ih])]
            cx = max(0, min(iw - 1, cx))
            cy = max(0, min(ih - 1, cy))
            cw = max(1, min(iw - cx, cw))
            ch = max(1, min(ih - cy, ch))
            cropped = im.crop((cx, cy, cx + cw, cy + ch))
        del im

        annotations = job.get("annotations") or []
        apply_redactions(cropped, annotations)
        final_img = draw_annotations(cropped, annotations).convert("RGB")
        png = Path(temp_dir.name) / "crop.png"
        final_img.save(png, format="PNG", optimize=False)

        # Save independently of the compositor and clipboard owner.
        saved_path = None
        if job.get("save", False):
            save_dir = Path(os.getenv("XDG_SCREENSHOTS_DIR") or (Path.home() / "Pictures/Screenshots"))
            save_dir.mkdir(parents=True, exist_ok=True)
            stamp = datetime.datetime.now().strftime("%Y-%m-%d_%H.%M.%S")
            counter = 0
            while True:
                suffix = f"_{counter}" if counter else ""
                saved_path = save_dir / f"Screenshot_{stamp}{suffix}.png"
                try:
                    with saved_path.open("xb") as dest, png.open("rb") as src:
                        shutil.copyfileobj(src, dest)
                    break
                except FileExistsError:
                    counter += 1

        copied = True
        if job.get("copy", True):
            try:
                with png.open("rb") as fh:
                    subprocess.run(["wl-copy", "--type", "image/png"], stdin=fh,
                                   check=True, timeout=5)
            except (OSError, subprocess.SubprocessError) as error:
                if not saved_path:
                    raise
                copied = False
                print(f"Saved, clipboard unavailable: {error}", file=sys.stderr)

        # Publish the shared preview only after this job has used its own file.
        png.replace(out_path)
        if saved_path:
            # Fire notification asynchronously so export exits immediately
            subprocess.Popen(
                [
                    "bash",
                    "-c",
                    'choice=$(notify-send -a "Screenshot" -i "file://$1" -h "string:image-path:file://$1" -A "view=View" -A "folder=Folder" -t 5500 "$4" "$2"); case "$choice" in view) xdg-open "$1" ;; folder) xdg-open "$3" ;; esac',
                    "sh",
                    str(saved_path),
                    saved_path.name,
                    str(save_dir),
                    "Screenshot saved" if copied else "Saved · clipboard unavailable",
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            print(str(saved_path), flush=True)
        else:
            print(str(out_path), flush=True)
        return 0
    finally:
        temp_dir.cleanup()
        if cleanup_source and source and os.path.isfile(source):
            try:
                Path(source).unlink(missing_ok=True)
            except OSError:
                pass


if __name__ == "__main__":
    raise SystemExit(main())
