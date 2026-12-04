"""Read text from a Wayland image selection or a clipboard image."""
import io
import json
import os
import re
import shutil
import subprocess
import sys
import venv
from pathlib import Path

from PIL import Image, ImageOps

LANGUAGE_NAMES = {
    "ara": "Arabic", "ben": "Bengali", "chi_sim": "Chinese (Simplified)",
    "chi_tra": "Chinese (Traditional)", "deu": "German", "eng": "English",
    "fra": "French", "hin": "Hindi", "ita": "Italian", "jpn": "Japanese",
    "kan": "Kannada", "kor": "Korean", "mal": "Malayalam", "mar": "Marathi",
    "nld": "Dutch", "pan": "Punjabi", "por": "Portuguese", "rus": "Russian",
    "spa": "Spanish", "tam": "Tamil", "tel": "Telugu", "tur": "Turkish",
    "ukr": "Ukrainian", "urd": "Urdu", "vie": "Vietnamese",
    "chi_sim_vert": "Chinese (Simplified, vertical)", "chi_tra_vert": "Chinese (Traditional, vertical)",
    "jpn_vert": "Japanese (vertical)", "afr": "Afrikaans",
}

RAPID_LANGUAGES = {
    "afr", "chi_sim", "chi_tra", "deu", "eng", "fra", "ita",
    "jpn", "nld", "por", "spa", "tur", "vie",
}


def rapid_environment():
    data_home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    return data_home / "dynamic-you/ocr-venv"


def check_rapid():
    from importlib.metadata import version
    from rapidocr import __file__ as rapid_file
    import onnxruntime

    models = Path(rapid_file).parent / "models"
    if version("rapidocr") != "3.10.0" or onnxruntime.__version__ != "1.32.0":
        raise RuntimeError("RapidOCR runtime version does not match this shell.")
    if not all((models / name).is_file() for name in ("PP-OCRv6_det_small.onnx", "PP-OCRv6_rec_small.onnx")):
        raise RuntimeError("RapidOCR model files are missing.")


def setup_rapid():
    environment = rapid_environment()
    python = environment / "bin/python"
    if not python.is_file():
        venv.EnvBuilder(with_pip=True).create(environment)
    subprocess.run(
        [python, "-m", "pip", "install", "--disable-pip-version-check", "--only-binary=:all:",
         "rapidocr==3.10.0", "onnxruntime==1.32.0"],
        check=True,
    )


def languages():
    result = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True, timeout=5, check=True)
    return sorted(
        ({"code": code, "name": LANGUAGE_NAMES.get(code, code)}
         for code in result.stdout.splitlines()[1:] if code.strip() and code not in {"osd", "equ"}),
        key=lambda language: language["name"],
    )


def normalize(data):
    with Image.open(io.BytesIO(data)) as source:
        if source.width * source.height > 32_000_000:
            raise ValueError("Image exceeds the OCR size limit.")
        image = ImageOps.exif_transpose(source).convert("RGBA")
        background = Image.new("RGBA", image.size, "white")
        background.alpha_composite(image)
        return background.convert("RGB")


def png_bytes(image):
    output = io.BytesIO()
    image.save(output, format="PNG")
    return output.getvalue()


def recognize_rapid(image):
    from rapidocr import RapidOCR, __file__ as rapid_file

    models = Path(rapid_file).parent / "models"
    detector = models / "PP-OCRv6_det_small.onnx"
    recognizer = models / "PP-OCRv6_rec_small.onnx"
    if not detector.is_file() or not recognizer.is_file():
        return {"text": ""}
    engine = RapidOCR(params={
        "EngineConfig.onnxruntime.intra_op_num_threads": 2,
        "EngineConfig.onnxruntime.inter_op_num_threads": 1,
        "Det.model_path": str(detector),
        "Rec.model_path": str(recognizer),
        "Det.limit_type": "max",
        "Det.limit_side_len": 1280,
        "Det.box_thresh": 0.60,
        "Global.text_score": 0.70,
        "Global.log_level": "error",
    })
    result = engine(image, use_cls=False)
    return {"text": clean_text("\n".join(result.txts or ()))}


def try_rapid(image, language):
    python = rapid_environment() / "bin/python"
    if language not in RAPID_LANGUAGES or not python.is_file():
        return ""
    try:
        result = subprocess.run(
            [python, Path(__file__).resolve(), "rapid-worker"], input=png_bytes(image),
            capture_output=True, timeout=8, check=True,
        )
        return json.loads(result.stdout).get("text", "")
    except (OSError, subprocess.SubprocessError, ValueError):
        return ""


def is_repeated_fragments(line):
    tokens = line.split()
    fragments = [token for token in tokens if re.fullmatch(r"(?:[A-Z]{1,2}|[.\-–—]+)", token)]
    return (len(tokens) >= 18 and len(fragments) / len(tokens) >= 0.9
            and len(set(fragments)) <= len(fragments) // 3)

def clean_text(text):
    lines = [line for line in text.strip().splitlines() if not is_repeated_fragments(line)]
    # Borders can be recognized as long strings of symbols, sometimes with one
    # stray letter. Trim these only at the end of the OCR result.
    while lines:
        chars = [char for char in lines[-1] if not char.isspace()]
        other = [char for char in chars if char not in "-‐‑‒–—―_~=|[]'\".`"]
        if chars and (len(chars) - len(other) < 12
                      or (other and (len(other) != 1 or not other[0].isalpha()))):
            break
        lines.pop()
    return "\n".join(lines).strip()


def extract(mode, language, geometry=""):
    capture = ["grim", "-g", geometry, "-"] if mode == "region" else ["wl-paste", "--type", "image", "--no-newline"]
    try:
        image = subprocess.run(capture, capture_output=True, timeout=8, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        message = "Could not capture the screen region." if mode == "region" else "Copy an image to the clipboard first."
        return {"error": message}

    try:
        image = normalize(image)
    except (OSError, ValueError, Image.DecompressionBombError):
        return {"error": "Could not read that image. Try a smaller screen region or a PNG."}

    text = try_rapid(image, language)
    if text:
        return {"text": text}

    image = image.convert("L")
    if image.width <= 1800 and image.height <= 1400:
        image = image.resize((image.width * 2, image.height * 2), Image.Resampling.LANCZOS)
    image = png_bytes(image)

    for segmentation in (("11",) if mode == "region" else ("3", "11")):
        result = subprocess.run(
            ["tesseract", "stdin", "stdout", "-l", language, "--psm", segmentation, "quiet"],
            input=image, capture_output=True, timeout=20,
        )
        if result.returncode != 0:
            return {"error": "Text recognition failed. Check the selected language pack."}
        text = clean_text(result.stdout.decode("utf-8", errors="replace"))
        if text:
            return {"text": text}
    return {"error": "No text found. Try a clearer or tighter crop."}


def main():
    if not shutil.which("tesseract"):
        return {"error": "Install Tesseract and a language pack to extract text."}
    try:
        if sys.argv[1] == "languages":
            return {"languages": languages()}
        return extract(*sys.argv[1:])
    except subprocess.TimeoutExpired:
        return {"error": "Text recognition took too long. Try a smaller image."}
    except (OSError, subprocess.SubprocessError):
        return {"error": "Could not start text recognition."}


if __name__ == "__main__":
    if sys.argv[1] == "setup-rapid":
        setup_rapid()
    elif sys.argv[1] == "check-rapid":
        check_rapid()
    elif sys.argv[1] == "rapid-worker":
        print(json.dumps(recognize_rapid(sys.stdin.buffer.read()), ensure_ascii=False))
    else:
        print(json.dumps(main(), ensure_ascii=False))
