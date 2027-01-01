"""Live crop OCR and translation checks. Never send test data to an external service."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import live_lens
import shell_translate


class LensTests(unittest.TestCase):
    def setUp(self):
        live_lens.translated.cache_clear()
        self.line = {"source": "Blue", "box": [0, 0, 1, 1]}
        self.frame = Image.new("L", (80, 24), 255)
        self.lens = live_lens.Lens("eng", "fr")

    def test_unchanged_and_cached_text(self):
        with patch.object(live_lens, "recognize", return_value=[self.line]) as ocr, \
             patch.object(shell_translate, "translate", return_value={"text": "Bleu"}) as send:
            self.assertEqual(self.lens.read(self.frame)["text"], "Bleu")
            self.assertTrue(self.lens.read(self.frame.copy())["unchanged"])
            self.frame.putpixel((0, 0), 0)
            self.assertTrue(self.lens.read(self.frame)["unchanged"])
            self.frame.paste(0, (0, 0, 8, 8))
            self.assertEqual(self.lens.read(self.frame)["text"], "Bleu")
            self.assertEqual(ocr.call_count, 2)
            send.assert_called_once_with("auto", "fr", "Blue")

    def test_local_and_blank_do_not_send(self):
        with patch.object(live_lens, "recognize", side_effect=[[self.line], []]), \
             patch.object(shell_translate, "translate") as send:
            self.assertEqual(live_lens.Lens("eng", "").read(self.frame)["text"], "Blue")
            self.assertEqual(self.lens.read(self.frame)["text"], "")
            send.assert_not_called()

    def test_retry_unchanged_frame_after_error(self):
        with patch.object(live_lens, "recognize", return_value=[self.line]), \
             patch.object(shell_translate, "translate", side_effect=[{"error": "offline"}, {"text": "Bleu"}]):
            with self.assertRaisesRegex(ValueError, "offline"):
                self.lens.read(self.frame)
            self.assertEqual(self.lens.read(self.frame)["text"], "Bleu")

    def test_translation_payload(self):
        with patch.object(shell_translate, "requests", None), \
             patch.object(shell_translate, "request_translation_curl", return_value=("Bleu", "en")) as request:
            self.assertEqual(shell_translate.translate("auto", "fr", "Blue")["text"], "Bleu")
            url, body = request.call_args.args
            self.assertIn("tl=fr", url)
            self.assertNotIn("Blue", url)
            self.assertEqual(body, "Blue")

    def test_word_boxes_ignore_padding_and_keep_line_order(self):
        tsv = ("5\t1\t1\t1\t1\t1\t10\t10\t15\t10\t92\tBlue\n"
               "5\t1\t1\t1\t1\t2\t30\t10\t30\t10\t88\tsky\n"
               "5\t1\t1\t1\t2\t1\t10\t30\t25\t10\t90\tGreen")
        lines = live_lens.read_lines(tsv, 100, 40, "eng")
        self.assertEqual([line["source"] for line in lines], ["Blue sky", "Green"])
        self.assertEqual(lines[0]["box"], [0, 0, 0.5, 0.25])
        self.assertEqual(lines[1]["box"], [0, 0.5, 0.25, 0.25])
        with patch.object(live_lens, "recognize", return_value=lines), \
             patch.object(shell_translate, "translate", return_value={"text": "Ciel bleu\nVert"}) as send:
            result = self.lens.read(self.frame)
            self.assertEqual(result["lines"][1]["translation"], "Vert")
            send.assert_called_once_with("auto", "fr", "Blue sky\nGreen")

    def test_merged_translation_is_not_mislabelled(self):
        with patch.object(live_lens, "recognize", return_value=[self.line, {"source": "sky"}]), \
             patch.object(shell_translate, "translate", return_value={"text": "Ciel bleu"}):
            self.assertEqual(self.lens.read(self.frame)["lines"], [
                {"source": "Blue\nsky", "translation": "Ciel bleu", "box": [0, 0, 1, 1]}])
