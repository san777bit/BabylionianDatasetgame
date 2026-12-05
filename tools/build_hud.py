"""Cut the artist's full-screen HUD layers (1920x1080, one element per file) into sprites.

Source: assets/art_src/hud/*.png (full-frame layers as drawn by the artist, see LAYERS).
Output: assets/ui/menu_book_bg.png, assets/ui/menu_arrow(_hover).png,
        assets/ui/hud/*.png and assets/ui/hud/layout.json with each sprite's rect in the
        1920x1080 reference frame ([x, y, w, h]); the game scales the frame to its viewport.

Run: python -X utf8 tools/build_hud.py
"""
import json
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "art_src", "hud")
UI = os.path.join(ROOT, "assets", "ui")
OUT = os.path.join(UI, "hud")

# source file (assets/art_src/hud/<name>.png) -> output name (in assets/ui/hud unless "../")
LAYERS = {
    "arrow": "../menu_arrow",
    "arrow_hover": "../menu_arrow_hover",
    "shelf": "shelf",
    # books, left to right as they stand on the shelf
    "book_1": "book_1", "book_2": "book_2", "book_3": "book_3", "book_4": "book_4", "book_5": "book_5",
    # pawn by Clarity: 0 whole .. 3 crumbled
    "pawn_0": "pawn_0", "pawn_1": "pawn_1", "pawn_2": "pawn_2", "pawn_3": "pawn_3",
    "btn_sword": "btn_sword", "btn_shield": "btn_shield", "btn_fire": "btn_fire",
}


def find(n: str) -> str:
    p = os.path.join(SRC, f"{n}.png")
    if not os.path.exists(p):
        sys.exit(f"missing source {p}")
    return p


def alpha_of(im: Image.Image) -> Image.Image:
    """RGBA with real transparency; a flat white background is keyed out if there is no alpha."""
    im = im.convert("RGBA")
    a = im.getchannel("A")
    if a.getextrema()[0] < 250:
        return im
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            if r > 248 and g > 248 and b > 248:
                px[x, y] = (255, 255, 255, 0)
    return im


CELL = 8


def main_bbox(im: Image.Image):
    """Bounding box of the drawing without stray specks: opaque pixels are grouped into 8 px
    cells, cells joined by their 8 neighbours, groups under 40 px of ink are dropped."""
    a = im.getchannel("A")
    w, h = a.size
    data = a.load()
    cells = {}
    for y in range(h):
        for x in range(w):
            if data[x, y] > 24:
                k = (x // CELL, y // CELL)
                cells[k] = cells.get(k, 0) + 1
    seen = set()
    box = None
    for start in cells:
        if start in seen:
            continue
        stack = [start]
        seen.add(start)
        group = []
        while stack:
            c = stack.pop()
            group.append(c)
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    n = (c[0] + dx, c[1] + dy)
                    if n in cells and n not in seen:
                        seen.add(n)
                        stack.append(n)
        if sum(cells[c] for c in group) < 40:
            continue
        gx0 = min(c[0] for c in group) * CELL
        gy0 = min(c[1] for c in group) * CELL
        gx1 = (max(c[0] for c in group) + 1) * CELL
        gy1 = (max(c[1] for c in group) + 1) * CELL
        box = (gx0, gy0, gx1, gy1) if box is None else (min(box[0], gx0), min(box[1], gy0), max(box[2], gx1), max(box[3], gy1))
    if box is None:
        return None
    # tighten to the exact ink inside the kept area
    inner = a.crop(box).point(lambda v: 255 if v > 24 else 0).getbbox()
    return (box[0] + inner[0], box[1] + inner[1], box[0] + inner[2], box[1] + inner[3])


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    os.makedirs(OUT, exist_ok=True)
    layout = {"_doc": "rects [x, y, w, h] in the 1920x1080 frame the artist drew in", "frame": [1920, 1080]}
    book = Image.open(find("menu_bg")).convert("RGB")
    book.save(os.path.join(UI, "menu_book_bg.png"))
    print("menu_book_bg", book.size)
    for n, name in LAYERS.items():
        im = alpha_of(Image.open(find(n)))
        if im.size != (1920, 1080):
            print(f"warning: {n} is {im.size}, expected 1920x1080")
        box = main_bbox(im)
        if box is None:
            sys.exit(f"{n} is empty")
        crop = im.crop(box)
        path = os.path.normpath(os.path.join(OUT, name + ".png"))
        crop.save(path)
        key = os.path.basename(name)
        layout[key] = [box[0], box[1], box[2] - box[0], box[3] - box[1]]
        print(key, layout[key])
    with open(os.path.join(OUT, "layout.json"), "w", encoding="utf-8") as f:
        json.dump(layout, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
