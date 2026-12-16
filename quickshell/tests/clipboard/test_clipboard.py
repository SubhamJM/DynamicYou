import io
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import clipboard_manager as cm


class ClipboardTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        env = patch.dict(
            os.environ,
            XDG_CACHE_HOME=str(base),
            XDG_DATA_HOME=str(base),
            CLIPBOARD_STATE="data",
        )
        env.start()
        self.addCleanup(env.stop)
        paths = patch.multiple(
            cm,
            DATA=base / "pins",
            CACHE=base,
            OLD=base / "old.json",
            PAUSE=base / "pins/paused",
        )
        paths.start()
        self.addCleanup(paths.stop)
        # Refuse destructive tests unless cliphist itself confirms isolation.
        self.assertIn(
            str(base / "cliphist/db"),
            subprocess.run(
                ["cliphist", "-help"], capture_output=True, text=True, check=False
            ).stderr,
        )
        cm.run("cliphist", "store", data=b'{"test":1}')
        self.key = next(iter(cm.history()))

    def test_pin(self):
        result = cm.handle({"action": "pin", "key": self.key, "group": "Code"})
        self.assertEqual(len(result["rows"]), 1)
        key = result["selected"]
        cm.handle({"action": "pin", "key": key, "group": "Work"})
        self.assertEqual(cm.handle({"action": "clear"})["rows"][0]["group"], "Work")
        self.assertEqual(cm.decode(key), b'{"test":1}')
        self.assertFalse(cm.handle({"action": "delete", "key": key})["rows"])

    def test_history(self):
        self.assertIn("rich", cm.handle({"action": "preview", "key": self.key}))
        self.assertIn("\n", cm.handle({"action": "format", "key": self.key})["text"])
        self.assertTrue(
            cm.handle({"action": "qr", "key": self.key})["image"].startswith(
                "data:image/png"
            )
        )
        self.assertFalse(cm.handle({"action": "delete", "key": self.key})["rows"])

    def test_privacy(self):
        with patch.object(os, "execvp") as store:
            self.assertTrue(cm.handle({"action": "pause"})["paused"])
            cm.store()
            self.assertFalse(cm.handle({"action": "pause"})["paused"])
            with patch.object(cm, "run", return_value=b'{"class":"KeePassXC"}'):
                cm.store()
            with patch.dict(os.environ, CLIPBOARD_STATE="sensitive"):
                cm.store()
            store.assert_not_called()
            with patch.object(cm, "run", return_value=b'{"class":"editor"}'):
                cm.store()
            store.assert_called_once()

    @unittest.skipUnless(shutil.which("tesseract"), "OCR unavailable")
    def test_image(self):
        im = Image.new("RGB", (450, 100), "white")
        ImageDraw.Draw(im).text(
            (25, 18), "HELLO WORLD", font=ImageFont.load_default(size=48), fill="black"
        )
        buf = io.BytesIO()
        im.save(buf, "PNG")
        self.assertEqual(cm.preview(buf.getvalue(), 0)["info"], "450 × 100")
        self.assertIn("HELLO", cm.preview(buf.getvalue(), 0, True)["text"])


if __name__ == "__main__":
    unittest.main()
