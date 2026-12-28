#!/usr/bin/env python3
"""Store the Dynamic You scratchpad and checklist."""

import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse


LEGACY_FILE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "quickshell/notes.json"
NOTES_FILE = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "dynamic-you/notepad/notes.json"
BACKUPS = NOTES_FILE.parent / "backups"
MEDIA_DIR = NOTES_FILE.parent / "notes-media"
IMAGE_EXTS = {
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/webp": ".webp",
    "image/gif": ".gif",
    "image/svg+xml": ".svg",
}
ALLOWED_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".svg", ".bmp"}
MAX_TEXT_BYTES = 2 * 1024 * 1024


def paste_image():
    listed = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True)
    if listed.returncode != 0:
        sys.exit(2)
    types = [line.strip().lower() for line in listed.stdout.splitlines() if line.strip()]
    mime = next((m for m in ("image/png", "image/webp", "image/jpeg", "image/jpg", "image/gif", "image/svg+xml") if m in types), None)
    if not mime:
        sys.exit(2)
    raw = subprocess.run(["wl-paste", "--no-newline", "--type", mime], capture_output=True)
    if raw.returncode != 0 or not raw.stdout:
        sys.exit(2)
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    dest = MEDIA_DIR / f"img-{time.time_ns()}{IMAGE_EXTS[mime]}"
    dest.write_bytes(raw.stdout)
    print(json.dumps({"path": str(dest), "url": dest.as_uri(), "name": dest.stem}))


def import_image(src_path):
    src = Path(src_path).expanduser().resolve()
    if not src.is_file() or src.suffix.lower() not in ALLOWED_EXTS:
        raise ValueError("Unsupported image file")
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    try:
        src.relative_to(MEDIA_DIR.resolve())
        dest = src
    except ValueError:
        dest = MEDIA_DIR / f"img-{time.time_ns()}{src.suffix.lower()}"
        shutil.copy2(src, dest)
    print(json.dumps({"path": str(dest), "url": dest.as_uri(), "name": src.stem}))


def read_text_file(src_path):
    src = Path(src_path).expanduser().resolve()
    if not src.is_file():
        raise ValueError("File not found")
    if src.stat().st_size > MAX_TEXT_BYTES:
        raise ValueError("File exceeds 2 MB limit")
    print(json.dumps({"path": str(src), "name": src.name, "text": src.read_text(encoding="utf-8")}))


def migrate():
    if NOTES_FILE.exists() or not LEGACY_FILE.is_file():
        return
    data = normalize(json.loads(LEGACY_FILE.read_text(encoding="utf-8")))
    old_media = LEGACY_FILE.parent / "notes-media"
    if old_media.is_dir():
        MEDIA_DIR.mkdir(mode=0o700, exist_ok=True)
        for src in old_media.iterdir():
            if src.is_file() and not src.is_symlink():
                dest = MEDIA_DIR / src.name
                if not dest.exists():
                    shutil.copy2(src, dest)
                data["scratchpad"] = data["scratchpad"].replace(src.as_uri(), dest.as_uri())
    save(data)


def load():
    if not NOTES_FILE.exists():
        return {"scratchpad": "", "todos": [], "notes": [], "activeNoteId": "tasks"}
    data = json.loads(NOTES_FILE.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("Expected a notes object")
    return normalize(data)


def normalize(data):
    if not isinstance(data, dict):
        raise ValueError("Expected a notes object")
    entries = data.get("notes", [])
    if not isinstance(entries, list):
        entries = []
    data["notes"] = entries
    for identifier, field, kind, default in (
        ("scratchpad", "scratchpad", str, ""),
        ("tasks", "todos", list, []),
    ):
        record = next((note for note in entries if isinstance(note, dict) and note.get("id") == identifier), {})
        legacy = record.get("content" if identifier == "scratchpad" else "todos")
        if not isinstance(data.get(field), kind):
            data[field] = legacy if isinstance(legacy, kind) else default
    return data


def save(data):
    data = normalize(data)
    for ident, role, title in (("scratchpad", "note", "Scratchpad"), ("tasks", "tasks", "Tasks & Projects")):
        entry = next((note for note in data["notes"] if isinstance(note, dict) and note.get("id") == ident), None)
        if entry is None:
            entry = {"id": ident, "type": role, "title": title, "todos": []}
            data["notes"].append(entry)
        if ident == "scratchpad":
            entry["content"] = data["scratchpad"]
        else:
            entry["todos"] = data["todos"]
            entry["content"] = "\n".join(
                f"- [{'x' if task.get('done') else ' '}] {task.get('text', '')}" for task in data["todos"]
            )
        entry["updated_at"] = int(time.time())
    data.setdefault("activeNoteId", "tasks")
    if NOTES_FILE.exists():
        previous = NOTES_FILE.read_text(encoding="utf-8")
        old = normalize(json.loads(previous))
        BACKUPS.mkdir(mode=0o700, exist_ok=True)
        # Typing in the scratchpad must never rotate out the task history.
        if old["todos"] != data["todos"]:
            write_atomic(BACKUPS / f"tasks-{time.time_ns()}.json", previous)
            for path in sorted(BACKUPS.glob("tasks-*.json"))[:-30]:
                path.unlink()
        write_atomic(BACKUPS / "previous.json", previous)
    write_atomic(NOTES_FILE, json.dumps(data, ensure_ascii=False, indent=2))


def write_atomic(target, content):
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=target.parent, delete=False) as stream:
        path = Path(stream.name)
        try:
            stream.write(content)
            stream.flush()
            if target.exists():
                path.chmod(target.stat().st_mode & 0o777)
            os.fsync(stream.fileno())
            path.replace(target)
            directory = os.open(target.parent, os.O_RDONLY | os.O_DIRECTORY)
            try:
                os.fsync(directory)
            finally:
                os.close(directory)
        finally:
            path.unlink(missing_ok=True)


