"""Artist portraits -> game portraits (assets/portraits/{id}_{expr}.png).

Sources: assets/art_src/portraits/<file> (as drawn: big canvases, figure off-centre, the hero on a
flat background). Each output is keyed out (flat background touching the border), cropped to the
figure and scaled to at most MAX_H px high. Expressions are the ones dialogs use: neutral, amused,
worried, angry (+ extra ones kept for later).

Run: python -X utf8 tools/build_portraits.py
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "art_src", "portraits")
OUT = os.path.join(ROOT, "assets", "portraits")
MAX_H = 1000

# source file -> game portrait name
MAP = {
    # Эдвард Архивариус (Ладья)
    "rook_neutral.png": "rook_archivist_neutral",
    "rook_kind.png": "rook_archivist_amused",
    "rook_thinking.png": "rook_archivist_worried",
    # Климент Август (Слон)
    "bishop_neutral.png": "bishop_commentator_neutral",
    "bishop_excited.png": "bishop_commentator_amused",
    "bishop_ew.png": "bishop_commentator_angry",
    # Каил Еретик (Конь)
    "knight_neutral.png": "knight_heretic_neutral",
    "knight_angry.png": "knight_heretic_angry",
    "knight_sad.png": "knight_heretic_worried",
    "knight_thinking.png": "knight_heretic_thinking",
    # Цензор Констанция (Ферзь)
    "квин деффолт.jpg": "queen_censor_neutral",
    # Король Разиэль (финал)
    "king.png": "librarian_neutral",
    # герой (одна фигура на все формы пешки, см. Portrait.texture_for)
    "мс дефолт.png": "hero_pawn_neutral",
    "мс злица.png": "hero_pawn_angry",
    "мс размишляет.png": "hero_pawn_worried",
}
TOL = 22


def key_out(im: Image.Image) -> Image.Image:
    """Removes a flat background that touches the border (no-op if the image already has alpha)."""
    im = im.convert("RGBA")
    if im.getchannel("A").getextrema()[0] < 250:
        return im
    bg = im.getpixel((2, 2))[:3]
    rgb = im.convert("RGB")
    w, h = im.size
    # 255 = close to the background colour (largest channel difference within TOL)
    diff = ImageChops.difference(rgb, Image.new("RGB", (w, h), bg))
    r, g, b = diff.split()
    near = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v <= TOL else 0)
    # only the part connected to the border is background
    for p in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        if near.getpixel(p) == 255:
            ImageDraw.floodfill(near, p, 128)
    alpha = near.point(lambda v: 0 if v == 128 else 255).filter(ImageFilter.GaussianBlur(1.2))
    im.putalpha(alpha)
    return im


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    for src, name in MAP.items():
        p = os.path.join(SRC, src)
        if not os.path.exists(p):
            print("skip (missing)", src)
            continue
        im = key_out(Image.open(p))
        box = im.getchannel("A").point(lambda v: 255 if v > 16 else 0).getbbox()
        im = im.crop(box)
        if im.height > MAX_H:
            im = im.resize((round(im.width * MAX_H / im.height), MAX_H), Image.LANCZOS)
        im.save(os.path.join(OUT, name + ".png"), optimize=True)
        print(name, im.size)


if __name__ == "__main__":
    main()
