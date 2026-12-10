#!/usr/bin/env python3
"""Generate a Dynamic You themed fastfetch config from the active theme palette."""
import json
import sys
from pathlib import Path

# Kirito (Sword Art Online) braille portrait, gradient-colored from the theme.
LOGO = [
    "\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2880\u2840\u2800\u2800\u2800\u2800\u2800\u2800\u2820\u2816\u281B\u2809\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u28C0\u2840\u2800\u2809\u2809\u2809\u281B\u2833\u2804\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2880\u2854\u2861\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u283A\u283B\u28E6\u2800\u2800\u2800\u2800\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u2800\u28E0\u285F\u281B\u2801\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2818\u28CC\u28A3\u2844\u2800\u2800\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u28A0\u285F\u28FF\u2800\u2840\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u28C4\u28B9\u2840\u2800\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u28FF\u28FF\u284F\u2818\u2801\u2800\u2800\u2844\u2800\u2800\u28F0\u2802\u2800\u2800\u28E0\u28A4\u2801\u2800\u28B2\u2800\u2800\u2800\u2800\u2844\u2880\u2844\u2800\u28B0\u2876\u28C6\u28F4\u28F4\u28F7\u2840\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u28A0\u28FF\u28FF\u28C7\u28C0\u28E0\u2800\u28F8\u2841\u2800\u28B0\u28FF\u2800\u28E0\u281E\u2801\u28B8\u2840\u2800\u28B8\u2844\u28A2\u2800\u28B0\u2847\u28FC\u28E7\u2800\u28B8\u2867\u284F\u2818\u28FF\u28FF\u28B7\u28C4\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u28B8\u28FF\u28FF\u28FF\u28FF\u28FF\u28FE\u28FF\u28EF\u28E6\u28FE\u28FF\u281E\u2823\u28C4\u2800\u28B8\u28FF\u28C4\u28F8\u28F7\u28E0\u2840\u28F8\u28C7\u2847\u2819\u28EF\u28FC\u28FF\u28E6\u28FC\u28FF\u28FF\u2847\u2819\u2802\u2800",
    "\u2800\u2800\u2800\u2800\u287C\u28FF\u28FF\u28FF\u28FF\u28FF\u28FF\u28FF\u28FF\u28FF\u287F\u280B\u2800\u2800\u2800\u2811\u28BE\u285F\u28BF\u28FF\u28FF\u28FF\u28F7\u28FF\u287F\u2801\u2800\u2839\u28FF\u28FF\u28FF\u28FF\u28FF\u28FF\u2847\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2803\u28FF\u28FF\u28FF\u287F\u28BF\u28FF\u28FF\u28FF\u28FF\u2800\u2880\u28E4\u28E4\u28E4\u28F4\u28FA\u285F\u28BF\u28FF\u28FF\u28FF\u28FF\u28FF\u2801\u28C0\u2864\u2816\u28BB\u28FF\u28FF\u28FF\u28FF\u285F\u28E7\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u28BF\u284F\u28FF\u28B7\u28FC\u28FF\u285F\u28B8\u28FF\u2800\u2800\u2800\u2800\u2800\u2808\u2809\u2801\u2838\u28FF\u28FF\u28FF\u287F\u28A8\u28DB\u28CB\u28C0\u2800\u28B8\u28FF\u28FF\u28FF\u28FF\u2847\u2808\u2806\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u2898\u28C7\u28ED\u2801\u2818\u28FF\u28B0\u2802\u28BB\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2819\u280B\u28BB\u28C7\u2808\u2800\u2800\u2809\u281B\u28FE\u28FF\u28FF\u28FF\u287F\u28C7\u2800\u2800\u2800\u2800",
    "\u2800\u2800\u2800\u2800\u2800\u2810\u28FF\u28DD\u2886\u28D8\u28E4\u2808\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u28D7\u2847\u2800\u2800\u2800\u28B8\u28FB\u28FF\u28FF\u28FF\u2800\u28BF\u2800\u2800\u2800\u2800",
    "\u2842\u2800\u2800\u2800\u2800\u2800\u2808\u287F\u28F7\u28E4\u2848\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2838\u2837\u2803\u2800\u2800\u2800\u28A0\u28FF\u283B\u2801\u287F\u2800\u2800\u2800\u2800\u2800\u2800",
    "\u2847\u2800\u2800\u2800\u2800\u2800\u2801\u2800\u28BF\u28FF\u28FF\u2859\u2886\u2800\u2800\u2800\u2800\u2820\u2874\u2812\u2812\u2824\u2824\u2884\u2840\u2800\u2800\u2800\u2800\u2800\u2800\u28FF\u285F\u2800\u2800\u2801\u2800\u2800\u2800\u2800\u28E0\u2800",
    "\u2847\u2800\u2800\u2800\u2800\u2880\u2840\u2800\u2898\u28FF\u28FF\u28C7\u2808\u28A6\u2840\u2800\u2800\u2800\u283B\u2884\u2840\u2800\u2800\u2800\u2808\u2899\u2806\u2800\u2800\u2800\u28F0\u28FF\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u28FF\u2840",
    "\u28FF\u2800\u2800\u2800\u2800\u28B8\u28E7\u2880\u28FE\u28FF\u284F\u283B\u2800\u2800\u2819\u28A6\u2840\u2800\u2800\u2800\u2808\u2811\u2812\u2812\u2812\u280B\u2800\u2800\u28E0\u281E\u2801\u28FF\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u28A0\u28FF\u2847",
    "\u28FF\u2800\u2800\u2800\u2800\u28FC\u28FF\u28FC\u28FF\u28FF\u28FF\u28E6\u28C0\u2840\u2800\u2800\u2819\u2832\u28C4\u2800\u2800\u2800\u2800\u2800\u2800\u28E0\u2814\u280B\u2801\u2800\u2880\u28FF\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u28B8\u28FF\u28F7",
    "\u28FF\u2846\u2800\u2800\u2880\u287F\u28BF\u28FF\u28FF\u28FF\u28FF\u28FF\u289F\u281B\u2852\u28E4\u2840\u2800\u2800\u2819\u2822\u2824\u2864\u28F6\u28FE\u28FF\u2857\u28F2\u28E4\u2840\u28B8\u28FF\u2847\u2800\u2800\u2800\u2800\u2800\u2800\u28FF\u28FF\u28FF",
    "\u281F\u280B\u2801\u2800\u2800\u2800\u2800\u28FF\u28FF\u28FF\u28FF\u281F\u2881\u289C\u28FC\u28FE\u2847\u2800\u2800\u2800\u2800\u2800\u28B8\u28FF\u28FF\u287B\u2860\u28FF\u28BF\u2847\u28FA\u28FF\u28C7\u2800\u2800\u2800\u2800\u2800\u28A0\u28FF\u28FF\u28FF",
    "\u2800\u2800\u2800\u2800\u2800\u2800\u2800\u2839\u28FF\u28FF\u285F\u2800\u28DC\u28FC\u2807\u287F\u285F\u2826\u28C4\u2840\u2860\u2896\u28FF\u28FF\u287F\u28A1\u28FF\u280F\u28B8\u28C7\u28FF\u28FF\u28FF\u2880\u28C0\u28C0\u2840\u2880\u28F8\u28FF\u28FF\u28FF",
]


