#!/usr/bin/env python3
"""Apply a wallpaper through Skwd Deck with full matushell-aligned transition support."""
from __future__ import annotations

import json
import os
import random
import socket
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import skwd_catalog as catalog  # noqa: E402

VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov", ".m4v", ".avi"}


def is_animated_gif(path: str) -> bool:
    """Count GIF image descriptors without decoding pixels (matches matushell classify.go)."""
    try:
        with open(path, "rb") as fh:
            if not fh.read(6).startswith(b"GIF8"):
                return False
            lsd = fh.read(7)
            if len(lsd) < 7:
                return False
            if lsd[4] & 0x80:
                skip = 3 * (1 << ((lsd[4] & 0x07) + 1))
                fh.seek(skip, os.SEEK_CUR)
            frames = 0
            while frames < 2:
                b = fh.read(1)
                if not b:
                    return False
                block = b[0]
                if block == 0x21:
                    if not fh.read(1):
                        return False
                    while True:
                        sz_b = fh.read(1)
                        if not sz_b or sz_b[0] == 0:
                            break
                        fh.seek(sz_b[0], os.SEEK_CUR)
                elif block == 0x2C:
                    frames += 1
                    desc = fh.read(9)
                    if len(desc) < 9:
                        return False
                    if desc[8] & 0x80:
                        skip = 3 * (1 << ((desc[8] & 0x07) + 1))
                        fh.seek(skip, os.SEEK_CUR)
                    if not fh.read(1):
                        return False
                    while True:
                        sz_b = fh.read(1)
                        if not sz_b or sz_b[0] == 0:
                            break
                        fh.seek(sz_b[0], os.SEEK_CUR)
                else:
                    return False
            return True
    except OSError:
        return False


def wire_kind(path: str) -> str:
    ext = Path(path).suffix.lower()
    if ext in VIDEO_EXTS:
        return "video"
    if ext == ".gif" and is_animated_gif(path):
        return "video"
    return "static"


def _ensure_daemon_started() -> None:
    res = subprocess.run(
        ["systemctl", "--user", "start", "skwd-walld.service"],
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )
    if res.returncode == 5:
        subprocess.run(
            ["systemctl", "--user", "daemon-reload"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
        )
        res = subprocess.run(
            ["systemctl", "--user", "start", "skwd-walld.service"],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
    if res.returncode != 0:
        detail = (res.stderr or res.stdout).strip()
        if res.returncode == 5:
            raise SystemExit(
                "skwd-walld.service not found. Install skwd-deck-bin and skwd-paper-bin, "
                "then run: systemctl --user daemon-reload && systemctl --user enable --now skwd-walld.service"
            )
        raise SystemExit(f"Could not start skwd-walld.service: {detail or f'exit {res.returncode}'}")


def connect() -> socket.socket:
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    endpoint = os.environ.get("SKWD_WALL_V2_SOCK") or os.path.join(
        runtime_dir, "skwd-wall-v2/wall.sock"
    )
    for attempt in range(51):
        client = socket.socket(socket.AF_UNIX)
        client.settimeout(30)
        try:
            client.connect(endpoint)
            return client
        except (FileNotFoundError, ConnectionRefusedError):
            client.close()
            if attempt == 50:
                raise
            if attempt == 0:
                _ensure_daemon_started()
            time.sleep(0.1)
    raise RuntimeError("Could not connect to skwd-walld socket")


def apply(path: str, transition_override: str = "", duration_override: int | None = None) -> None:
    prefs = catalog.read_prefs()
    catalog.ensure_skwd_config(overrides=prefs)

    raw_trans = str(transition_override or "").strip().lower()
    explicit_none = raw_trans in ("none", "off")
    enabled = bool(prefs["wallTransitionEnabled"]) and not explicit_none

    families = catalog.CANONICAL_FAMILIES
    shader_map = catalog.all_shaders(families)

    requested = raw_trans if (raw_trans and raw_trans != "auto") else str(prefs["wallTransitionShader"])
    resolved = catalog.resolve_shader(requested, families)
    if resolved == "none":
        enabled = False
        resolved = "crossfade"

    if enabled and resolved == "random":
        pool = [sid for sid in shader_map.keys() if sid != "random"]
        shader = random.choice(pool) if pool else "crossfade"
    else:
        shader = resolved

    params: dict[str, object] = {
        "path": path,
        "output": "*",
        "type": wire_kind(path),
        "mute": True,
        "notify": False,
        "no_transition": not enabled,
    }
    if enabled:
        params["transition"] = True
        params["transition_shader"] = shader
        meta = shader_map.get(shader, {})
        authored_ms = meta.get("duration_ms")
        if duration_override is not None and duration_override > 0:
            params["transition_duration_ms"] = int(duration_override)
        elif prefs["wallTransitionPresetTiming"] and isinstance(authored_ms, int) and authored_ms > 0:
            params["transition_duration_ms"] = authored_ms
        else:
            params["transition_duration_ms"] = max(150, min(5000, int(prefs["wallTransitionDurationMs"])))

    request = {"method": "wall.apply", "params": params, "id": 1}
    with connect() as client:
        client.sendall((json.dumps(request) + "\n").encode("utf-8"))
        with client.makefile("rb") as reader:
            reply = json.loads(reader.readline(1024 * 1024))
    if reply.get("id") != 1 or "error" in reply or "result" not in reply:
        raise SystemExit(f"Skwd rejected wallpaper: {reply.get('error', reply)}")


if __name__ == "__main__":
    target = sys.argv[1]
    trans = sys.argv[2] if len(sys.argv) > 2 else ""
    dur = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else None
    apply(target, trans, dur)
