#!/usr/bin/env python3
"""Archive, media quick-convert, metadata strip, and ephemeral QR LAN share for FileShelf."""

import base64
import secrets
import http.server
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import urllib.parse
import zipfile


IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".avif", ".tiff"}
VIDEO_EXTS = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v"}
AUDIO_EXTS = {".mp3", ".ogg", ".opus", ".flac", ".wav", ".m4a", ".aac"}
ARCHIVE_EXTS = {".zip", ".tar", ".gz", ".tgz", ".bz2", ".xz", ".7z", ".rar", ".zst"}


def unique_path(target: Path) -> Path:
    if not os.path.lexists(target):
        return target
    stem = target.stem
    suffix = target.suffix
    if target.name.endswith(".tar.gz"):
        stem = target.name[:-7]
        suffix = ".tar.gz"
    for idx in range(1, 500):
        candidate = target.parent / f"{stem}-{idx}{suffix}"
        if not os.path.lexists(candidate):
            return candidate
    raise FileExistsError("Too many matching files in destination")


def fmt_size(num: int) -> str:
    val = float(num)
    for unit in ("B", "KB", "MB", "GB"):
        if val < 1024 or unit == "GB":
            return f"{val:.0f} {unit}" if unit == "B" else f"{val:.1f} {unit}"
        val /= 1024
    return f"{num} B"


def savings_note(before: int, after: int) -> str:
    if before <= 0 or after <= 0:
        return ""
    pct = round((before - after) * 100 / before)
    if pct > 0:
        return f"saved {pct}% ({fmt_size(after)})"
    return fmt_size(after)


