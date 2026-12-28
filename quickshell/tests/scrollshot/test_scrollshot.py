"""Exercise the real matcher and exporter without reading the user's screen."""
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import scrollshot as ss


class ScrollTests(unittest.TestCase):
    def setUp(self):
        rng = ss.np.random.default_rng(17)
        self.doc = Image.fromarray(rng.integers(0, 256, (2200, 320, 3), dtype="uint8"))
        self.stack = ss.Stack()

    def frame(self, start, height=440):
        return self.doc.crop((0, start, self.doc.width, start + height))

    def test_lossless_and_undo(self):
        for start in [0, 271, 408, 629]:
            self.stack.add(self.frame(start))
        self.assertEqual(self.stack.render().tobytes(), self.frame(0, 1069).tobytes())
        self.stack.undo()
        self.assertEqual(self.stack.render().tobytes(), self.frame(0, 848).tobytes())
        self.stack.add(self.frame(700))
        self.assertEqual(self.stack.render().tobytes(), self.frame(0, 1140).tobytes())

    def test_sticky_header_and_footer(self):
        for start in [0, 220, 326, 515]:
            im = self.frame(start)
            im.paste("red", (0, 0, 320, 62))
            im.paste("blue", (0, 400, 320, 440))
            self.stack.add(im)
        wanted = self.frame(0, 955)
        wanted.paste("red", (0, 0, 320, 62))
        wanted.paste("blue", (0, 915, 320, 955))
        self.assertEqual(wanted.tobytes(), self.stack.render().tobytes())

    def test_text_and_scrollbar(self):
        self.doc = Image.new("RGB", (515, 1600), "#111115")
        draw = ImageDraw.Draw(self.doc)
        for i in range(70):
            draw.text((15, 23*i), f"Line {i}   ·  value is {i * 837}   " + ("string " * (i % 6)), font_size=16)
        for i in (0, 111, 345, 622):
            image = self.frame(i)
            image.paste("gray", (510, i//3, 515, i//3+32))
            self.stack.add(image)
        self.assertEqual(self.stack.height, 1062)
        self.assertEqual(self.stack.render().crop((0, 0, 500, 1062)).tobytes(),
                         self.doc.crop((0, 0, 500, 1062)).tobytes())

    def test_duplicate_reverse_jump_and_resize(self):
        self.stack.add(self.frame(185))
        for invalid in [self.frame(185), self.frame(0), self.frame(632), self.frame(191, 436)]:
            with self.assertRaises(ss.Retry):
                self.stack.add(invalid)
        self.assertEqual(len(self.stack.frames), 1)
        self.assertEqual(self.stack.render().tobytes(), self.frame(185).tobytes())

    def test_ambiguous_pattern(self):
        self.doc = Image.fromarray(ss.np.tile(ss.np.asarray(self.frame(0, 20)), (70, 1, 1)))
        self.stack.add(self.frame(0))
        with self.assertRaises(ss.Retry):
            self.stack.add(self.frame(113))

    def test_atomic_export_when_clipboard_unavailable(self):
        self.stack.add(self.frame(0))
        self.stack.add(self.frame(241))
        with TemporaryDirectory() as folder, patch.dict(ss.os.environ, {"XDG_SCREENSHOTS_DIR":folder}), \
                patch.object(ss.subprocess, "run", side_effect=FileNotFoundError):
            result = ss.save(self.stack)
            self.assertFalse(result["copied"])
            self.assertEqual(len(list(Path(folder).iterdir())), 1)
            with Image.open(result["path"]) as captured:
                self.assertEqual(captured.tobytes(), self.frame(0, 681).tobytes())