def export(path, content):
    target = Path(path).expanduser()
    target.parent.mkdir(parents=True, exist_ok=True)
    write_atomic(target.resolve(), content)
    print("OK:" + str(target))


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "load"
    if action in ("export_txt", "export_md"):
        export(sys.argv[2], urllib.parse.unquote(sys.argv[3]))
        return
    if action == "paste-image":
        paste_image()
        return
    if action == "import-image-stdin":
        payload = json.loads(sys.stdin.readline())
        import_image(payload["path"])
        return
    if action == "read-file-stdin":
        payload = json.loads(sys.stdin.readline())
        read_text_file(payload["path"])
        return
    if action in ("export-stdin", "copy-stdin"):
        payload = json.loads(sys.stdin.readline())
        if action == "export-stdin":
            if payload.get("original") is not None:
                target = Path(payload["path"]).expanduser()
                if not target.is_file() or target.read_text(encoding="utf-8") != payload["original"]:
                    sys.exit(3)
            export(payload["path"], payload["text"])
        else:
            subprocess.run(["wl-copy", "--type", "text/plain"], input=payload["text"].encode(), check=True)
        return

    NOTES_FILE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with NOTES_FILE.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        migrate()
        data = load()
        if action == "load":
            print(json.dumps(data))
            return
        if action == "patch-stdin":
            payload = json.loads(sys.stdin.readline())
            if "todos" in payload:
                if not isinstance(payload["todos"], list) or not all(
                        isinstance(t, dict) and isinstance(t.get("text"), str) for t in payload["todos"]):
                    raise ValueError("Invalid task list")
                if payload.get("baseTasks") != data["todos"] and payload["todos"] != data["todos"]:
                    sys.exit(4)
                data["todos"] = payload["todos"]
            if "scratchpad" in payload:
                if not isinstance(payload["scratchpad"], str):
                    raise ValueError("Invalid scratchpad")
                if payload.get("baseText") != data["scratchpad"] and payload["scratchpad"] != data["scratchpad"]:
                    sys.exit(4)
                data["scratchpad"] = payload["scratchpad"]
        elif action == "save-stdin":
            payload = json.loads(sys.stdin.readline())
            if not isinstance(payload["scratchpad"], str) or not isinstance(payload["todos"], list):
                raise ValueError("Invalid notes snapshot")
            data.update(scratchpad=payload["scratchpad"], todos=payload["todos"])
        elif action in ("save_scratchpad_enc", "save_scratchpad_b64"):
            data["scratchpad"] = urllib.parse.unquote(sys.argv[2])
        elif action in ("save_todos_enc", "save_todos_b64"):
            data["todos"] = json.loads(urllib.parse.unquote(sys.argv[2]))
        elif action in ("save_notes_enc", "save_all_enc"):
            payload = json.loads(urllib.parse.unquote(sys.argv[2]))
            if isinstance(payload, list):
                data = {key: value for key, value in data.items() if key not in ("scratchpad", "todos")}
                data["notes"] = payload
            elif isinstance(payload, dict):
                data.update(payload)
            else:
                raise ValueError("Invalid notes data")
        else:
            raise ValueError("Unknown notes command")
        save(data)
        print("OK")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, IndexError, TypeError, ValueError, subprocess.SubprocessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
