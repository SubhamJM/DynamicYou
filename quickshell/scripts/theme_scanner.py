#!/usr/bin/env python3
import os
import colorsys
import json
from theme_palette import palette as material_palette
from theme_shades import CONFIG, saved, shades

def ordered_tones(variants):
    if not variants:
        return []
    def hsv(entry):
        return colorsys.rgb_to_hsv(*(v / 255 for v in bytes.fromhex(entry["trio"][0][1:])))
    anchor = hsv(variants[0])[0]

    def order(entry):
        hue, saturation, value = hsv(entry)
        distance = abs((hue - anchor + .5) % 1 - .5)
        if saturation < .16:
            return (0, saturation, -value)
        if distance < .08:
            return (1, saturation, -value)
        return (2, distance, saturation)
    return sorted(variants, key=order)


def scan_themes():
    theme_dir = str(CONFIG / "themes")
    if not os.path.exists(theme_dir):
        print(json.dumps([]))
        return

    themes = sorted(os.listdir(theme_dir))
    result = []

    for t in themes:
        p = os.path.join(theme_dir, t)
        if not os.path.isdir(p):
            continue

        bg = "#181825"
        accent = "#89b4fa"
        text = "#cdd6f4"
        palette = ["#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5"]
        shell_palette = []
        variants = []

        # 1. Parse JSON color configs
        json_candidates = [
            os.path.join(p, "quickshell-colors.json"),
            os.path.join(p, "colors.json"),
            os.path.join(p, "theme.json"),
            os.path.join(p, "palette.json")
        ]

        found_json = False
        for jc in json_candidates:
            if os.path.exists(jc):
                try:
                    with open(jc, "r", encoding="utf-8") as f:
                        d = json.load(f)
                        bg = d.get("card_bg") or d.get("bg") or d.get("background") or bg
                        accent = d.get("accent") or d.get("primary") or d.get("color4") or accent
                        text = d.get("text_primary") or d.get("text") or d.get("foreground") or text
                        if d.get("role_accents") is True or d.get("control_role_accents") is True:
                            roles = [accent, d.get("secondary_accent"), d.get("tertiary_accent"),
                                     text, d.get("hover_bg"), bg, d.get("bg")]
                            shell_palette = list(dict.fromkeys(color for color in roles if isinstance(color, str) and color))
                        if all(k in d for k in ("bg", "card_bg", "hover_bg", "border", "secondary_accent", "tertiary_accent")):
                            for label, c in shades(t, d):
                                roles = material_palette(c)
                                trio = [roles[k] for k in ("primary", "primary_container", "surface_container")]
                                variants.append(dict(label=label, trio=trio, colors=[c[k] for k in (
                                    "accent", "secondary_accent", "tertiary_accent", "text_primary",
                                    "hover_bg", "card_bg", "bg")]))
                        found_json = True
                        break
                except Exception:
                    pass

        # 2. Parse kitty-colors.conf for ANSI 1-6 palette swatches and fallback bg
        kc_path = os.path.join(p, "kitty-colors.conf")
        if os.path.exists(kc_path):
            c_map = {}
            try:
                with open(kc_path, "r", encoding="utf-8") as f:
                    for line in f:
                        parts = line.strip().split()
                        if len(parts) >= 2:
                            key = parts[0].lower()
                            val = parts[1]
                            if key.startswith("color"):
                                c_map[key] = val
                            elif key == "background" and not found_json:
                                bg = val
                            elif key == "foreground" and not found_json:
                                text = val

                p_extracted = [c_map.get(f"color{i}") for i in range(1, 7)]
                if all(p_extracted):
                    palette = p_extracted
            except Exception:
                pass

        # Check for theme-name.txt for proper display name
        display_name = t
        tn_path = os.path.join(p, "theme-name.txt")
        if os.path.exists(tn_path):
            try:
                with open(tn_path, "r", encoding="utf-8") as f:
                    content = f.read().strip()
                    if content:
                        display_name = content
            except Exception:
                pass

        result.append({
            "rawName": t, "shades": ordered_tones(variants), "savedShade": saved(t),
            "themeName": display_name,
            "cardBg": bg,
            "accentColor": accent,
            "textColor": text,
            "palette": palette,
            "shellPalette": shell_palette
        })

    print(json.dumps(result))

if __name__ == "__main__":
    scan_themes()
