"""One private frame at a time, with no selection or clipboard side effects."""
import os
import subprocess
import sys
import tempfile
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageChops, ImageOps

import image_text
import shell_translate


def read_lines(tsv, width, height, language):
    """Return text and normalized bounds in the unpadded captured crop."""
    groups = {}
    for record in tsv.splitlines():
        cells = record.split("\t", 11)
        if len(cells) != 12 or cells[0] != "5" or not cells[11].strip():
            continue
        x, y, w, h = map(int, cells[6:10])
        key = tuple(cells[1:5])  # page, block, paragraph, line
        groups.setdefault(key, []).append((x - 10, y - 10, x + w - 10, y + h - 10, cells[11].strip()))

    lines = []
    cjk = language.startswith(("jpn", "chi_"))
    for words in groups.values():
        source = ""
        for *_, word in words:
            if source and (not cjk or (source[-1].isascii() and word[0].isascii())):
                source += " "
            source += word
        source = image_text.clean_text(source)
        if not source:
            continue
        left = max(0, min(word[0] for word in words)) / width
        top = max(0, min(word[1] for word in words)) / height
        right = min(width, max(word[2] for word in words)) / width
        bottom = min(height, max(word[3] for word in words)) / height
        lines.append({"source": source, "box": [left, top, right - left, bottom - top]})
    return lines


def recognize(image, language):
    # Reuse the shell's local OCR tools without restarting a neural model per frame.
    width, height = image.size
    if max(width, height) < 1200:
        factor = min(2, 1500 / max(width, height))
        image = image.resize((round(width * factor), round(height * factor)), Image.Resampling.LANCZOS)
    if image.resize((1, 1)).getpixel((0, 0)) < 115:
        image = ImageOps.invert(image)
    image = ImageOps.expand(ImageOps.autocontrast(image), border=10, fill=255)
    mode = "5" if language.endswith("_vert") else "6"
    result = image_text.run_managed(
        ["tesseract", "stdin", "stdout", "-l", language, "--psm", mode, "quiet", "tsv"],
        input_bytes=image_text.png_bytes(image), timeout=8,
    )
    if result.returncode:
        raise ValueError("OCR failed. Check the selected language pack.")
    return read_lines(result.stdout.decode("utf-8", errors="replace"),
                      image.width - 20, image.height - 20, language)


@lru_cache(maxsize=24)
def translated(text, target):
    if not text or not target:
        return text
    result = shell_translate.translate("auto", target, text)
    if result.get("error"):
        raise ValueError(result["error"])
    return result["text"]


class Lens:
    def __init__(self, language, target):
        self.language = language
        self.target = target
        self.previous = None

    def read(self, frame):
        # Keep the last processed pixels as the reference so slow changes accumulate.
        if self.previous is not None and self.previous.size == frame.size:
            diff = ImageChops.difference(self.previous, frame)
            if sum(diff.histogram()[24:]) < 12:
                return {"unchanged": True}
        lines = recognize(frame, self.language)
        text = "\n".join(line["source"] for line in lines)
        output = translated(text, self.target)
        results = [part.strip() for part in output.splitlines() if part.strip()]
        if len(results) != len(lines):
            # A translator may merge or split sentences. Keep the passage together
            # rather than assigning a translation to the wrong line.
            lines = [{"source": text, "translation": output, "box": [0, 0, 1, 1]}]
        else:
            for line, result in zip(lines, results):
                line["translation"] = result
        self.previous = frame.copy()
        return {"text": output, "lines": lines}


def serve():
    language, target = sys.argv[1:3]
    os.environ["OMP_THREAD_LIMIT"] = "1"
    lens = Lens(language, target)
    with tempfile.TemporaryDirectory(prefix="dy-lens-", dir=os.environ.get("XDG_RUNTIME_DIR") or None) as folder:
        path = Path(folder) / "crop.png"
        shell_translate.emit({"path": str(path)})
        for command in sys.stdin:
            if command.strip() != "frame":
                break
            try:
                try:
                    with Image.open(path) as image:
                        frame = image.convert("L")
                finally:
                    # No frame remains on disk during OCR or a translation request.
                    path.unlink(missing_ok=True)
                reply = lens.read(frame)
            except subprocess.TimeoutExpired:
                reply = {"error": "OCR timed out. Try a smaller crop."}
            except OSError:
                reply = {"error": "Cannot read the crop. Check Tesseract and try again."}
            except ValueError as exc:
                reply = {"error": str(exc)}
            shell_translate.emit(reply)


if __name__ == "__main__":
    serve()
