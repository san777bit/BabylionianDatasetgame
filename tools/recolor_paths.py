"""Recolor the artist's blue path art (skill tree nodes, card frame) into the three branch palettes.

Input:  assets/art_src/paths/*.png (blue originals with alpha: tree_locked, tree_open, card)
        copies of assets/art_src/UnownUP.png, KnowUP.png, BackUP.png
Output: assets/ui/paths/{name}_{branch}.png

Only blue pixels change (hue 190..270 deg); the white glyphs, parchment, black ink and
the white background stay. Brightness and saturation are kept relative to the reference
blue, so dark navy (locked nodes) stays dark and soft glow edges stay soft.

Run: python -X utf8 tools/recolor_paths.py
"""
import colorsys
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/art_src/paths"
OUT = ROOT / "assets/ui/paths"

# Reference: the artist's bright blue (open nodes, card glow) ~ #0a14d0.
REF_S, REF_V = 0.95, 0.82
# Branch targets at the reference brightness (h 0..1, s, v). Silver is a steel grey, dark
# enough for the white glyphs; red follows branches.json #e0413a.
BRANCHES = {
    "rationalism": (230 / 360, 0.95, 0.82),
    "skepticism": (220 / 360, 0.14, 0.58),
    "absurdism": (2 / 360, 0.80, 0.82),
}


def recolor(img: Image.Image, target: tuple) -> Image.Image:
    rgba = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    rgb = rgba[..., :3]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    v = mx
    s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0.0)
    # Hue in degrees.
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    d = np.maximum(mx - mn, 1e-6)
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    blue = (h > 190) & (h < 270) & (s > 0.12)

    th, ts, tv = target
    ns = np.clip(ts * s / REF_S, 0, 1)
    nv = np.clip(tv * v / REF_V, 0, 1)
    # HSV -> RGB with a constant hue.
    base = np.array(colorsys.hsv_to_rgb(th, 1.0, 1.0), dtype=np.float32)
    # rgb = v * (1 - s + s * base)
    out_rgb = nv[..., None] * (1.0 - ns[..., None] + ns[..., None] * base)
    res = rgba.copy()
    res[..., :3] = np.where(blue[..., None], out_rgb, rgb)
    return Image.fromarray((res * 255.0 + 0.5).astype(np.uint8), "RGBA")


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    files = sorted(SRC.glob("*.png"))
    if not files:
        print("Нет файлов в", SRC)
        return
    OUT.mkdir(parents=True, exist_ok=True)
    for f in files:
        img = Image.open(f).convert("RGBA")
        # Canvas exports are 1920x1080 with lots of empty space: crop to the art plus a margin.
        box = img.getchannel("A").getbbox()
        if box:
            pad = 8
            img = img.crop((max(box[0] - pad, 0), max(box[1] - pad, 0), min(box[2] + pad, img.width), min(box[3] + pad, img.height)))
        for br, t in BRANCHES.items():
            dst = OUT / f"{f.stem}_{br}.png"
            res = recolor(img, t)
            res.save(dst)
            print(dst.relative_to(ROOT))
            if f.stem.startswith("tree_"):
                dst = OUT / f"{f.stem.replace('tree_', 'path_')}_{br}.png"
                with_icon(res, br).save(dst)
                print(dst.relative_to(ROOT))


ICON_SIZE = 96
ICON_OVERLAP = 10  # the icon covers the top of the tree's lead-in line


def with_icon(tree: Image.Image, branch: str) -> Image.Image:
    """The branch icon (assets/ui/branch_*.png) on top of the tree's lead-in line."""
    icon = Image.open(ROOT / f"assets/ui/branch_{branch}.png").convert("RGBA")
    box = icon.getchannel("A").getbbox()
    if box:
        icon = icon.crop(box)
    k = ICON_SIZE / max(icon.size)
    icon = icon.resize((round(icon.width * k), round(icon.height * k)), Image.LANCZOS)
    # The lead-in line: first row with ink, its middle x.
    a = tree.getchannel("A")
    line_x, line_y = tree.width // 2, 0
    for y in range(tree.height):
        xs = [x for x in range(tree.width) if a.getpixel((x, y)) > 40]
        if xs:
            line_x, line_y = (xs[0] + xs[-1]) // 2, y
            break
    top = max(icon.height - ICON_OVERLAP - line_y, 0)
    w = max(tree.width, icon.width)
    out = Image.new("RGBA", (w, tree.height + top), (0, 0, 0, 0))
    ox = (w - tree.width) // 2
    out.alpha_composite(tree, (ox, top))
    out.alpha_composite(icon, (ox + line_x - icon.width // 2, top + line_y + ICON_OVERLAP - icon.height))
    return out


if __name__ == "__main__":
    main()
