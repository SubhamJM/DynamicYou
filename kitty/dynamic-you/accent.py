"""Kitty geninclude. Refresh Studio's indexed colors on each palette reload."""
import json
from pathlib import Path
import re


def main():
    source = Path(__file__).resolve().parents[2] / "active-theme/material.json"
    try:
        palette = json.loads(source.read_text())
    except (OSError, ValueError):
        return
    if not isinstance(palette, dict):
        return
    # Keep the standard ANSI colors (including Git's success green) intact.
    for slot, role in ((153, "primary"), (146, "secondary")):
        color = palette.get(role)
        if isinstance(color, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", color):
            print(f"color{slot} {color}")


if __name__ == "__main__":
    main()
