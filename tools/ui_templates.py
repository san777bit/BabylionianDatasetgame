"""Size/9-slice templates for the UI artist: assets/ui/templates/{name}.png at 1x.

Each template is the sprite's exact game size: grey body, red lines = 9-slice margins
(corners keep their size, edges stretch along one axis, centre stretches both ways),
dashed = text/content area. Draw over it at 2x and export at 1x into assets/ui/.
Sizes here must match design/UI_ART_SPRITES.md and src/ui/ui_skin.gd.

    python tools/ui_templates.py [--out assets/ui/templates]
"""
import argparse
import os

from PIL import Image, ImageDraw

M = 12  # default 9-slice margin (UISkin.DEFAULT_MARGIN)
# name: (w, h, margin or 0 for no 9-slice, content pad)
SPRITES = {
    "menu_book_bg": (1280, 720, 0, 0), "menu_title_plate": (460, 150, 0, 0), "menu_art": (520, 560, 0, 0),
    "menu_panel": (640, 420, 24, 24), "menu_btn": (300, 48, M, M), "ui_check_off": (28, 28, 0, 0), "ui_check_on": (28, 28, 0, 0),
    "battle_btn_sword": (210, 64, M, M), "battle_btn_shield": (210, 64, M, M), "battle_btn_fire": (210, 64, M, M),
    "battle_sub_btn": (182, 64, M, M),
    "icon_argument": (32, 32, 0, 0), "icon_question": (32, 32, 0, 0), "icon_provoke": (32, 32, 0, 0),
    "icon_alibi": (32, 32, 0, 0), "icon_rethink": (32, 32, 0, 0),
    "battle_shelf": (468, 134, 0, 0),
    "battle_book_noise": (84, 110, M, 6), "battle_book_common": (84, 110, M, 6), "battle_book_strong": (84, 110, M, 6),
    "battle_book_rare": (84, 110, M, 6), "battle_book_empty": (84, 110, M, 6), "battle_book_selected": (84, 110, M, 6),
    "battle_book_burn": (84, 110, M, 6),
    "battle_hp_frame": (300, 14, 6, 0), "battle_hp_fill_hero": (300, 14, 6, 0), "battle_hp_fill_enemy": (300, 14, 6, 0),
    "intent_attack": (48, 48, 0, 0), "intent_heavy": (48, 48, 0, 0), "intent_windup": (48, 48, 0, 0),
    "intent_shield": (48, 48, 0, 0), "intent_purge": (48, 48, 0, 0), "intent_reshuffle": (48, 48, 0, 0),
    "intent_game": (48, 48, 0, 0),
    "status_stun": (24, 24, 0, 0), "status_irritate": (24, 24, 0, 0), "status_double": (24, 24, 0, 0),
    "status_advantage": (24, 24, 0, 0), "status_shield": (24, 24, 0, 0),
    "battle_tip_box": (444, 90, M, 10),
    "dialog_box": (680, 168, 24, 24), "dialog_name_plate": (220, 44, M, 8), "dialog_next": (24, 24, 0, 0),
    "dialog_choice_btn": (260, 44, M, M),
}


def template(w: int, h: int, m: int, pad: int) -> Image.Image:
    img = Image.new("RGBA", (w, h), (120, 110, 95, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, h - 1], outline=(40, 30, 20, 255))
    if m:
        for x in (m, w - 1 - m):
            d.line([x, 0, x, h], fill=(220, 40, 40, 255))
        for y in (m, h - 1 - m):
            d.line([0, y, w, y], fill=(220, 40, 40, 255))
    if pad and pad != m:
        for x in range(pad, w - pad, 6):
            d.point([(x, pad), (x, h - 1 - pad)], fill=(30, 60, 200, 255))
        for y in range(pad, h - pad, 6):
            d.point([(pad, y), (w - 1 - pad, y)], fill=(30, 60, 200, 255))
    return img


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/ui/templates")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for name, (w, h, m, pad) in SPRITES.items():
        template(w, h, m, pad).save(os.path.join(args.out, name + ".png"))
    print(len(SPRITES), "templates ->", args.out)


if __name__ == "__main__":
    main()
