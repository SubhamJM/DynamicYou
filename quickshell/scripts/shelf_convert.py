#!/usr/bin/env python3
"""Archive, media quick-convert, metadata strip, and ephemeral QR LAN share for FileShelf."""

import base64
import secrets
import http.server
import json
import os
from pathlib import Path
import shutil
import signal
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
MULTI_SUFFIXES = (".tar.gz", ".tar.xz", ".tar.bz2", ".tar.zst", ".tgz")

_ACTIVE_CHILD = None


def _terminate_child(proc) -> None:
    if proc is None or proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except OSError:
        pass
    try:
        proc.wait(timeout=0.5)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
        try:
            proc.wait(timeout=0.5)
        except subprocess.TimeoutExpired:
            pass


def _handle_term(signum, _frame) -> None:
    _terminate_child(_ACTIVE_CHILD)
    sys.exit(128 + signum)


if threading.current_thread() is threading.main_thread():
    signal.signal(signal.SIGTERM, _handle_term)
    signal.signal(signal.SIGINT, _handle_term)


def run_managed(cmd: list[str], *, timeout: float | None = None, text: bool = True) -> subprocess.CompletedProcess:
    global _ACTIVE_CHILD
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        start_new_session=True,
    )
    _ACTIVE_CHILD = proc
    try:
        out, err = proc.communicate(timeout=timeout)
    except BaseException:
        _terminate_child(proc)
        try:
            proc.communicate(timeout=0.5)
        except Exception:
            pass
        raise
    finally:
        if _ACTIVE_CHILD is proc:
            _ACTIVE_CHILD = None
    if text:
        out = out.decode("utf-8", errors="replace")
        err = err.decode("utf-8", errors="replace")
    return subprocess.CompletedProcess(cmd, proc.returncode, out, err)


def split_name(name: str, is_dir: bool = False) -> tuple[str, str]:
    if is_dir:
        return name, ""
    lower = name.lower()
    for suf in MULTI_SUFFIXES:
        if lower.endswith(suf):
            return name[: -len(suf)], name[-len(suf) :]
    p = Path(name)
    return p.stem, p.suffix


def unique_path(target: Path, is_dir: bool = False) -> Path:
    if not os.path.lexists(target):
        return target
    stem, suffix = split_name(target.name, is_dir=is_dir or target.is_dir())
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
    res = run_managed(cmd + args, text=True)
    if res.returncode != 0:
        raise RuntimeError((res.stderr or res.stdout or "Image conversion failed").strip())


def run_ffmpeg(args: list[str]) -> None:
    if not shutil.which("ffmpeg"):
        raise RuntimeError("ffmpeg is not installed")
    res = run_managed(["ffmpeg", "-nostdin", "-n", "-hide_banner", "-loglevel", "error"] + args, text=True)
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
    if kind not in ("archive-zip", "archive-targz"):
        raise ValueError("Unsupported archive type")
    # A selected ancestor already contains its descendants. Never write the
    # archive inside a directory we are walking.
    roots = [item for item in dict.fromkeys(paths)
             if not any(parent in paths for parent in item.parents)]
    parent = roots[0].parent
    base = split_name(roots[0].name, is_dir=roots[0].is_dir())[0] if len(roots) == 1 else f"shelf-{time.strftime('%Y%m%d-%H%M%S')}"
    dest = unique_path(parent / (base + (".zip" if kind == "archive-zip" else ".tar.gz")))
    names = set()
    entries = []
    for item in roots:
        name = item.name
        item_stem, item_suffix = split_name(item.name, is_dir=item.is_dir())
        n = 1
        while name.casefold() in names:
            name = f"{item_stem}-{n}{item_suffix}"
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
    out_dir = unique_path(src.parent / (stem or "extracted"), is_dir=True)
    out_dir.mkdir(mode=0o700)
    try:
        return unpack(src, out_dir)
    except BaseException:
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
        res = run_managed(["7z", "x", "-aou", f"-o{out_dir}", str(src)], text=True)
        if res.returncode != 0:
            raise RuntimeError((res.stderr or res.stdout or "Extraction failed").strip())
    else:
        raise RuntimeError("No extractor available for this archive format")
    return out_dir


