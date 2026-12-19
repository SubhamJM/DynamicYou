"""Shared picker previews and desktop palette generation."""
import json
import os
import re
import sys
from pathlib import Path



CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "dynamic-you/shades"
# Bundle Matugen dry runs so changing a palette never needs a process per swatch.
SCHEMES = json.loads(Path(__file__).with_name("theme_schemes.json").read_text())
LEGACY = {"Soft": "neutral", "Mist": "tonal-spot", "Vivid": "vibrant",
          "Deep": "Original", "Shift": "fruit-salad"}


def saved(name):
    try:
        choice = (STATE / name).read_text().strip()
    except OSError:
        return "Original"
    choice = LEGACY.get(choice, choice)
    return choice if any(choice in group for group in SCHEMES.values()) else "Original"


def shades(name, base):
    yield "Original", base
    for label, roles in SCHEMES.get(base["accent"], {}).items():
        colors = dict(base, scheme_id=label, material_roles=roles, accent=roles["primary"],
                      secondary_accent=roles["secondary"], tertiary_accent=roles["tertiary"],
                      bg=roles["surface"], bar_surface=roles["surface"],
                      card_bg=roles["surface_container"], hover_bg=roles["surface_container_highest"],
                      border=roles["outline_variant"], border_hover=roles["primary"],
                      text_primary=roles["on_surface"], text_secondary=roles["on_surface_variant"])
        yield label, colors


def prepare(name, choice, *, config=CONFIG, output=None):
    if Path(name).name != name or name in ("", ".", ".."):
        raise ValueError("Invalid preset")
    source = config / "themes" / name
    base = json.loads((source / "quickshell-colors.json").read_text())
    choice = choice or saved(name)
    options = dict(shades(name, base))
    if choice not in options:
        choice = "Original"
    colors = options[choice]
    target = source
    if choice != "Original":
        target = output or config / "active-theme/shades" / name / choice
        target.mkdir(parents=True, exist_ok=True)
        (target / "quickshell-colors.json").write_text(json.dumps(colors, indent=2) + "\n")
        # Keep ANSI syntax and warning colors distinct. Map only shared desktop roles.
        gtk = (source / "gtk-colors.css").read_text()
        mapping = {}
        for token, role in (("accent_color", "accent"), ("window_bg_color", "bg"),
                            ("view_bg_color", "card_bg"), ("card_border_color", "border")):
            match = re.search(r"@define-color\s+" + token + r"\s+#([\da-fA-F]{6})", gtk)
            if match:
                mapping[match[1].lower()] = colors[role][1:]
        for file in ("gtk-colors.css", "kitty-colors.conf", "starship-colors.toml",
                     "hyprland-colors.conf", "hypr-colors.lua"):
            text = (source / file).read_text()
            text = re.sub(r"[\da-fA-F]{6}", lambda m: mapping.get(m[0].lower(), m[0]), text)
            if file == "hypr-colors.lua":
                text = re.sub(r'colors = \{[^}]+\}', 'colors = { "rgba(%sff)", "rgba(%sff)" }' %
                              (colors["accent"][1:], colors["secondary_accent"][1:]), text)
            (target / file).write_text(text)
    if output is not None:
        return target
    STATE.mkdir(parents=True, exist_ok=True)
    (STATE / name).write_text(choice + "\n")
    return target


if __name__ == "__main__":
    print(prepare(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""))
