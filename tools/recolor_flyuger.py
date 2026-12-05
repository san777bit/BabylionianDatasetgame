"""Recolors a black-on-white silhouette (the Flyuger weathervane) into palette variants.
White background -> transparent, black -> metal fill with a top-light gradient and a rim,
light details (the eye) stay light. Writes each variant and a comparison sheet on the game's
dark wood background.
    python tools/recolor_flyuger.py <input.png> <out_dir>"""
import sys, os
from PIL import Image, ImageFilter, ImageChops, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
raw = Image.open(src).convert("RGBA")
flat = Image.new("RGBA", raw.size, (255, 255, 255, 255))
flat.alpha_composite(raw)  # transparent background counts as white
img = flat.convert("L")
# Crop to the drawing.
bbox = ImageChops.invert(img).point(lambda v: 255 if v > 30 else 0).getbbox()
pad = Image.new("L", (bbox[2] - bbox[0] + 40, bbox[3] - bbox[1] + 40), 255)
pad.paste(img.crop(bbox), (20, 20))
img = pad
W, H = img.size
ink = img.point(lambda v: 255 if v < 128 else 0)             # silhouette
# Light pixels enclosed by ink (the eye): every light pixel not reachable from the border.
outside = ink.copy()
ImageDraw.floodfill(outside, (0, 0), 128)
enclosed = outside.point(lambda v: 255 if v == 0 else 0)
# Only small enclosed regions are details (the eye); large ones are gaps (belly/arrow) -> transparent.
detail = Image.new("L", (W, H), 0)
ep = enclosed.load()
seen = enclosed.copy()
for y in range(0, H, 2):
    for x in range(0, W, 2):
        if ep[x, y] == 255 and seen.getpixel((x, y)) == 255:
            m = seen.copy()
            ImageDraw.floodfill(m, (x, y), 77)
            m = m.point(lambda v: 255 if v == 77 else 0)
            seen = ImageChops.subtract(seen, m)
            if m.histogram()[255] < W * H * 0.004:
                detail = ImageChops.lighter(detail, m)
shape = ImageChops.lighter(ink, detail)


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def gradient(top, bottom):
    g = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / max(1, H - 1)
        g.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return g.resize((W, H))


VARIANTS = {
    "bone": dict(top="#f3e8cc", bottom="#c9b48c", rim="#3a2c1c", eye="#3a2c1c", label="Пергамент"),
    "brass": dict(top="#f2d28a", bottom="#b98c45", rim="#2a1d10", eye="#2a1d10", label="Светлая латунь"),
    "silver": dict(top="#e6e8ee", bottom="#9da3b0", rim="#22252c", eye="#22252c", label="Серебро"),
    "patina": dict(top="#b7dccb", bottom="#6f9c8b", rim="#1b2b26", eye="#1b2b26", label="Светлая патина"),
}

bg = hexc("#261f18")
tiles = []
for key, v in VARIANTS.items():
    fill = gradient(hexc(v["top"]), hexc(v["bottom"]))
    rgba = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rim_mask = shape.filter(ImageFilter.MaxFilter(7))
    rgba.paste(Image.new("RGBA", (W, H), hexc(v["rim"]) + (255,)), (0, 0), rim_mask)
    rgba.paste(fill.convert("RGBA"), (0, 0), ink)
    rgba.paste(Image.new("RGBA", (W, H), hexc(v["eye"]) + (255,)), (0, 0), detail)
    rgba.save(f"{out}/flyuger_{key}.png")
    tiles.append((v["label"], rgba))

# Sheet: original + variants on the game's dark background.
tw, th = 420, int(420 * H / W)
cols = 3
rows = (len(tiles) + 1 + cols - 1) // cols
sheet = Image.new("RGB", (cols * (tw + 20) + 20, rows * (th + 60) + 20), bg)
d = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 22)
except OSError:
    font = ImageFont.load_default()
orig = Image.new("RGBA", (W, H), (0, 0, 0, 0))
orig.paste(Image.new("RGBA", (W, H), (0, 0, 0, 255)), (0, 0), ink)
orig.paste(Image.new("RGBA", (W, H), (255, 255, 255, 255)), (0, 0), detail)
orig.save(f"{out}/flyuger_black.png")  # as drawn: black, white background removed
for i, (label, t) in enumerate([("Сейчас (чёрный)", orig)] + tiles):
    x = 20 + (i % cols) * (tw + 20)
    y = 20 + (i // cols) * (th + 60)
    sheet.paste(t.resize((tw, th), Image.LANCZOS), (x, y + 40), t.resize((tw, th), Image.LANCZOS))
    d.text((x, y + 4), f"{i}. {label}", fill=(230, 210, 170), font=font)
sheet.save(f"{out}/flyuger_variants.png")
print("ok", W, H)
