"""Rebuild the bundled MatuShell-style Material previews after editing preset seeds."""
import json
import subprocess
import tempfile
from pathlib import Path

from theme_palette import palette

SCHEMES = ("tonal-spot", "content", "expressive", "fidelity", "fruit-salad",
           "monochrome", "neutral", "rainbow", "vibrant", "smart")


def build():
    result = {}
    with tempfile.TemporaryDirectory() as tmp:
        config = Path(tmp) / "preview.toml"
        config.write_text("[config]\n[templates]\n")
        for preset in sorted(Path.home().glob(".config/themes/*/quickshell-colors.json")):
            base = json.loads(preset.read_text())
            variants = result[base["accent"]] = {}
            for scheme in SCHEMES:
                raw = subprocess.check_output([
                    "matugen", "-c", str(config), "--dry-run", "-m", "dark",
                    "-t", "scheme-" + scheme, "color", "hex", base["accent"],
                    "-j", "hex", "--old-json-output", "-q"], timeout=5)
                roles = json.loads(raw)["colors"]
                variants[scheme] = {key: roles[key]["dark"] for key in palette(base) if key in roles}
    Path(__file__).with_name("theme_schemes.json").write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    build()
