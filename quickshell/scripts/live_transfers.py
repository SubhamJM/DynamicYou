#!/usr/bin/env python3
"""Stream local download activity to Quickshell without reading file contents."""

import ctypes
import json
import os
import signal
import sqlite3
import stat as filemode
import subprocess
import sys
import time
from contextlib import closing
from pathlib import Path
from urllib.parse import urlsplit

from gi.repository import Gio, GLib


def phone_receipt(path, params):
    """KDE Connect emits shareReceived after committing the final (possibly renamed) file."""
    if params.get_type_string() != "(s)":
        return None
    parts = path.split("/")
    if len(parts) != 6 or parts[1:4] != ["modules", "kdeconnect", "devices"] or not parts[4] or parts[5] != "share":
        return None
    uri, = params.unpack()
    try:
        url = urlsplit(uri)
        if url.scheme in ("http", "https") and url.hostname:
            return {"kind": "link"}
        if url.scheme != "file" or url.netloc not in ("", "localhost") or not url.path.startswith("/"):
            return None
        local = Gio.File.new_for_uri(uri).get_path()
        if local and filemode.S_ISREG(os.lstat(local).st_mode):
            dest = Path(local)
            return {"kind": "file", "name": dest.name, "folder": str(dest.parent)}
    except (ValueError, OSError):
        pass
    return None


def _bind_parent_death_signal():
    """Exit cleanly when Quickshell exits or crashes on Linux."""
    if not sys.platform.startswith("linux"):
        return
    try:
        libc = ctypes.CDLL("libc.so.6", use_errno=True)
        # PR_SET_PDEATHSIG = 1
        libc.prctl(1, signal.SIGTERM, 0, 0, 0)
    except (OSError, AttributeError):
        pass


def _safe_emit(payload):
    try:
        print(payload, flush=True)
        return True
    except BrokenPipeError:
        raise SystemExit(0)


def receive_share(conn, sender, path, interface, signal, params):
    receipt = phone_receipt(path, params)
    if receipt:
        _safe_emit(json.dumps({"phoneReceipt": receipt}))


def downloads():
    try:
        folder = Path(
            subprocess.check_output(["xdg-user-dir", "DOWNLOAD"], text=True).strip()
        )
        if folder.is_absolute() and folder != Path.home():
            return folder
    except (OSError, subprocess.SubprocessError):
        pass
    return Path.home() / "Downloads"


def chromium_total(path):
    # Only match an active partial file. Never fetch URLs, titles or browsing data.
    base = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
    for browser in (
        "net.imput.helium",
        "google-chrome",
        "chromium",
        "BraveSoftware/Brave-Browser",
        "vivaldi",
    ):
        for db in (base / browser).glob("*/History"):
            if not db.is_file():
                continue
            try:
                with closing(
                    sqlite3.connect(db.as_uri() + "?mode=ro", uri=True, timeout=0.02)
                ) as conn:
                    row = conn.execute(
                        "SELECT total_bytes FROM downloads WHERE state=0 AND current_path=? AND total_bytes>0 ORDER BY id DESC LIMIT 1",
                        (str(path),),
                    ).fetchone()
                    if row:
                        return row[0]
            except sqlite3.Error:
                continue
    return 0


class Transfers:
    def __init__(self, folder):
        self.folder = folder
        self.files = {}
        self.totals = {}
        self.apps = {}
        self.previous = None
        self.tick = 0

    def touch(self, path):
        if path and path.suffix.lower() in {".part", ".crdownload", ".download"}:
            self.files.setdefault(path, (0, time.monotonic(), 0, time.monotonic()))
            self.wake()

    def changed(self, monitor, file, other, event):
        for candidate in (file, other):
            if candidate and candidate.get_path():
                self.touch(Path(candidate.get_path()))

    def update(self, conn, sender, path, interface, signal, params):
        if params.get_type_string() != "(sa{sv})":
            return
        uri, fields = params.unpack()
        key = sender, uri
        progress = fields.get("progress")
        if fields.get("progress-visible") is False or progress == 1:
            self.apps.pop(key, None)
        elif isinstance(progress, (int, float)) and 0 <= progress <= 1:
            self.apps[key] = (progress, time.monotonic())
        else:
            return
        self.wake()

    def wake(self):
        if not self.tick:
            self.tick = GLib.timeout_add(200, self.emit)

    def sample(self, now):
        rows = []
        for path, (last, stamp, speed, changed) in list(self.files.items()):
            try:
                stat = path.lstat()
                if not filemode.S_ISREG(stat.st_mode):
                    raise ValueError
            except (OSError, ValueError):
                self.totals.pop(path, None)
                del self.files[path]
                continue
            size = stat.st_size
            if size != last:
                changed = now
            if now - changed >= 30:
                self.totals.pop(path, None)
                del self.files[path]
                continue
            if now - stamp >= 0.7:
                speed = max(0, (size - last) / (now - stamp)) if last else 0
                last, stamp = size, now
            self.files[path] = last, stamp, speed, changed
            progress = -1
            if path.suffix.lower() == ".crdownload":
                total, retry = self.totals.get(path, (0, 0))
                if not total and now >= retry:
                    total = chromium_total(path)
                    self.totals[path] = total, now + 5
                if total > 0 and size <= total:
                    progress = min(size / total, 0.99)
            rows.append(
                {"title": path.stem, "size": size, "speed": speed, "progress": progress}
            )
        for key, (value, seen) in list(self.apps.items()):
            if now - seen > 90:
                del self.apps[key]
                continue
            app = key[1].split("/")[-1].removesuffix(".desktop")
            browser = any(
                name in app.lower()
                for name in (
                    "firefox",
                    "zen",
                    "chrom",
                    "brave",
                    "vivaldi",
                    "helium",
                    "librewolf",
                    "edge",
                )
            )
            if (
                browser
                and len(rows) == 1
                and len(self.apps) == 1
                and rows[0]["progress"] < 0
            ):
                rows[0]["progress"] = value
            elif not browser or not rows:
                rows.append(
                    {"title": app or "Transfer", "progress": value, "app": True}
                )
        return rows

    def emit(self):
        self.tick = 0
        rows = self.sample(time.monotonic())
        line = json.dumps({"folder": str(self.folder), "rows": rows})
        if line != self.previous:
            _safe_emit(line)
            self.previous = line
        if self.files or self.apps:
            self.tick = GLib.timeout_add(850, self.emit)
        return False

    def start(self):
        monitor = Gio.File.new_for_path(str(self.folder)).monitor_directory(
            Gio.FileMonitorFlags.WATCH_MOVES, None
        )
        monitor.connect("changed", self.changed)
        try:
            for path in self.folder.iterdir():
                if (
                    path.suffix.lower() in {".part", ".crdownload", ".download"}
                    and time.time() - path.lstat().st_mtime < 10
                ):
                    self.touch(path)
        except OSError:
            pass
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        # Follow the daemon's bus owner across restarts, even with Phone Link closed.
        bus.signal_subscribe(
            "org.kde.kdeconnect", "org.kde.kdeconnect.device.share", "shareReceived",
            None, None, Gio.DBusSignalFlags.NONE, receive_share,
        )
        bus.signal_subscribe(
            None,
            "com.canonical.Unity.LauncherEntry",
            "Update",
            None,
            None,
            Gio.DBusSignalFlags.NONE,
            self.update,
        )
        self.wake()
        GLib.MainLoop().run()


if __name__ == "__main__":
    _bind_parent_death_signal()
    Transfers(downloads()).start()
