"""Local Spotlight providers. Never pass queries to a shell."""
import json
import os
from pathlib import Path
import subprocess
import sys


def result(path, home):
    folder = path.is_dir()
    parent = path.parent
    if parent.is_relative_to(home):
        parent = Path("~") / parent.relative_to(home)
    return dict(kind="file", title=path.name or "/", subtitle=str(parent),
                payload=str(path), glyph="folder" if folder else "draft",
                iconName="", actionText="Yazi")


def path_matches(query, home):
    if query == "~" or query.startswith("~/"):
        query = str(home) + query[1:]
    path = Path(os.path.abspath(home / query))
    if path.exists() and (not query.endswith("/") or path.is_dir()):
        return [result(path, home)]
    if query.endswith("/") or not path.parent.is_dir():
        return []
    prefix = path.name.casefold()
    matches = (p for p in path.parent.iterdir() if p.name.casefold().startswith(prefix))
    return [result(p, home) for p in sorted(matches, key=lambda p: p.name.casefold())[:48]]


def files(query, home):
    if not query:
        return []
    if query == "~" or "/" in query:
        return path_matches(query, home)
    args = ["fd", "--color", "never", "--threads", "2", "--max-results", "160",
            "--max-depth", "10", "--type", "f", "--type", "d", "--ignore-case",
            "--exclude", "node_modules", "--exclude", "target", "--exclude", "__pycache__",
            "--fixed-strings", "--print0", "--", query, str(home)]
    raw = subprocess.check_output(args, timeout=2)
    paths = [Path(p.decode()) for p in raw.split(b"\0") if p and valid_name(p)]
    q = query.casefold()

    def score(path):
        name = path.name.casefold()
        return (name != q, path.stem.casefold() != q, not name.startswith(q),
                len(path.parts), len(name), name, str(path))

    return [result(path, home) for path in sorted(paths, key=score)[:48]]


def valid_name(p):
    try:
        p.decode()
        return True
    except UnicodeDecodeError:
        return False


if __name__ == "__main__":
    try:
        print(json.dumps(files(input().strip(), Path.home())))
    except (OSError, ValueError, subprocess.SubprocessError):
        sys.exit(1)
