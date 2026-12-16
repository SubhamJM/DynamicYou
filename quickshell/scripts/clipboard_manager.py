#!/usr/bin/env python3
"""Local clipboard actions. Clipboard contents travel over stdin/stdout only."""

import base64
import hashlib
import html
import json
import os
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from urllib.parse import unquote, urlsplit

os.umask(0o077)
DATA = (
    Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")
    / "dynamic-you/clipboard"
)
CACHE = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "dynamic-you"
OLD = CACHE / "clipboard_pins.json"
PAUSE = DATA / "paused"
LIMIT = 100000


def run(*args, data=None, timeout=8):
    return subprocess.run(
        args,
        input=data,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        timeout=timeout,
        check=True,
    ).stdout


def store():
    if PAUSE.exists() or os.getenv("CLIPBOARD_STATE", "data") != "data":
        return
    try:
        win = json.loads(run("hyprctl", "activewindow", "-j", timeout=1))
        if re.search(
            r"keepass|bitwarden|1password|proton.?pass|passwordsafe|org.gnome.World.Secrets|enpass|dashlane",
            str(win.get("class", "")) + " " + str(win.get("initialClass", "")),
            re.IGNORECASE,
        ):
            return
    except (OSError, ValueError, subprocess.SubprocessError):
        return
    os.execvp("cliphist", ["cliphist", "-max-dedupe-search", "750", "store"])


def history():
    p = subprocess.run(["cliphist", "list"], capture_output=True, check=False)
    if p.returncode and b"please store something first" not in p.stderr:
        raise ValueError("History unavailable")
    return dict(
        line.split("\t", 1)
        for line in p.stdout.decode(errors="replace").splitlines()
        if "\t" in line and line.split("\t")[0].isdecimal()
    )


def pin_path(key):
    if not re.fullmatch("p[a-f0-9]{64}", key):
        raise ValueError()
    return DATA / key


def decode(key):
    if key.isdecimal():
        return run("cliphist", "decode", key)
    return pin_path(key).read_bytes()


def write_pin(raw, group, source=""):
    if not raw.strip():
        raise ValueError()
    key = "p" + hashlib.sha256(raw).hexdigest()
    path = pin_path(key)
    if not source and path.with_suffix(".json").exists():
        source = json.loads(path.with_suffix(".json").read_text()).get("source", "")
    path.write_bytes(raw)
    path.with_suffix(".json").write_text(
        json.dumps(
            {
                "group": group.strip()[:32] or "Favorites",
                "source": source,
                "preview": history().get(source) if source else None,
            }
        )
    )
    return key


