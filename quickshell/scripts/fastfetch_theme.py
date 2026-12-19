#!/usr/bin/env python3
"""Generate a consistent Fastfetch layout across Dynamic You presets."""
import json
import sys
from pathlib import Path

# Kirito (Sword Art Online) braille portrait, shaded from the active preset.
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


def seq(rgb):
    r, g, b = rgb
    return f"\x1b[38;2;{r};{g};{b}m"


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


def build_config(colors: dict) -> str:
    def rgb(name):
        return tuple(bytes.fromhex(colors[name].lstrip("#")))

    def ink(color):
        return "38;2;%d;%d;%d" % color

    accent = rgb("accent")
    muted = rgb("text_secondary")
    gradient = [
        interp([accent, rgb("text_primary")], 0.68),
        accent,
        interp([accent, rgb("border")], 0.38),
        interp([rgb("secondary_accent"), rgb("bg")], 0.48),
    ]

    def key(icon, label):
        return f"{{#{ink(accent)}}}{icon}  {{#{ink(muted)}}}{label}"

    config = {
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
        "logo": {
            "type": "data-raw",
            "source": build_logo(gradient),
            "padding": {"top": 1, "left": 1, "right": 3},
            "printRemaining": True,
        },
        "display": {
            "separator": "  ",
            "brightColor": False,
            "key": {"width": 11},
            "size": {"ndigits": 1},
            "color": {
                "keys": ink(muted),
                "title": ink(accent),
                "separator": ink(muted),
            },
        },
        "modules": [
            "break",
            {"type": "title", "key": " ", "format": f"{{#{ink(accent)}}}✦  {{user-name}}{{#{ink(muted)}}} @ {{host-name}}"},
            "break",
            {"type": "os", "key": key("󰣇", "os"), "format": "{name}"},
            {"type": "kernel", "key": key("", "kernel"), "format": "{release}"},
            {"type": "wm", "key": key("", "wm"), "format": "{pretty-name}"},
            {"type": "shell", "key": key("", "shell"), "format": "{pretty-name}"},
            {"type": "terminal", "key": key("", "term"), "format": "{pretty-name}"},
            {"type": "packages", "key": key("󰏖", "pkgs"), "format": "{all}"},
            {
                "type": "uptime",
                "key": key("󰅐", "uptime"),
                "format": "{?days}{days}d {?}{?hours}{hours}h {?}{minutes}m",
            },
            "break",
            {"type": "host", "key": key("󰌢", "host"), "format": "{?family}{family}{?}{/family}{name}{/}"},
            {"type": "cpu", "key": key("", "cpu"), "format": "{name}"},
            {
                "type": "gpu",
                "key": key("󰾲", "gpu"),
                "format": "{name}",
                "hideType": "integrated",
            },
            {
                "type": "display",
                "key": key("󰍹", "display"),
                "format": "{width}x{height} @ {refresh-rate} Hz",
            },
            {
                "type": "memory",
                "key": key("󰍛", "memory"),
                "format": "{used} / {total}",
            },
            {
                "type": "disk",
                "key": key("", "disk"),
                "format": "{size-used} / {size-total}",
                "folders": "/",
            },
            {
                "type": "battery",
                "key": key("", "power"),
                "format": "{capacity} \u2022 {status}",
            },
            "break",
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

    output_path = Path(sys.argv[2])
    rendered = build_config(json.loads(Path(sys.argv[1]).read_text()))

    output_path.parent.mkdir(parents=True, exist_ok=True)
    tmp = output_path.with_name(output_path.name + ".tmp")
    tmp.write_text(rendered)
    tmp.replace(output_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