def hex_to_rgb(value: str):
    h = (value or "").strip().lstrip("#")
    if len(h) != 6:
        return (255, 255, 255)
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def seq(rgb, bold=False):
    r, g, b = rgb
    return f"\x1b[{'1;' if bold else ''}38;2;{r};{g};{b}m"


def interp(stops, pos):
    if pos <= 0:
        return stops[0]
    if pos >= 1:
        return stops[-1]
    span = 1 / (len(stops) - 1)
    idx = min(int(pos / span), len(stops) - 2)
    local = (pos - idx * span) / span
    a, b = stops[idx], stops[idx + 1]
    return tuple(round(a[i] + (b[i] - a[i]) * local) for i in range(3))


def build_logo(stops):
    lines = []
    n = len(LOGO)
    for i, line in enumerate(LOGO):
        rgb = interp(stops, i / max(n - 1, 1))
        lines.append(seq(rgb) + line + "\x1b[0m")
    return "\n".join(lines)


def build_config(colors: dict, theme_name: str) -> str:
    accent = hex_to_rgb(colors.get("accent", "#96afc2"))
    secondary = hex_to_rgb(colors.get("secondary_accent", "#a3b0bd"))
    tertiary = hex_to_rgb(colors.get("tertiary_accent", "#a0acbf"))
    border = hex_to_rgb(colors.get("border", "#465665"))
    fg = hex_to_rgb(colors.get("text_primary", "#dbe3ea"))
    sub = hex_to_rgb(colors.get("text_secondary", "#aab9c9"))

    def col(rgb):
        return f"{{#38;2;{rgb[0]};{rgb[1]};{rgb[2]}}}"

    def key(icon: str, icon_rgb, label: str) -> str:
        return f"{col(icon_rgb)}{icon}  {col(sub)}{label}"

    def divider(label: str) -> str:
        head = f"  \u2500\u2500 {col(sub)}{label} "
        tail = "\u2500" * max(3, 30 - len(label))
        return f"{col(border)}{head}{col(border)}{tail}"

    title_fmt = (
        f"{col(accent)}{{user-name}}"
        f"{col(border)}@{col(fg)}{{host-name}}"
    )
    config = {
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
        "logo": {
            "type": "data-raw",
            "source": build_logo([accent, secondary, tertiary]),
            "padding": {"top": 1, "left": 3, "right": 5},
            "printRemaining": True,
        },
        "display": {
            "separator": "  ",
            "brightColor": False,
            "key": {"width": 12},
            "size": {"ndigits": 1},
            "color": {
                "keys": f"38;2;{sub[0]};{sub[1]};{sub[2]}",
                "title": f"38;2;{fg[0]};{fg[1]};{fg[2]}",
                "separator": f"38;2;{border[0]};{border[1]};{border[2]}",
                "output": f"38;2;{fg[0]};{fg[1]};{fg[2]}",
            },
        },
        "modules": [
            {"type": "title", "key": " ", "format": title_fmt},
            {"type": "custom", "format": divider("system")},
            {"type": "os", "key": key("\U000f08c7", accent, "os"), "format": "{name}"},
            {"type": "kernel", "key": key("\uf013", secondary, "kernel"), "format": "{release}"},
            {"type": "wm", "key": key("\uf488", tertiary, "wm"), "format": "{pretty-name}"},
            {"type": "shell", "key": key("\uf489", accent, "shell"), "format": "{pretty-name}"},
            {"type": "terminal", "key": key("\ue795", secondary, "term"), "format": "{pretty-name}"},
            {"type": "packages", "key": key("\U000f03d6", tertiary, "pkgs"), "format": "{all}"},
            {
                "type": "uptime",
                "key": key("\U000f0150", accent, "uptime"),
                "format": "{?days}{days}d {?}{hours}h {minutes}m",
            },
            {"type": "custom", "format": divider("hardware")},
            {"type": "host", "key": key("\U000f0322", secondary, "host"), "format": "{name}"},
            {"type": "cpu", "key": key("\uf4bc", tertiary, "cpu"), "format": "{name}"},
            {
                "type": "gpu",
                "key": key("\U000f0fb2", accent, "gpu"),
                "format": "{name}",
                "hideType": "integrated",
            },
            {
                "type": "display",
                "key": key("\U000f0379", secondary, "display"),
                "format": "{width}x{height} @ {refresh-rate} Hz",
            },
            {
                "type": "memory",
                "key": key("\U000f035b", tertiary, "memory"),
                "format": "{used} / {total}",
            },
            {
                "type": "disk",
                "key": key("\uf0a0", accent, "disk"),
                "format": "{size-used} / {size-total}",
                "folders": "/",
            },
            {
                "type": "battery",
                "key": key("\uf242", secondary, "power"),
                "format": "{capacity} \u2022 {status}",
            },
            {"type": "custom", "format": divider("palette")},
            {"type": "colors", "symbol": "circle"},
        ],
    }
    return json.dumps(config, indent=2, ensure_ascii=False) + "\n"


def main() -> int:
    if len(sys.argv) < 3:
        print(
            "usage: fastfetch_theme.py <quickshell-colors.json> <output.jsonc> [theme-name]",
            file=sys.stderr,
        )
        return 2

    colors_path, output_path = map(Path, sys.argv[1:3])
    theme_name = sys.argv[3] if len(sys.argv) > 3 else colors_path.parent.name

    colors = json.loads(colors_path.read_text())
    rendered = build_config(colors, theme_name)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    tmp = output_path.with_name(output_path.name + ".tmp")
    tmp.write_text(rendered)
    tmp.replace(output_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