def image_paths(text):
    lines = text.strip().splitlines()
    paths = [unquote(s[7:]) if s.startswith("file://") else s for s in lines]
    if paths and all(
        p.startswith("/")
        and Path(p).suffix.lower()
        in (".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".avif")
        and Path(p).is_file()
        for p in paths
    ):
        return paths
    return []


def classify(desc):
    text = desc.strip()
    if text.startswith("[[ binary data"):
        return "image"
    if text.startswith(("/", "file://")):
        return "image" if image_paths(text) else "file"
    if re.match(r"https?://", text, re.IGNORECASE):
        return "link"
    if re.fullmatch(r"#(?:[\da-fA-F]{3}|[\da-fA-F]{6}|[\da-fA-F]{8})", text):
        return "color"
    if re.fullmatch(r"\d{10}(?:\d{3})?", text):
        return "time"
    if re.search(
        r"^(?:[\[{]|#!|#include|(?:def|class|const|let|var|fn|import|from|function|return|sudo|git|docker|curl|npm|cargo|ssh|python3?|pacman|yay|cd|ls|systemctl|echo|nvim|cat|mv|cp)\s)|=>|::|;\s*$",
        text,
    ):
        return "code"
    return "text"


def entry(key, desc, group=""):
    kind = classify(desc)
    title = " ".join(desc.split())[:180]
    if kind == "image" and desc.startswith("[["):
        title = desc[2:-2].strip().removeprefix("binary data ").strip() or "Image"
    elif kind == "time":
        title = human_time(desc.strip())
    return {"key": key, "kind": kind, "title": title, "group": group}


def human_time(value):
    stamp = int(value) / (1000 if len(value) == 13 else 1)
    return datetime.fromtimestamp(stamp).strftime("%d %b %Y · %H:%M:%S")


def scan():
    entries = history()
    rows = []
    sources = set()
    old = set(json.loads(OLD.read_text())) if OLD.exists() else set()
    for path in sorted(
        DATA.glob("p*.json"), key=lambda f: f.stat().st_mtime, reverse=True
    ):
        key = path.stem
        if not pin_path(key).exists():
            continue
        info = json.loads(path.read_text())
        source = info.get("source", "")
        if source in entries and info.get("preview") == entries[source]:
            sources.add(source)
        with pin_path(key).open("rb") as f:
            desc = f.read(1024).decode(errors="replace")
        if "\0" in desc or "\ufffd" in desc[:-1]:
            desc = "[[ binary data Pinned image ]]"
        rows.append(entry(key, desc, info["group"]))
    for key, desc in entries.items():
        if key not in sources:
            rows.append(
                entry(key, desc, "Legacy" if key in old or desc.strip() in old else "")
            )
    return {"rows": rows, "paused": PAUSE.exists()}


def picture(raw):
    from io import BytesIO

    from PIL import Image

    with Image.open(BytesIO(raw)) as im:
        size = f"{im.width} × {im.height}"
        im.thumbnail((960, 650))
        out = BytesIO()
        im.convert("RGBA").save(out, "PNG")
        return {
            "image": "data:image/png;base64,"
            + base64.b64encode(out.getvalue()).decode(),
            "info": size,
        }


def highlight(text):
    from pygments import lex
    from pygments.lexers import JsonLexer, guess_lexer
    from pygments.token import Comment, Keyword, Name, Number, String

    lexer = (
        JsonLexer()
        if text.lstrip().startswith(("{", "["))
        else guess_lexer(text[:2000])
    )
    colors = [
        (Keyword, "#c5acfa"),
        (Name.Function, "#8acaf4"),
        (String, "#9edbb9"),
        (Number, "#ffcc88"),
        (Comment, "#999eaf"),
    ]
    output = []
    for token, word in lex(text, lexer):
        color = next((v for k, v in colors if token in k), None)
        safe = html.escape(word)
        output.append(f'<font color="{color}">{safe}</font>' if color else safe)
    return "<pre>" + "".join(output) + "</pre>"


def preview(raw, index, ocr=False):
    try:
        text = raw.decode()
        if "\0" in text:
            raise ValueError()
    except ValueError:
        text = None
    paths = image_paths(text) if text and len(text) < 16000 else []
    if paths or text is None:
        source = Path(paths[index]).read_bytes() if paths else raw
        if not ocr:
            return dict(**picture(source), count=len(paths) or 1)
        text = (
            run("tesseract", "stdin", "stdout", "--psm", "6", data=source, timeout=25)
            .decode()
            .strip()
        )
        if not text:
            return {"error": "No readable text found"}
    kind = classify(text[:LIMIT])
    out = {
        "text": text[:LIMIT],
        "truncated": len(text) > LIMIT,
        "info": f"{len(text):,} characters",
    }
    if kind == "time":
        out["info"] = human_time(text.strip())
    if kind == "link":
        out["info"] = urlsplit(text).hostname or "Link"
    if kind == "code" and len(text) < 16000:
        try:
            out["rich"] = highlight(text)
        except (ImportError, ValueError):
            pass
    return out


def handle(req):
    action = req["action"]
    key = req.get("key", "")
    DATA.mkdir(parents=True, exist_ok=True, mode=0o700)
    if action == "scan":
        return scan()
    if action == "pause":
        if PAUSE.exists():
            PAUSE.unlink()
        else:
            PAUSE.touch()
        return scan()
    if action == "clear":
        if OLD.exists():
            old = set(json.loads(OLD.read_text()))
            for ident, desc in history().items():
                if ident in old or desc.strip() in old:
                    write_pin(decode(ident), "Legacy")
            OLD.unlink()
        for meta in DATA.glob("p*.json"):
            info = json.loads(meta.read_text())
            if info.get("source"):
                meta.write_text(json.dumps(dict(info, source="", preview=None)))
        run("cliphist", "wipe")
        for file in (CACHE / "clipboard-thumbnails").glob("*.png"):
            file.unlink()
        return scan()
    if action == "delete":
        if key.startswith("p"):
            path = pin_path(key)
            path.unlink()
            path.with_suffix(".json").unlink(missing_ok=True)
        else:
            desc = history()[key]
            run("cliphist", "delete", data=f"{key}\t{desc}".encode())
        return scan()
    raw = req["text"].encode() if "text" in req else decode(key)
    if action == "pin":
        saved = write_pin(
            raw, req["group"], key if key.isdecimal() and "text" not in req else ""
        )
        return dict(**scan(), selected=saved)
    if action == "copy":
        subprocess.run(
            ["wl-copy"],
            input=raw,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=6,
            check=True,
        )
        return {"copied": True}
    if action == "qr":
        if len(raw) > 1800:
            return {"error": "QR codes support up to 1,800 bytes here"}
        return picture(run("qrencode", "-o", "-", "-s", "6", data=raw))
    if action == "format":
        return preview(
            json.dumps(json.loads(raw), indent=2, ensure_ascii=False).encode(), 0
        )
    if action in ("preview", "ocr"):
        return preview(raw, req.get("index", 0), action == "ocr")
    raise ValueError()


if __name__ == "__main__":
    if sys.argv[1:] == ["store"]:
        store()
    else:
        try:
            result = handle(json.loads(sys.stdin.readline()))
        except (
            OSError,
            ValueError,
            KeyError,
            IndexError,
            ImportError,
            subprocess.SubprocessError,
        ):
            result = {"error": "Action unavailable. Refresh history and try again."}
        print(json.dumps(result))
