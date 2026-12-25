"""Choose a preset swatch without creating a palette from the wallpaper."""
import json
import sys
from pathlib import Path

from PIL import Image
from theme_palette import palette
from theme_shades import CONFIG, shades


def lab(rgb):
    # OKLab makes distances comparable across different hues and lightnesses.
    r, g, b = (v / 3294.6 if v <= 10 else ((v / 255 + .055) / 1.055) ** 2.4 for v in rgb)
    l = (.412222*r + .536333*g + .051446*b) ** (1/3)
    m = (.211903*r + .680700*g + .107397*b) ** (1/3)
    s = (.088302*r + .281719*g + .629979*b) ** (1/3)
    return (.210454*l + .793618*m - .004072*s,
            1.977998*l - 2.428592*m + .450594*s,
            .025904*l + .782772*m - .808676*s)


def match(image, options):
    image.thumbnail((128, 128))
    small = image.convert("RGB").quantize(16).convert("RGB")
    samples = [(n, lab(rgb)) for n, rgb in small.getcolors()]

    def score(label):
        roles = palette(options[label])
        trio = [lab(bytes.fromhex(roles[key][1:])) for key in
                ("primary", "primary_container", "surface_container")]
        # Downweight brightness so shaded scenery still matches its hue.
        return sum(n * (.04 + (a*a + b*b)**.5) *
                   min(.14*(light-L)**2 + (a-A)**2 + (b-B)**2 for L,A,B in trio)
                   for n, (light,a,b) in samples)

    return min(options, key=score)


if __name__ == "__main__":
    name, path = sys.argv[1:]
    if Path(name).name != name or name in ("", ".", ".."):
        sys.exit(1)
    base = json.loads((CONFIG / "themes" / name / "quickshell-colors.json").read_text())
    try:
        with Image.open(path) as image:
            print(match(image, dict(shades(name, base))))
    except (OSError, Image.DecompressionBombError):
        # Unsupported formats and videos retain the current shade.
        pass