def _is_usable_lan_ip(ip: str) -> bool:
    if not ip or ip.startswith("127.") or ip.startswith("169.254.") or ip == "0.0.0.0":
        return False
    try:
        socket.inet_aton(ip)
        return True
    except OSError:
        return False


def local_ip() -> str:
    sock = None
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("1.1.1.1", 80))
        ip = sock.getsockname()[0]
        if _is_usable_lan_ip(ip):
            return ip
    except OSError:
        pass
    finally:
        if sock is not None:
            sock.close()

    # Offline / isolated LAN fallback: inspect global IPv4 addresses
    if shutil.which("ip"):
        try:
            res = run_managed(["ip", "-4", "-j", "addr", "show", "scope", "global"], timeout=3, text=True)
            if res.returncode == 0 and res.stdout:
                for iface in json.loads(res.stdout):
                    if iface.get("operstate") == "DOWN":
                        continue
                    for info in iface.get("addr_info", ()):
                        if info.get("family") == "inet":
                            cand = info.get("local", "")
                            if _is_usable_lan_ip(cand):
                                return cand
        except (OSError, ValueError, subprocess.SubprocessError):
            pass

    try:
        for fam, _type, _proto, _canon, sockaddr in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            if fam == socket.AF_INET:
                cand = sockaddr[0]
                if _is_usable_lan_ip(cand):
                    return cand
    except OSError:
        pass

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
    qr_proc = run_managed(["qrencode", "-o", "-", "-s", "6", "-m", "4", url], timeout=5, text=False)
    if qr_proc.returncode != 0:
        httpd.server_close()
        raise RuntimeError("Failed to generate QR code")
    png = qr_proc.stdout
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
        if not src.is_file():
            skipped += 1
            continue
        ext = src.suffix.lower()
        try:
            if action == "extract" and (ext in ARCHIVE_EXTS or src.name.lower().endswith(MULTI_SUFFIXES)):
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


def _to_path(raw: str) -> Path:
    if raw.startswith("file://"):
        return Path(urllib.parse.unquote(urllib.parse.urlparse(raw).path))
    return Path(raw).expanduser()


def stat_paths(raw_paths: list[str], *, child_cap: int = 1000) -> dict:
    items = []
    for raw in raw_paths:
        if not isinstance(raw, str) or not raw:
            continue
        try:
            p = _to_path(raw)
            st = p.stat()
        except OSError:
            items.append({
                "path": raw,
                "exists": False,
                "isDir": False,
                "size": 0,
                "sizeText": "",
                "children": -1,
            })
            continue
        if p.is_dir():
            count = 0
            capped = False
            try:
                with os.scandir(p) as entries:
                    for _ in entries:
                        count += 1
                        if count >= child_cap:
                            capped = True
                            break
            except OSError:
                count = -1
            if count < 0:
                size_text = "Folder"
            elif count == 0:
                size_text = "Empty"
            elif capped:
                size_text = f"{child_cap}+ items"
            else:
                size_text = "1 item" if count == 1 else f"{count} items"
            items.append({
                "path": raw,
                "exists": True,
                "isDir": True,
                "size": 0,
                "sizeText": size_text,
                "children": count,
            })
        else:
            sz = int(st.st_size)
            items.append({
                "path": raw,
                "exists": True,
                "isDir": False,
                "size": sz,
                "sizeText": fmt_size(sz),
                "children": -1,
            })
    return {"status": "ok", "items": items}


def main() -> None:
    if len(sys.argv) < 2:
        raise ValueError("Missing command")
    action = sys.argv[1]
    if action == "qr-serve":
        if len(sys.argv) < 3:
            raise ValueError("Missing file path")
        serve_qr(Path(sys.argv[2]).expanduser())
        return
    payload = json.loads(sys.stdin.readline() or "{}")
    if action == "stat":
        print(json.dumps(stat_paths(payload.get("paths", []))))
        return
    result = run_batch(action, payload.get("paths", []))
    print(json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))
        sys.exit(1)
