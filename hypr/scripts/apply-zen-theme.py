#!/usr/bin/env python3
"""Publish the current Dynamic You preset to Zen's active profile."""
import json
import os
from pathlib import Path
import re
import sys

config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
settings = config / "dynamic-you/install.json"
if settings.is_file() and json.loads(settings.read_text()).get("integrations", {}).get("zen") is False:
    sys.exit(0)

support = config / "quickshell/scripts/matugen"
scripts_root = config / "quickshell/scripts"
sys.path.insert(0, str(support))
sys.path.insert(0, str(scripts_root))
from theme_palette import palette as build_material_palette
from update import add_import, write, zen_profile

profile = zen_profile()
if profile is None:
    sys.exit(0)

active_dir = config / "active-theme"
material_path = active_dir / "material.json"
palette_path = active_dir / "quickshell-colors.json"
if not material_path.is_file() and not palette_path.is_file():
    sys.exit(0)

roles = json.loads(material_path.read_text()) if material_path.is_file() else {}
if not roles and palette_path.is_file():
    roles = build_material_palette(json.loads(palette_path.read_text()))

chrome = profile / "chrome"
compatible = (chrome / "JS/lucid-zen.sys.mjs").is_file()
outputs = (
    ("templates/zen-userchrome.css", "lucid-zen.css" if compatible else "dynamic-you-zen.css", "userChrome.css"),
    ("templates/zen-sites.css", "lucid-sites.css" if compatible else "dynamic-you-sites.css", "userContent.css"),
)

for tpl_rel, out_name, entry_name in outputs:
    target = chrome / out_name
    if target.is_file() and not (chrome / (out_name + ".preset-backup")).exists():
        write(chrome / (out_name + ".preset-backup"), target.read_text())
    template = (support / tpl_rel).read_text()
    template = re.sub(r"<\* if.*?\*>(.*?)<\* else \*>.*?<\* endif \*>", r"\1", template, flags=re.S)
    template = re.sub(r"{{colors\.([a-z_]+)\.default\.hex}}", lambda m: roles.get(m[1], "#0c0d11"), template)
    template = template.replace("{{mode}}", "dark")
    write(target, template)
    add_import(chrome / entry_name, out_name)

# Clean legacy Inter/110%/#d1d5db overrides in userChrome.css if present so Dynamic You theme renders cleanly
user_chrome = chrome / "userChrome.css"
if user_chrome.is_file():
    uc_text = user_chrome.read_text()
    if "/* Custom Zen UI Contrast & Readability Fixes */" in uc_text:
        if not (chrome / "userChrome.css.dynamic-you-backup").exists():
            write(chrome / "userChrome.css.dynamic-you-backup", uc_text)
        zen_css_name = "lucid-zen.css" if compatible else "dynamic-you-zen.css"
        write(user_chrome, f'@import url("{zen_css_name}");\n')

# Update user.js stylesheet toggle & replace any stale iNiR hardcoded color block
prefs = profile / "user.js"
current = prefs.read_text() if prefs.is_file() else ""
current = re.sub(
    r"// (?:iNiR|dynamic-you) colours: begin.*?// (?:iNiR|dynamic-you) colours: end\n?",
    "",
    current,
    flags=re.S,
)

for key, val in (
    ("toolkit.legacyUserProfileCustomizations.stylesheets", "true"),
    ("font.name.sans-serif.x-western", '"Google Sans Flex"'),
    ("font.name.serif.x-western", '"Google Sans Flex"'),
):
    setting = f'user_pref("{key}", {val});'
    pattern = r'user_pref\(\s*"' + re.escape(key) + r'"\s*,\s*[^;]+\);'
    if re.search(pattern, current):
        current = re.sub(pattern, setting, current)
    else:
        current = current.rstrip() + "\n" + setting + "\n"

