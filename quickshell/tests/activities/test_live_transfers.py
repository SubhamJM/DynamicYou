import sqlite3
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from gi.repository import GLib

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from live_transfers import Transfers, phone_receipt


class PhoneReceiptTests(unittest.TestCase):
    plugin = "/modules/kdeconnect/devices/example/share"

    def receipt(self, uri):
        return phone_receipt(self.plugin, GLib.Variant("(s)", (uri,)))

    def test_completed_file_with_escaped_name(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "photo #1 (copy).jpg"
            self.assertIsNone(self.receipt(file.as_uri()))
            file.touch()
            self.assertEqual(self.receipt(file.as_uri()), {
                "kind": "file", "name": file.name, "folder": directory,
            })
            alias = file.with_name("alias")
            alias.symlink_to(file)
            self.assertIsNone(self.receipt(alias.as_uri()))
            self.assertIsNone(self.receipt(file.parent.as_uri()))

    def test_link_keeps_payload_private(self):
        self.assertEqual(self.receipt("https://example.org/?private=true"), {"kind": "link"})
        for value in ("file://other-host/home/a", "https://", "data:text/plain,hello", "https://["):
            self.assertIsNone(self.receipt(value))

    def test_reject_wrong_signal_shape_or_path(self):
        self.assertIsNone(phone_receipt(self.plugin, GLib.Variant("(i)", (42,))))
        self.assertIsNone(phone_receipt("/other/share", GLib.Variant("(s)", ("https://example.org",))))


class TransferTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        isolated = patch.dict("os.environ", XDG_CONFIG_HOME=temp.name)
        isolated.start()
        self.addCleanup(isolated.stop)
        self.tracker = Transfers(self.folder)
        self.now = time.monotonic()
        wake = patch.object(self.tracker, "wake")
        wake.start()
        self.addCleanup(wake.stop)

    def send(self, **values):
        fields = {
            k: GLib.Variant("b" if isinstance(v, bool) else "d", v)
            for k, v in values.items()
        }
        payload = GLib.Variant("(sa{sv})", ("application://firefox.desktop", fields))
        self.tracker.update(None, "sender", None, None, None, payload)

    def test_rate_rename_and_stale(self):
        f = self.folder / "video.mp4.part"
        f.write_bytes(b"x" * 512)
        self.tracker.touch(f)
        self.assertEqual(self.tracker.sample(self.now + 1)[0]["progress"], -1)
        f.write_bytes(b"x" * 1024)
        row = self.tracker.sample(self.now + 2)[0]
        self.assertEqual(row["speed"], 512)
        self.assertEqual(row["title"], "video.mp4")
        self.assertEqual(self.tracker.sample(self.now + 33), [])
        self.tracker.touch(f)
        f.rename(self.folder / "video.mp4")
        self.assertEqual(self.tracker.sample(self.now + 34), [])

    def test_browser_total_only_for_matching_active_path(self):
        db = self.folder / "net.imput.helium/Default/History"
        db.parent.mkdir(parents=True)
        f = self.folder / "partial.zip.crdownload"
        f.write_bytes(b"x" * 650)
        other = self.folder / "other.crdownload"
        other.touch()
        with sqlite3.connect(db) as conn:
            conn.execute(
                "CREATE TABLE downloads(id INTEGER PRIMARY KEY, state INTEGER, current_path TEXT, total_bytes INTEGER)"
            )
            conn.executemany(
                "INSERT INTO downloads(state,current_path,total_bytes) VALUES (?,?,?)",
                [(0, str(f), 1000), (1, str(f), 2000), (1, str(other), 900)],
            )
        conn.close()
        self.tracker.touch(f)
        self.tracker.touch(other)
        rows = self.tracker.sample(self.now + 1)
        self.assertEqual([row["progress"] for row in rows], [0.65, -1])

    def test_progress(self):
        self.send(progress=0.42)
        self.assertEqual(self.tracker.sample(self.now)[0]["progress"], 0.42)
        self.send(**{"progress-visible": False})
        self.assertFalse(self.tracker.sample(self.now))
        self.send(progress=0.42)
        self.assertFalse(self.tracker.sample(self.now + 100))

    def test_parallel_files(self):
        for name in ["a.part", "b.crdownload", "regular.txt"]:
            path = self.folder / name
            path.touch()
            self.tracker.touch(path)
        self.send(progress=0.3)
        rows = self.tracker.sample(self.now + 1)
        self.assertEqual(len(rows), 2)
        self.assertTrue(all(row["progress"] == -1 for row in rows))

    def test_ignore_symlinks(self):
        path = self.folder / "link.part"
        path.symlink_to(__file__)
        self.tracker.touch(path)
        self.assertFalse(self.tracker.sample(self.now))


if __name__ == "__main__":
    unittest.main()
