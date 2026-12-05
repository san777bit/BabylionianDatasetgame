"""Dialog box sprites from the artist's parchment strip (assets/art_src/dialog_box_src.png,
1920x1080 canvas, strip at the bottom, its lower edge cut by the canvas).
The missing torn bottom edge is the top edge flipped. Two sizes for the 9-slice skin
(skin.json, edges tiled so the torn notches keep their shape at any width):
  assets/ui/dialog_box.png        map dialogs
  assets/ui/dialog_box_small.png  debate: fight talk and Flyuger tips (smaller edges)
  assets/ui/dialog_name_plate.png the small one recoloured dark walnut for the name plate
  assets/ui/hud_panel.png         darker and muted, for the map hero card
Preview: .shots/dialog_box_preview.png
    python tools/build_dialog_box.py"""
from PIL import Image, ImageOps

SRC = "assets/art_src/dialog_box_src.png"
src = Image.open(SRC).convert("RGBA")
W, H = src.size
# White background -> transparent: near-white pixels lose alpha, the ink outline and parchment stay.
px = src.load()
for y in range(H):
    for x in range(W):
        r, g, b, a = px[x, y]
        if a and min(r, g, b) > 243:
            px[x, y] = (r, g, b, 0)
box = src.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
x0, y0, x1, _ = box
strip = src.crop((x0 - 4, y0 - 4, x1 + 4, H))
EDGE = 44  # depth of the torn band at the top, in source pixels
top = strip.crop((0, 0, strip.width, EDGE))
h = strip.height + 6
full = Image.new("RGBA", (strip.width, h), (0, 0, 0, 0))
full.paste(strip, (0, 0))
# Clear what is under the new bottom band, then lay the flipped top edge there.
full.paste(Image.new("RGBA", (strip.width, EDGE), (0, 0, 0, 0)), (0, h - EDGE))
full.alpha_composite(ImageOps.flip(top), (0, h - EDGE))

for name, k in (("dialog_box", 0.5), ("dialog_box_small", 0.3)):
    out = full.resize((round(full.width * k), round(full.height * k)), Image.LANCZOS)
    out.save("assets/ui/%s.png" % name)
    print(name, out.size)

# Name plate: the small sprite, parchment recoloured to dark walnut (gold name on it),
# the ink outline turned brass so the torn edge still reads on the dark plate.
PARCH = (224, 201, 168)
PLATE = (70, 48, 30)
RIM = (184, 143, 77)
small = Image.open("assets/ui/dialog_box_small.png").convert("RGBA")
pp = small.load()
for y in range(small.height):
    for x in range(small.width):
        r, g, b, a = pp[x, y]
        if a == 0:
            continue
        v = (r + g + b) / 3.0
        t = min(1.0, v / (sum(PARCH) / 3.0))  # 1 = parchment, 0 = ink
        pp[x, y] = tuple(int(RIM[i] + (PLATE[i] - RIM[i]) * t) for i in range(3)) + (a,)
small.save("assets/ui/dialog_name_plate.png")

# HUD panel (map: hero card): the same plate, darker and quieter, a little see-through.
HUD = (44, 34, 25)
HUD_RIM = (96, 76, 50)
hud = Image.open("assets/ui/dialog_box_small.png").convert("RGBA")
hp = hud.load()
for y in range(hud.height):
    for x in range(hud.width):
        r, g, b, a = hp[x, y]
        if a == 0:
            continue
        t = min(1.0, (r + g + b) / 3.0 / (sum(PARCH) / 3.0))
        hp[x, y] = tuple(int(HUD_RIM[i] + (HUD[i] - HUD_RIM[i]) * t) for i in range(3)) + (int(a * 0.92),)
hud.save("assets/ui/hud_panel.png")

# Preview at the sizes the game uses: map box 1232x176, fight talk 560x150.
prev = Image.new("RGB", (1300, 420), (38, 31, 24))
for name, (w, hh), pos, m in (("dialog_box", (1232, 176), (34, 20), 22), ("dialog_box_small", (560, 150), (34, 240), 13)):
    t = Image.open("assets/ui/%s.png" % name)
    # crude 9-slice with tiled edges, enough to judge the look
    tw, th = t.size
    canvas = Image.new("RGBA", (w, hh), (0, 0, 0, 0))
    mid = t.crop((m, m, tw - m, th - m))
    for yy in range(m, hh - m, mid.height):
        for xx in range(m, w - m, mid.width):
            canvas.paste(mid.crop((0, 0, min(mid.width, w - m - xx), min(mid.height, hh - m - yy))), (xx, yy))
    for xx in range(m, w - m, tw - 2 * m):
        cw = min(tw - 2 * m, w - m - xx)
        canvas.paste(t.crop((m, 0, m + cw, m)), (xx, 0))
        canvas.paste(t.crop((m, th - m, m + cw, th)), (xx, hh - m))
    for yy in range(m, hh - m, th - 2 * m):
        ch = min(th - 2 * m, hh - m - yy)
        canvas.paste(t.crop((0, m, m, m + ch)), (0, yy))
        canvas.paste(t.crop((tw - m, m, tw, m + ch)), (w - m, yy))
    for cx, cy in ((0, 0), (tw - m, 0), (0, th - m), (tw - m, th - m)):
        canvas.paste(t.crop((cx, cy, cx + m, cy + m)), (0 if cx == 0 else w - m, 0 if cy == 0 else hh - m))
    prev.paste(canvas, pos, canvas)
prev.save(".shots/dialog_box_preview.png")
