"""Join user-triggered grim captures of one vertically scrolling viewport."""
import io
import json
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import tempfile
from datetime import datetime

import numpy as np
from PIL import Image


class Retry(Exception):
    """Keep the current stack and let the user retry."""


def signature(image):
    # Preserve every vertical pixel. Shrink horizontally to ignore antialiasing,
    # and omit scrollbars along the outer edge.
    w, h = image.size
    edge = max(2, w // 40)
    strip = image.crop((edge, 0, w - edge, h)).convert("L")
    return np.asarray(strip.resize((80, h), Image.Resampling.BOX), dtype=np.float32)


def match(previous, current):
    if previous.shape != current.shape:
        raise Retry("Display size changed. Select the area again.")
    height = len(current)
    # Stationary top and bottom bands are typically a header and a footer.
    changed = np.flatnonzero(np.max(np.abs(previous - current), axis=1) > 6)
    if len(changed) < 5:
        raise Retry("No change. Scroll down, then add.")
    top, end = int(changed[0]), int(changed[-1]) + 1
    minimum = max(40, height // 5)
    if end - top < minimum:
        raise Retry("Scroll farther down, then add.")

    # For every possible displacement compute normalized squared error of
    # vertical edges. Correlate columns via FFT to keep tall captures fast.
    a = np.diff(previous[top:end], axis=0)
    b = np.diff(current[top:end], axis=0)
    n = len(a)
    length = 1 << (2 * n - 1).bit_length()
    shifts = np.arange(1, n - minimum + 2)
    if not shifts.size:
        raise Retry("Select more scrolling content.")
    spectrum = np.fft.rfft(a, length, axis=0) * np.fft.rfft(b, length, axis=0).conj()
    dots = np.fft.irfft(spectrum.sum(axis=1), length)[shifts]
    ea = np.cumsum(np.sum(a * a, axis=1)[::-1], dtype=np.float64)[::-1]
    eb = np.cumsum(np.sum(b * b, axis=1), dtype=np.float64)
    energy = ea[shifts] + eb[n - shifts - 1]
    error = 1 - 2 * dots / np.maximum(energy, 1)
    error[energy < 600] = 1
    best = int(error.argmin())
    offset = int(shifts[best])
    # Do not guess how many copies of a repeated pattern went by.
    alternate = error[np.abs(shifts - offset) > 2]
    if error[best] > .19 or (alternate.size and alternate.min() < error[best] * 1.2 + .001):
        raise Retry("Can't line up. Scroll back a little.")
    before = previous[top + offset:end]
    after = current[top:end - offset]
    delta = np.mean(np.abs(before - after), axis=1)
    if np.mean(delta > 6) > .13 or delta.mean() > 5:
        raise Retry("Keep the same window and overlap.")
    # Use the cleanest band near the middle as the seam. Static toolbars
    # survive once, from the first and last frames respectively.
    band = np.convolve(delta, np.ones(9) / 9, mode="same")
    middle = len(band) // 2
    seam = int((band + .002 * np.abs(np.arange(len(band)) - middle)).argmin())
    return offset, top + seam


class Stack:
    def __init__(self):
        self.frames = []
        self.height = 0
        self.width = 0
        self.bytes = 0

    def add(self, image):
        width, height = image.size
        if width < 90 or height < 100:
            raise Retry("Choose a larger area.")
        if self.frames and (width, height) != self.size:
            raise Retry("Display size changed. Start again.")
        rows = signature(image)
        shift, seam = match(self.frames[-1][1], rows) if self.frames else (height, 0)
        if self.height + shift > 32000 or width * (self.height + shift) > 40_000_000:
            raise Retry("Size limit reached. Finish this capture.")
        # Store the independent pieces for lossless undo. Never write the
        # intermediate captures to disk or to the clipboard.
        buf = io.BytesIO()
        image.save(buf, "PNG", compress_level=1)
        data = buf.getvalue()
        used = len(data) + rows.nbytes
        if self.bytes + used > 128 * 1024**2 or len(self.frames) >= 100:
            raise Retry("Capture full. Finish to save.")
        self.size = image.size
        self.width = width
        self.frames.append((data, rows, shift, seam))
        self.bytes += used
        self.height += shift

    def undo(self):
        if len(self.frames) > 1:
            data, rows, shift, _ = self.frames.pop()
            self.height -= shift
            self.bytes -= len(data) + rows.nbytes

    def render(self):
        out = Image.new("RGB", (self.width, self.height))
        y = 0
        for data, _, shift, seam in self.frames:
            y += shift
            with Image.open(io.BytesIO(data)) as image:
                out.paste(image.crop((0, seam, image.width, image.height)),
                          (0, y - image.height + seam))
        return out


def capture(geometry):
    try:
        data = subprocess.check_output(["grim", "-g", geometry, "-t", "ppm", "-"],
                                       timeout=6, stderr=subprocess.DEVNULL)
        with Image.open(io.BytesIO(data)) as image:
            return image.convert("RGB")
    except (OSError, subprocess.SubprocessError, ValueError):
        raise Retry("Couldn't capture the area. Try again.") from None


def save(stack):
    folder = Path(os.getenv("XDG_SCREENSHOTS_DIR") or Path.home() / "Pictures/Screenshots")
    folder.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    dest = folder / f"Scroll_{stamp}.png"
    with tempfile.NamedTemporaryFile(dir=folder, prefix=".scroll-", delete=False) as tmp:
        try:
            stack.render().save(tmp, "PNG", compress_level=3)
            tmp.flush()
            os.replace(tmp.name, dest)
        finally:
            Path(tmp.name).unlink(missing_ok=True)
    try:
        with dest.open("rb") as source:
            subprocess.run(["wl-copy", "--type", "image/png"], stdin=source,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                           timeout=6, check=True)
        copied = True
    except (OSError, subprocess.SubprocessError):
        copied = False
    return {"path": str(dest), "copied": copied}


def run(geometry):
    if not re.fullmatch(r"-?\d+,-?\d+ \d+x\d+", geometry):
        raise ValueError("Invalid area")
    stack = Stack()
    while True:
        try:
            if not stack.frames:
                command = "add"
            else:
                if not select.select([sys.stdin], [], [], 300)[0]:
                    return
                command = sys.stdin.readline().strip()
            if command == "add":
                stack.add(capture(geometry))
            elif command == "undo":
                stack.undo()
            elif command == "finish" and stack.frames:
                try:
                    result = save(stack)
                except OSError:
                    raise Retry("Save failed. Check the screenshots folder.") from None
                print(json.dumps(result), flush=True)
                return
            else:
                return
            error = ""
        except Retry as exc:
            error = str(exc)
        print(json.dumps({"count": len(stack.frames), "height": stack.height, "error": error}), flush=True)
        if not stack.frames:
            return


if __name__ == "__main__":
    run(sys.argv[1])