bg = roles.get("surface", "#0c0d11")
card = roles.get("surface_container_low", "#14161c")
hover = roles.get("surface_container_high", "#1d2028")
active_bg = roles.get("primary_container", "#262f43")
text = roles.get("on_surface", "#f1f5f9")
muted = roles.get("on_surface_variant", "#94a3b8")
accent = roles.get("primary", "#7aa2f7")
on_accent = roles.get("on_primary", "#101014")
border = roles.get("outline_variant", "#1d2029")

dy_block = "\n".join([
    "// dynamic-you colours: begin (rewritten by apply-zen-theme.py on preset change)",
    f'user_pref("ui.-moz-headerbar", "{bg}");',
    f'user_pref("ui.-moz-headerbartext", "{text}");',
    f'user_pref("ui.-moz-headerbarinactive", "{bg}");',
    f'user_pref("ui.-moz-headerbarinactivetext", "{muted}");',
    f'user_pref("ui.activecaption", "{bg}");',
    f'user_pref("ui.captiontext", "{text}");',
    f'user_pref("ui.inactivecaption", "{bg}");',
    f'user_pref("ui.inactivecaptiontext", "{muted}");',
    f'user_pref("ui.-moz-dialog", "{card}");',
    f'user_pref("ui.-moz-dialogtext", "{text}");',
    f'user_pref("ui.window", "{bg}");',
    f'user_pref("ui.windowtext", "{text}");',
    f'user_pref("ui.-moz-field", "{card}");',
    f'user_pref("ui.-moz-fieldtext", "{text}");',
    f'user_pref("ui.menu", "{bg}");',
    f'user_pref("ui.menutext", "{text}");',
    f'user_pref("ui.infobackground", "{card}");',
    f'user_pref("ui.infotext", "{text}");',
    f'user_pref("ui.-moz_menuhover", "{hover}");',
    f'user_pref("ui.-moz_menuhovertext", "{text}");',
    f'user_pref("ui.-moz_menubarhovertext", "{text}");',
    f'user_pref("ui.selecteditem", "{active_bg}");',
    f'user_pref("ui.selecteditemtext", "{text}");',
    f'user_pref("ui.-moz-cellhighlight", "{active_bg}");',
    f'user_pref("ui.-moz_cellhighlighttext", "{text}");',
    f'user_pref("ui.highlight", "{active_bg}");',
    f'user_pref("ui.highlighttext", "{text}");',
    f'user_pref("ui.accentcolor", "{accent}");',
    f'user_pref("ui.accentcolortext", "{on_accent}");',
    f'user_pref("ui.-moz-hyperlinktext", "{accent}");',
    f'user_pref("ui.-moz-activehyperlinktext", "{accent}");',
    f'user_pref("ui.-moz-visitedhyperlinktext", "{accent}");',
    f'user_pref("ui.-moz-sidebar", "{bg}");',
    f'user_pref("ui.-moz-sidebartext", "{text}");',
    f'user_pref("ui.-moz-sidebarborder", "{border}");',
    f'user_pref("ui.buttonface", "{card}");',
    f'user_pref("ui.buttontext", "{text}");',
    f'user_pref("ui.-moz-buttonhoverface", "{hover}");',
    f'user_pref("ui.-moz_buttonhovertext", "{text}");',
    f'user_pref("ui.-moz-buttonactiveface", "{active_bg}");',
    f'user_pref("ui.-moz-buttonactivetext", "{text}");',
    f'user_pref("ui.buttonborder", "{border}");',
    f'user_pref("ui.graytext", "{muted}");',
    "// dynamic-you colours: end",
    "",
])
write(prefs, current.rstrip() + "\n\n" + dy_block)

# Profiles using Fx AutoConfig can reload palettes immediately.
if not compatible and (chrome / "utils/boot.sys.mjs").is_file():
    write(chrome / "JS/dynamic-you-zen.sys.mjs", (support / "zen-live.sys.mjs").read_text())

print(f"Zen preset applied to {profile.name}")
