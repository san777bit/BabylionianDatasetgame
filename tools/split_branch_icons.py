"""Splits the hand-drawn branch icons (several blobs on white) into separate transparent PNGs.
Each blob is named by its colour: blue -> rationalism, grey -> skepticism, red -> absurdism.
White background becomes transparent with soft fuzzy edges; light details inside a blob (eye
white, teeth, cube) stay opaque.
    python tools/split_branch_icons.py <input.png> <out_dir> [size]"""
import sys, os, colorsys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

src, out = sys.argv[1], sys.argv[2]
size = int(sys.argv[3]) if len(sys.argv) > 3 else 512
os.makedirs(out, exist_ok=True)
src_img = Image.open(src)
rgb = src_img.convert("RGB")
W, H = rgb.size
HAS_ALPHA = src_img.mode == "RGBA" and src_img.getchannel("A").getextrema()[0] == 0
r, g, b = rgb.split()
# "Ink" = how far a pixel is from white (strongest channel deficit), 0..255.
ink = ImageChops.invert(ImageChops.darker(ImageChops.darker(r, g), b))

# Background: near-white pixels connected to the border.
near_white = ink.point(lambda v: 0 if v < 14 else 255)
bg = near_white.copy()
ImageDraw.floodfill(bg, (0, 0), 128)
bg = bg.point(lambda v: 255 if v == 128 else 0)
fg = ImageChops.invert(bg)

# Alpha: opaque inside, a ramp by ink only in the fuzzy band near the background.
band = bg.filter(ImageFilter.MaxFilter(31))
ramp = ink.point(lambda v: min(255, int(v * 255 / 90)))
alpha = Image.composite(ramp, Image.new("L", (W, H), 255), band)
alpha = ImageChops.multiply(alpha, fg.filter(ImageFilter.MaxFilter(3)))

# Un-blend the white from semi-transparent edge pixels so they do not glow on dark UI.
px, pa = rgb.load(), alpha.load()
clean = Image.new("RGBA", (W, H))
pc = clean.load()
for y in range(H):
    for x in range(W):
        a = pa[x, y]
        if a == 0:
            pc[x, y] = (0, 0, 0, 0)
            continue
        c = px[x, y]
        k = a / 255.0
        if k < 1.0:
            c = tuple(max(0, min(255, int((ch - 255 * (1 - k)) / k))) for ch in c)
        pc[x, y] = c + (a,)

if HAS_ALPHA:  # already cut out by the artist: keep the pixels exactly as drawn
    clean = src_img.copy()
    fg = clean.getchannel("A").point(lambda v: 255 if v > 8 else 0)

# Blobs: connected regions of the (dilated) foreground.
blobs = fg.filter(ImageFilter.MaxFilter(9))
seen = Image.new("L", (W, H), 0)
found = []
bp = blobs.load()
for y in range(0, H, 4):
    for x in range(0, W, 4):
        if bp[x, y] == 255 and seen.getpixel((x, y)) == 0:
            m = blobs.copy()
            ImageDraw.floodfill(m, (x, y), 100)
            m = m.point(lambda v: 255 if v == 100 else 0)
            seen = ImageChops.lighter(seen, m)
            box = m.getbbox()
            if box and (box[2] - box[0]) * (box[3] - box[1]) > 2000:
                found.append((box, m))


def name_for(crop: Image.Image) -> str:
    small = crop.resize((48, 48))
    sat = hue_r = hue_b = n = 0
    sp = small.load()
    for cr, cg, cb, ca in (sp[i % 48, i // 48] for i in range(48 * 48)):
        if ca < 200:
            continue
        h, s, v = colorsys.rgb_to_hsv(cr / 255, cg / 255, cb / 255)
        n += 1
        sat += s
        if s > 0.3:
            if 0.55 < h < 0.75:
                hue_b += 1
            elif h < 0.05 or h > 0.92:
                hue_r += 1
    if n == 0 or sat / n < 0.15:
        return "skepticism"
    return "rationalism" if hue_b >= hue_r else "absurdism"


for box, m in found:
    piece = clean.crop(box)
    piece.putalpha(ImageChops.multiply(piece.getchannel("A"), m.crop(box)))
    side = max(piece.size) + 16
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(piece, ((side - piece.width) // 2, (side - piece.height) // 2))
    sq = sq.resize((size, size), Image.LANCZOS)
    nm = name_for(sq)
    sq.save(f"{out}/branch_{nm}.png")
    print(nm, box)

# Preview on the game's dark wood background.
names = sorted(f for f in os.listdir(out) if f.startswith("branch_") and f.endswith(".png"))
sheet = Image.new("RGB", (len(names) * (size // 2 + 20) + 20, size // 2 + 40), (38, 31, 24))
for i, f in enumerate(names):
    ic = Image.open(f"{out}/{f}").resize((size // 2, size // 2), Image.LANCZOS)
    sheet.paste(ic, (20 + i * (size // 2 + 20), 20), ic)
sheet.save(f"{out}/_preview.png")
