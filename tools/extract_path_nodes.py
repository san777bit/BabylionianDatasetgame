"""Cut the seven node circles out of the recolored path trees for the Paths screen.

Input:  assets/ui/paths/tree_{open|locked}_{branch}.png (from tools/recolor_paths.py)
Output: assets/ui/paths/nodes/{branch}_{slot}_{open|locked}.png
        assets/ui/paths/layout.json: node centres and radius in the open tree (rationalism),
        the screen draws the lines itself.

Slots follow data/paths.json: top, a1 (left), b1 (right), evo, a2 (left), b2 (right), queen.
Run after recolor_paths.py: python -X utf8 tools/extract_path_nodes.py
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/ui/paths"
OUT = SRC / "nodes"
BRANCHES = ["rationalism", "skepticism", "absurdism"]
PAD = 3


def blobs(img: Image.Image) -> list:
    """Node circles: opaque, coloured (or dark) pixels; the thin light lines are left out."""
    a = np.asarray(img.convert("RGBA")).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3]
    mx, mn = rgb.max(-1), rgb.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1)
    # Silver nodes are grey: take dark-or-saturated opaque pixels, not the near-white lines and glyphs.
    mask = (al > 128) & ((sat > 0.25) | (mx < 170))
    mask = ndimage.binary_closing(mask, iterations=3)
    mask = ndimage.binary_fill_holes(mask)
    lab, _ = ndimage.label(mask)
    out = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        h, w = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
        if h * w < 300:
            continue
        out.append({"cx": sl[1].start + w / 2, "cy": sl[0].start + h / 2, "w": w, "h": h, "mask": lab == i + 1})
    return out


def slots(bs: list) -> dict:
    """Order by height: top, the first pair (left a1, right b1), evo, the second pair, queen."""
    bs = sorted(bs, key=lambda b: b["cy"])
    if len(bs) != 7:
        raise SystemExit("ожидалось 7 узлов, найдено %d" % len(bs))
    p1 = sorted(bs[1:3], key=lambda b: b["cx"])
    p2 = sorted(bs[4:6], key=lambda b: b["cx"])
    return {"top": bs[0], "a1": p1[0], "b1": p1[1], "evo": bs[3], "a2": p2[0], "b2": p2[1], "queen": bs[6]}


def cut(img: Image.Image, b: dict) -> Image.Image:
    m = ndimage.binary_dilation(b["mask"], iterations=2)
    rgba = np.asarray(img.convert("RGBA")).copy()
    rgba[..., 3] = np.where(m, rgba[..., 3], 0)
    r = max(b["w"], b["h"]) / 2 + PAD
    box = (int(b["cx"] - r), int(b["cy"] - r), int(b["cx"] + r), int(b["cy"] + r))
    return Image.fromarray(rgba).crop(box)


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    OUT.mkdir(parents=True, exist_ok=True)
    layout = None
    for br in BRANCHES:
        for state in ["open", "locked"]:
            img = Image.open(SRC / f"tree_{state}_{br}.png")
            s = slots(blobs(img))
            for slot, b in s.items():
                cut(img, b).save(OUT / f"{br}_{slot}_{state}.png")
            if layout is None and state == "open":
                layout = {"size": [img.width, img.height],
                          "nodes": {k: [round(v["cx"]), round(v["cy"]), round(max(v["w"], v["h"]) / 2)] for k, v in s.items()}}
    (SRC / "layout.json").write_text(json.dumps(layout, ensure_ascii=False, indent=1), encoding="utf-8")
    print("узлы:", len(list(OUT.glob("*.png"))), "layout:", layout["nodes"])


if __name__ == "__main__":
    main()