def run_magick(args: list[str]) -> None:
    cmd = ["magick"] if shutil.which("magick") else ["convert"]
    res = subprocess.run(cmd + args, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError((res.stderr or res.stdout or "Image conversion failed").strip())


def run_ffmpeg(args: list[str]) -> None:
    if not shutil.which("ffmpeg"):
        raise RuntimeError("ffmpeg is not installed")
    res = subprocess.run(["ffmpeg", "-nostdin", "-n", "-hide_banner", "-loglevel", "error"] + args, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError((res.stderr or res.stdout or "Media conversion failed").strip())


def convert_image(src: Path, action: str) -> Path:
    if action == "to-webp":
        dest = unique_path(src.with_suffix(".webp"))
        run_magick([str(src), "-auto-orient", "-strip", "-quality", "82", str(dest)])
        return dest
    if action == "to-png":
        dest = unique_path(src.with_suffix(".png"))
        run_magick([str(src), "-auto-orient", str(dest)])
        return dest
    if action == "to-jpg":
        dest = unique_path(src.with_suffix(".jpg"))
        run_magick([str(src), "-auto-orient", "-background", "white", "-alpha", "remove", "-alpha", "off", "-quality", "86", str(dest)])
        return dest
    if action == "compress-img":
        ext = src.suffix.lower()
        out_ext = ".jpg" if ext in (".jpg", ".jpeg") else (".webp" if ext == ".webp" else ".webp")
        dest = unique_path(src.with_name(f"{src.stem}-min{out_ext}"))
        run_magick([str(src), "-auto-orient", "-strip", "-resize", "1600x1600>", "-quality", "78", str(dest)])
        return dest
    if action == "strip-meta":
        dest = unique_path(src.with_name(f"{src.stem}-clean{src.suffix.lower()}"))
        run_magick([str(src), "-auto-orient", "-strip", str(dest)])
        return dest
    raise ValueError(f"Unsupported image action: {action}")


def convert_media(src: Path, action: str) -> Path:
    if action == "to-mp4":
        dest = unique_path(src.with_name(f"{src.stem}-web.mp4" if src.suffix.lower() == ".mp4" else f"{src.stem}.mp4"))
        run_ffmpeg(["-i", str(src), "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:v", "libx264", "-preset", "medium", "-crf", "24", "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-c:a", "aac", "-b:a", "128k", str(dest)])
        return dest
    if action == "compress-vid":
        dest = unique_path(src.with_name(f"{src.stem}-min.mp4"))
        run_ffmpeg(["-i", str(src), "-vf", "scale='min(1280,iw)':-2,pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:v", "libx264", "-preset", "medium", "-crf", "29", "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-c:a", "aac", "-b:a", "96k", str(dest)])
        return dest
    if action == "to-gif":
        dest = unique_path(src.with_suffix(".gif"))
        vf = "fps=12,scale='min(480,iw)':-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer"
        run_ffmpeg(["-t", "20", "-i", str(src), "-vf", vf, "-loop", "0", str(dest)])
        return dest
    if action == "to-mp3":
        dest = unique_path(src.with_suffix(".mp3"))
        run_ffmpeg(["-i", str(src), "-vn", "-c:a", "libmp3lame", "-b:a", "192k", str(dest)])
        return dest
    if action == "to-ogg":
        dest = unique_path(src.with_suffix(".ogg"))
        run_ffmpeg(["-i", str(src), "-vn", "-c:a", "libopus", "-b:a", "128k", str(dest)])
        return dest
    if action == "to-wav":
        dest = unique_path(src.with_suffix(".wav"))
        run_ffmpeg(["-i", str(src), "-vn", "-c:a", "pcm_s16le", str(dest)])
        return dest
    raise ValueError(f"Unsupported media action: {action}")


def archive_files(paths: list[Path], kind: str) -> Path:
    parent = paths[0].parent
    base = paths[0].stem if len(paths) == 1 else f"shelf-{time.strftime('%Y%m%d-%H%M%S')}"
    if kind not in ("archive-zip", "archive-targz"):
        raise ValueError("Unsupported archive type")
    # A selected ancestor already contains its descendants. Never write the
    # archive inside a directory we are walking.
    roots = [item for item in dict.fromkeys(paths)
             if not any(parent in paths for parent in item.parents)]
    parent = roots[0].parent
    dest = unique_path(parent / (base + (".zip" if kind == "archive-zip" else ".tar.gz")))
    names = set()
    entries = []
    for item in roots:
        name = item.name
        n = 1
        while name.casefold() in names:
            name = f"{item.stem}-{n}{item.suffix}"
            n += 1
        names.add(name.casefold())
        entries.append((item, name))
    with tempfile.TemporaryDirectory(dir=parent) as tmp:
        work = Path(tmp) / dest.name
        if kind == "archive-zip":
            with zipfile.ZipFile(work, "x", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
                for item, name in entries:
                    zf.write(item, name)
                    if item.is_dir():
                        for child in item.rglob("*"):
                            if not child.is_symlink() and (child.is_file() or child.is_dir()):
                                zf.write(child, Path(name) / child.relative_to(item))
        else:
            with tarfile.open(work, "x:gz") as tf:
                for item, name in entries:
                    tf.add(item, arcname=name)
        os.link(work, dest)
    return dest


def extract_archive(src: Path) -> Path:
    name = src.name
    stem = name
    for suf in (".tar.gz", ".tar.xz", ".tar.bz2", ".tar.zst", ".tgz", ".zip", ".tar", ".7z", ".rar"):
        if name.lower().endswith(suf):
            stem = name[: -len(suf)]
            break
    out_dir = unique_path(src.parent / (stem or "extracted"))
    out_dir.mkdir(mode=0o700)
    try:
        return unpack(src, out_dir)
    except Exception:
        shutil.rmtree(out_dir, ignore_errors=True)
        raise


def unpack(src: Path, out_dir: Path) -> Path:
    lower = src.name.lower()
    if lower.endswith(".zip"):
        with zipfile.ZipFile(src, "r") as zf:
            # Safe extraction: reject path traversal entries
            resolved_root = out_dir.resolve()
            for member in zf.infolist():
                target = (resolved_root / member.filename).resolve()
                target.relative_to(resolved_root)
            zf.extractall(out_dir)
    elif lower.endswith((".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tar.xz")):
        with tarfile.open(src, "r:*") as tf:
            resolved_root = out_dir.resolve()
            for member in tf.getmembers():
                target = (resolved_root / member.name).resolve()
                target.relative_to(resolved_root)
            tf.extractall(out_dir, filter="data")
    elif shutil.which("7z"):
        res = subprocess.run(["7z", "x", "-aou", f"-o{out_dir}", str(src)], stdin=subprocess.DEVNULL, capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError((res.stderr or res.stdout or "Extraction failed").strip())
    else:
        raise RuntimeError("No extractor available for this archive format")
    return out_dir


def local_ip() -> str:
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("1.1.1.1", 80))
        ip = sock.getsockname()[0]
        sock.close()
        return ip
    except OSError:
        return "127.0.0.1"


def serve_qr(file_path: Path) -> None:
    if not file_path.exists():
        raise ValueError("File not found")
    if file_path.is_dir():
        raise ValueError("Archive folder first to share via QR")
    if not shutil.which("qrencode"):
        raise RuntimeError("qrencode is not installed")

    if not file_path.is_file():
        raise ValueError("Choose a regular file")
    ip = local_ip()
    if ip.startswith("127."):
        raise RuntimeError("Connect to a local network first")
    route = "/" + secrets.token_urlsafe(24)
    original = file_path.stat()

    class FileHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_HEAD(self):
            self.send_file(False)

        def do_GET(self):
            self.send_file(True)

        def send_file(self, body):
            if self.path != route:
                return self.send_error(404)
            try:
                stream = file_path.open("rb")
            except OSError:
                return self.send_error(410)
            with stream:
                current = os.fstat(stream.fileno())
                if not os.path.samestat(original, current) or original.st_mtime_ns != current.st_mtime_ns:
                    return self.send_error(410)
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(current.st_size))
                self.send_header("Content-Disposition", "attachment; filename*=UTF-8''" + urllib.parse.quote(file_path.name))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                if body:
                    shutil.copyfileobj(stream, self.wfile)

    httpd = http.server.ThreadingHTTPServer((ip, 0), FileHandler)
    url = f"http://{ip}:{httpd.server_port}{route}"
    png = subprocess.check_output(["qrencode", "-o", "-", "-s", "6", "-m", "4", url])
    print(json.dumps({
        "status": "ready",
        "url": url,
        "qr": "data:image/png;base64," + base64.b64encode(png).decode("ascii"),
        "name": file_path.name,
        "size": fmt_size(file_path.stat().st_size),
    }), flush=True)

    server_thread = threading.Thread(target=httpd.serve_forever, daemon=True)
    server_thread.start()
    # Stay alive until stdin closes (FileShelf closes overlay/process) or 10 min timeout
    try:
        stop_event = threading.Event()

        def watch_stdin():
            try:
                sys.stdin.read()
            finally:
                stop_event.set()

        threading.Thread(target=watch_stdin, daemon=True).start()
        stop_event.wait(timeout=600)
    finally:
        httpd.shutdown()
        httpd.server_close()



def run_batch(action: str, raw_paths: list[str]) -> dict:
    paths = [Path(p).expanduser().resolve() for p in raw_paths if p]
    if not paths:
        raise ValueError("No files selected")
    for p in paths:
        if not p.exists():
            raise ValueError(f"Missing file: {p.name}")

    if action in ("archive-zip", "archive-targz"):
        dest = archive_files(paths, action)
        return {
            "status": "ok",
            "outputs": [dest.as_uri()],
            "message": f"Created {dest.name} ({fmt_size(dest.stat().st_size)})",
        }

    outputs: list[Path] = []
    before_total = 0
    after_total = 0
    failures = []
    skipped = 0
    for src in paths:
        ext = src.suffix.lower()
        try:
            if action == "extract" and ext in ARCHIVE_EXTS:
                outputs.append(extract_archive(src))
                continue
            if action in ("to-webp", "to-png", "to-jpg", "compress-img", "strip-meta") and ext in IMAGE_EXTS:
                convert = convert_image
            elif ((action in ("to-mp4", "compress-vid", "to-gif") and ext in VIDEO_EXTS)
                  or (action in ("to-mp3", "to-ogg", "to-wav") and ext in VIDEO_EXTS | AUDIO_EXTS)):
                convert = convert_media
            else:
                skipped += 1
                continue
            with tempfile.TemporaryDirectory(dir=src.parent) as tmp:
                staged = Path(tmp) / src.name
                staged.symlink_to(src)
                converted = convert(staged, action)
                out = unique_path(src.parent / converted.name)
                os.link(converted, out)
            outputs.append(out)
            before_total += src.stat().st_size
            after_total += out.stat().st_size
        except (OSError, RuntimeError, ValueError, tarfile.TarError, zipfile.BadZipFile) as exc:
            failures.append(f"{src.name}: {str(exc).splitlines()[0][:120] or 'conversion failed'}")

    if not outputs:
        raise ValueError(failures[0] if failures else "No compatible files selected")

    if action == "extract":
        msg = f"Extracted to {outputs[0].name}/" if len(outputs) == 1 else f"Extracted {len(outputs)} archives"
    elif action in ("compress-img", "compress-vid", "to-webp", "strip-meta") and len(outputs) == 1:
        note = savings_note(before_total, after_total)
        msg = f"{outputs[0].name}" + (f" · {note}" if note else "")
    elif len(outputs) == 1:
        msg = f"Created {outputs[0].name} ({fmt_size(outputs[0].stat().st_size)})"
    else:
        note = savings_note(before_total, after_total)
        msg = f"Converted {len(outputs)} files" + (f" · {note}" if note else "")

    if skipped or failures:
        msg = f"{len(outputs)} done · {skipped} skipped · {len(failures)} failed"
    return {"status": "ok", "outputs": [o.as_uri() for o in outputs], "message": msg, "failures": failures}


def main() -> None:
    if len(sys.argv) < 2:
        raise ValueError("Missing command")
    action = sys.argv[1]
    if action == "qr-serve":
        serve_qr(Path(sys.argv[2]).expanduser())
        return
    payload = json.loads(sys.stdin.readline() or "{}")
    result = run_batch(action, payload.get("paths", []))
    print(json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))
        sys.exit(1)
