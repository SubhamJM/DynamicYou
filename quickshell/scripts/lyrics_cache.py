#!/usr/bin/env python3
"""Migrate legacy monolithic lyrics JSON caches to per-track MD5-keyed JSON files."""
import hashlib
import json
import os
import sys

BASE_DIR = os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
    "quickshell",
    "lyrics",
)
ENTRIES_DIR = os.path.join(BASE_DIR, "entries")


def entry_path(provider: str, key: str) -> str:
    safe_p = "".join(c for c in provider if c.isalnum() or c in "-_") or "default"
    digest = hashlib.md5(key.encode("utf-8", errors="replace")).hexdigest()
    return os.path.join(ENTRIES_DIR, safe_p, f"{digest}.json")


def write_entry(provider: str, key: str, data: object) -> None:
    p = entry_path(provider, key)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    tmp = f"{p}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, separators=(",", ":"), ensure_ascii=False)
    os.replace(tmp, p)


def migrate_file(provider: str, legacy_path: str) -> int:
    src = legacy_path
    if not os.path.isfile(src) and os.path.isfile(legacy_path + ".migrated"):
        src = legacy_path + ".migrated"
    if not os.path.isfile(src):
        return 0
    try:
        with open(src, "r", encoding="utf-8") as f:
            blob = json.load(f)
    except Exception:
        return 0
    if not isinstance(blob, dict):
        return 0
    count = 0
    for k, v in blob.items():
        if isinstance(k, str) and v is not None:
            write_entry(provider, k, v)
            count += 1
    if src == legacy_path:
        try:
            os.replace(legacy_path, legacy_path + ".migrated")
        except OSError:
            pass
    return count


def main() -> int:
    mapping = {
        "betterlyrics": os.path.join(BASE_DIR, "betterlyrics.json"),
        "lrcmux": os.path.join(BASE_DIR, "lrcmux.json"),
        "netease": os.path.join(BASE_DIR, "netease.json"),
        "lrclib": os.path.join(BASE_DIR, "lyrics.json"),
    }
    total = 0
    for prov, path in mapping.items():
        os.makedirs(os.path.join(ENTRIES_DIR, prov), exist_ok=True)
        total += migrate_file(prov, path)
    print(f"Migrated {total} entries")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
