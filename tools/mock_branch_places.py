"""Mockup: the user's branch icons pasted onto real screenshots where they would go.
    python tools/mock_branch_places.py   (reads .shots/branch_places/, writes _mock.png there)"""
from PIL import Image, ImageDraw, ImageFont
D = ".shots/branch_places/"
ic = {k: Image.open(f"assets/ui/branch_{k}.png").convert("RGBA") for k in ("rationalism", "skepticism", "absurdism")}
GOLD = (240, 200, 90)
f = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 26)


def put(im, key, x, y, s):
    t = ic[key].resize((s, s), Image.LANCZOS)
    im.paste(t, (x, y), t)
    ImageDraw.Draw(im).rectangle((x - 3, y - 3, x + s + 3, y + s + 3), outline=GOLD, width=3)


shots = []
im = Image.open(D + "1_choice.png").convert("RGB")
for k, y in (("rationalism", 248), ("skepticism", 344), ("absurdism", 430)):
    put(im, k, 312, y, 64)
shots.append(("1. Выбор ветки: иконка у каждого варианта", im))
im = Image.open(D + "2_hero.png").convert("RGB")
put(im, "rationalism", 1110, 130, 110)
shots.append(("2. Полка и путь: крупно у описания ветки", im))
im = Image.open(D + "3_map.png").convert("RGB")
put(im, "rationalism", 1196, 24, 52)
shots.append(("3. Карта: значок ветки в карточке героя", im))
im = Image.open(D + "4_ending.png").convert("RGB")
put(im, "rationalism", 520, 170, 130)
shots.append(("4. Финал: крупная иконка ветки", im))
im = Image.open(D + "5_menu.png").convert("RGB")
for k, y, dim in (("rationalism", 340, False), ("skepticism", 402, False), ("absurdism", 462, True)):
    put(im, k, 4, y, 40)
shots.append(("5. Меню, концовки: значок у каждой ветки", im))

w, h = 1280, 720
sheet = Image.new("RGB", (w * 2 + 30, 3 * (h + 50) + 10), (18, 14, 10))
d = ImageDraw.Draw(sheet)
for i, (lab, im) in enumerate(shots):
    x, y = 10 + (i % 2) * (w + 10), 10 + (i // 2) * (h + 50)
    d.text((x, y), lab, fill=GOLD, font=f)
    sheet.paste(im, (x, y + 40))
sheet.resize((sheet.width * 2 // 3, sheet.height * 2 // 3), Image.LANCZOS).save(D + "_mock.png")
