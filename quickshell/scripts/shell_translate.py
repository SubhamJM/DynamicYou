"""Bridge Wayland selections and Google Translate to the shell UI."""
import json
import os
import re
import signal
import subprocess
import sys
from urllib.parse import urlencode

try:
    import requests
except ImportError:
    requests = None

MAX_CHARS = 12000
CHUNK_CHARS = 2500
GOOGLE_TRANSLATE = "https://translate.googleapis.com/translate_a/single"
DISCORD_TOOLBAR = re.compile(
    r"(?:^[ \t]*:[\w+-]+:[ \t]*\r?\n[ \t]*Click to react[ \t]*\r?\n)+"
    r"[ \t]*Add Reaction[ \t]*\r?\n[ \t]*Reply[ \t]*\r?\n[ \t]*Forward[ \t]*\r?$",
    re.MULTILINE,
)


def emit(value):
    print(json.dumps(value, ensure_ascii=False), flush=True)


def selection():
    if os.environ.get("CLIPBOARD_STATE", "data") != "data":
        emit({"text": ""})
        return
    text = sys.stdin.read(MAX_CHARS + 1)
    if len(text) > MAX_CHARS:
        emit({"tooLong": True})
    else:
        # Discord can put its message toolbar into the Wayland text selection.
        emit({"text": DISCORD_TOOLBAR.sub("", text).strip()})


def chunks(text):
    """Prefer paragraph or word boundaries while keeping every input character."""
    while len(text) > CHUNK_CHARS:
        end = text.rfind("\n", CHUNK_CHARS // 2, CHUNK_CHARS)
        if end < 0:
            end = text.rfind(" ", CHUNK_CHARS // 2, CHUNK_CHARS)
        end = end + 1 if end >= 0 else CHUNK_CHARS
        content = text[:end].rstrip()
        yield content, text[len(content):end]
        text = text[end:]
    yield text, ""


def parse_google_payload(body):
    try:
        data = json.loads(body)
        segments = data[0]
        translated = "".join(part[0] for part in segments if part and isinstance(part[0], str))
        detected = data[2] if len(data) > 2 and isinstance(data[2], str) else ""
    except (IndexError, TypeError, KeyError, json.JSONDecodeError):
        translated = ""
        detected = ""
    if not translated:
        raise ValueError("Google Translate returned no translation.")
    return translated, detected


def request_translation_requests(session, url, text):
    try:
        resp = session.post(url, data={"q": text}, timeout=(3, 7))
    except requests.Timeout as exc:
        raise ValueError("Google Translate took too long. Try again.") from exc
    except requests.RequestException as exc:
        raise ValueError("Google Translate is unavailable. Try again in a moment.") from exc
    if resp.status_code == 429:
        raise ValueError("Google Translate is busy. Try again in a moment.")
    if resp.status_code != 200:
        raise ValueError("Google Translate is unavailable. Try again in a moment.")
    return parse_google_payload(resp.text)


def request_translation_curl(url, text):
    # curl reads the POST body from stdin, keeping selected text out of argv.
    process = subprocess.Popen(
        ["curl", "--disable", "--silent", "--show-error", "--proto", "=https",
         "--connect-timeout", "3", "--max-time", "7", "--write-out", "\n%{http_code}",
         "--data-urlencode", "q@-", url],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        encoding="utf-8",
    )
    try:
        output, _ = process.communicate(text)
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
    body, _, status = output.rpartition("\n")
    if status == "429":
        raise ValueError("Google Translate is busy. Try again in a moment.")
    if process.returncode == 28:
        raise ValueError("Google Translate took too long. Try again.")
    if process.returncode or status != "200":
        raise ValueError("Google Translate is unavailable. Try again in a moment.")
    return parse_google_payload(body)


def translate(source, target, text=None):
    text = (sys.stdin.read(MAX_CHARS + 1) if text is None else text).strip()
    if not text or len(text) > MAX_CHARS:
        return {"error": "Enter between 1 and 12,000 characters."}

    params = urlencode([("client", "gtx"), ("ie", "UTF-8"), ("oe", "UTF-8"),
                        ("dt", "t"), ("sl", source), ("tl", target), ("hl", "en")])
    url = f"{GOOGLE_TRANSLATE}?{params}"
    try:
        pieces = []
        detected = ""
        if requests is not None:
            with requests.Session() as session:
                for piece, separator in chunks(text):
                    if piece:
                        translated, piece_lang = request_translation_requests(session, url, piece)
                        if not detected and piece_lang:
                            detected = piece_lang
                        pieces.append(translated)
                    if separator:
                        pieces.append(separator)
        else:
            for piece, separator in chunks(text):
                if piece:
                    translated, piece_lang = request_translation_curl(url, piece)
                    if not detected and piece_lang:
                        detected = piece_lang
                    pieces.append(translated)
                if separator:
                    pieces.append(separator)
        result = {"text": "".join(pieces)}
        if detected:
            result["detectedSource"] = detected
        return result
    except ValueError as error:
        return {"error": str(error)}
    except OSError:
        return {"error": "Could not start curl for Google Translate."}


def stop_on_signal(_signum, _frame):
    raise SystemExit(1)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "selection":
        selection()
    else:
        signal.signal(signal.SIGTERM, stop_on_signal)
        emit(translate(*sys.argv[2:]))
