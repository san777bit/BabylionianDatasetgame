"""Book find card from the artist's layers (assets/art_src/book_card/, all on one 1920x1080 canvas).
Writes to assets/ui/book_card/:
  card.png                 parchment card, cropped
  window_<quality>.png     black window, its glow tinted by book quality (0 noise .. 3 rare)
  book_<kind>_<n>.png      book n (1, 2) with the grey cover tinted by property kind
  layout.json              window/book rects inside the card (pixels of card.png)
and a preview sheet .shots/book_card_preview.png.
    python tools/build_book_card.py"""
import json, os
from PIL import Image, ImageDraw

SRC = "assets/art_src/book_card/"
OUT = "assets/ui/book_card/"
os.makedirs(OUT, exist_ok=True)

# Same colours as Books.QUALITY_COLORS (src/core/books.gd).
QUALITY = [(128, 120, 112), (217, 217, 204), (140, 204, 255), (255, 217, 89)]
KINDS = {
    "arg": (184, 71, 58),        # Довод: красный
    "alibi": (79, 116, 184),     # Алиби: синий
    "opener": (208, 138, 58),    # Зачин: охра
    "ricochet": (63, 156, 143),  # Рикошет: бирюза
    "maxhp": (94, 154, 74),      # Ясность: зелёный
    "ash": (120, 112, 104),      # Пепел: серый пепел
    "desperate": (138, 63, 110), # Отчаяние: сливовый
}


def load(n):
    return Image.open(SRC + n).convert("RGBA")


def bbox(im):
    return im.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()


card = load("card.png")
cb = bbox(card)
pad = 4
cb = (cb[0] - pad, cb[1] - pad, cb[2] + pad, cb[3] + pad)
card.crop(cb).save(OUT + "card.png")


def rel(b):
    return [b[0] - cb[0], b[1] - cb[1], b[2] - b[0], b[3] - b[1]]


# Window: black stays, grey glow becomes the quality colour (brightness kept).
win = load("window.png")
wb = bbox(win)
win = win.crop(wb)
wins = []
for q, col in enumerate(QUALITY):
    px = win.load()
    out = Image.new("RGBA", win.size)
    po = out.load()
    for y in range(win.height):
        for x in range(win.width):
            r, g, b, a = px[x, y]
            k = max(r, g, b) / 160.0
            po[x, y] = (min(255, int(col[0] * k)), min(255, int(col[1] * k)), min(255, int(col[2] * k)), a)
    out.save(OUT + "window_%d.png" % q)
    wins.append(out)

# Books: grey cover (light grey, not white pages, not black ink) takes the kind colour.
books = {}
bb = None
for n in (1, 2):
    im = load("book_%d.png" % n)
    bb = bbox(im)
    im = im.crop(bb)
    px = im.load()
    for kind, col in KINDS.items():
        out = im.copy()
        po = out.load()
        for y in range(im.height):
            for x in range(im.width):
                r, g, b, a = px[x, y]
                v = (r + g + b) / 3.0
                if 120 <= v <= 215 and max(r, g, b) - min(r, g, b) < 24:
                    k = v / 168.0
                    po[x, y] = (min(255, int(col[0] * k)), min(255, int(col[1] * k)), min(255, int(col[2] * k)), a)
        out.save(OUT + "book_%s_%d.png" % (kind, n))
        books[(kind, n)] = out

json.dump({"card": [cb[2] - cb[0], cb[3] - cb[1]], "window": rel(wb), "book": rel(bb)},
          open(OUT + "layout.json", "w"), indent=1)

# Preview: every kind on its card, glow cycling through qualities; book drawn 2x for a closer look.
cw, ch = cb[2] - cb[0], cb[3] - cb[1]
kinds = list(KINDS)
sheet = Image.new("RGB", (len(kinds) * (cw + 10) + 10, 2 * (ch + 10) + 10), (38, 31, 24))
for i, kind in enumerate(kinds):
    for j, n in enumerate((1, 2)):
        c = card.crop(cb)
        q = (i + j) % 4
        c.alpha_composite(wins[q], (wb[0] - cb[0], wb[1] - cb[1]))
        c.alpha_composite(books[(kind, n)], (bb[0] - cb[0], bb[1] - cb[1]))
        sheet.paste(c, (10 + i * (cw + 10), 10 + j * (ch + 10)), c)
sheet.save(".shots/book_card_preview.png")
print("ok", cw, ch, rel(wb), rel(bb))
