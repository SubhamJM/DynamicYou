"""Persist one validated Studio configuration. Never overwrite personal overrides."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
FILE = ROOT / "selected.conf"
DEFAULTS = dict(size=0, padding=10, opacity=100, cursor="beam", trail=False, tabs="bottom", greeting="compact", alerts=False)
RULES = dict(size=[0, *range(9, 23)], padding=range(0, 25), opacity=range(65, 101),
             cursor=("beam", "block", "underline"), trail=(True, False),
             tabs=("top", "bottom"), greeting=("off", "compact", "full"), alerts=(True, False))


def render(values):
    if not isinstance(values, dict) or values.keys() != DEFAULTS.keys() or any(
        type(values[key]) is not type(DEFAULTS[key]) or values[key] not in rule
        for key, rule in RULES.items()
    ):
        raise ValueError("Invalid terminal settings")
    lines = ["# Studio " + json.dumps(values, separators=(",", ":")),
             "globinclude ../../active-theme/kitty-colors.conf",
             f"window_padding_width {values['padding']}",
             f"background_opacity {values['opacity']/100:.2f}",
             "background_blur " + ("18" if values["opacity"] < 100 else "0"),
             "cursor_shape " + values["cursor"], "cursor_trail " + ("2" if values["trail"] else "0"),
             "tab_bar_style separator", "tab_bar_edge " + values["tabs"],
             "env DY_GREETING=" + values["greeting"]]
    if values["alerts"]:
        lines.append('notify_on_cmd_finish unfocused 15 command notify-send "Terminal" "Job finished with exit code %s"')
    if values["size"]:
        lines.append(f"font_size {values['size']}")
    return "\n".join(lines) + "\n"


def save(values):
    content = render(values)
    with tempfile.NamedTemporaryFile("w", dir=ROOT, delete=False) as temp:
        temp.write(content)
    os.replace(temp.name, FILE)
    if os.getenv("QT_QPA_PLATFORM") == "offscreen":
        return
    for sock in Path("/tmp").glob("mykitty-*"):
        try:
            if sock.is_symlink() or not sock.is_socket() or sock.stat().st_uid != os.getuid():
                continue
            subprocess.run(["kitty", "@", "--to", "unix:" + str(sock), "load-config",
                            ROOT.parent / "kitty.conf"], timeout=2, capture_output=True)
        except (OSError, subprocess.TimeoutExpired):
            pass


def main():
    raw = FILE.read_text()
    values = json.loads(raw.splitlines()[0].removeprefix("# Studio "))
    # Read the original Studio file without changing it until Apply is pressed.
    legacy = isinstance(values, dict) and "alerts" not in values
    if legacy:
        values["alerts"] = False
    expected = render(values)
    if legacy:
        expected = expected.replace(',"alerts":false}', '}')
    if FILE.is_symlink() or expected != raw:
        raise ValueError("Custom terminal configuration detected")
    if len(sys.argv) == 2:
        values = json.loads(sys.argv[1])
        save(values)
    font = (ROOT.parent / "font.conf").read_text() if (ROOT.parent / "font.conf").is_file() else ""
    size = re.search(r"(?m)^font_size\s+([\d.]+)", font)
    print(json.dumps(dict(values=values, defaults=DEFAULTS, fontSize=float(size[1]) if size else 13)))


if __name__ == "__main__":
    main()
