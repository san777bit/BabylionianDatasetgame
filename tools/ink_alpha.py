"""Turn generated ink art (dark ink on a white/paper background) into game splats.

Output: white RGB + alpha from ink darkness, square, trimmed to the ink with a margin,
512 px, saved as assets/vfx/ink_splat_{i}.png (the arena tints them by side colour).

    python tools/ink_alpha.py in1.png in2.png ... [--out assets/vfx] [--start 0] [--size 512]
"""
import argparse
import os

import numpy as np
from PIL import Image


def convert(src: str, size: int) -> Image.Image:
    img = Image.open(src).convert("RGB")
    a = np.asarray(img).astype(np.float32) / 255.0
    lum = 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]
    # Paper level = bright percentile (not pure white in generated images); ink = darkest.
    paper = np.percentile(lum, 90)
    ink = np.percentile(lum, 1)
    alpha = np.clip((paper - lum) / max(1e-3, paper - ink), 0.0, 1.0)
    alpha[alpha < 0.06] = 0.0  # paper grain and noise
    alpha = alpha ** 0.8
    ys, xs = np.nonzero(alpha > 0.05)
    if len(xs) == 0:
        raise SystemExit(f"{src}: no ink found")
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    side = int(max(x1 - x0, y1 - y0) * 1.08) + 2
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    out = np.zeros((side, side), np.float32)
    sx0, sy0 = cx - side // 2, cy - side // 2
    for oy in range(side):
        yy = sy0 + oy
        if 0 <= yy < alpha.shape[0]:
            lo, hi = max(0, sx0), min(alpha.shape[1], sx0 + side)
            out[oy, lo - sx0:hi - sx0] = alpha[yy, lo:hi]
    rgba = np.zeros((side, side, 4), np.uint8)
    rgba[..., :3] = 255
    rgba[..., 3] = (out * 255).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA").resize((size, size), Image.LANCZOS)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("--out", default="assets/vfx")
    ap.add_argument("--start", type=int, default=0)
    ap.add_argument("--size", type=int, default=512)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for i, src in enumerate(args.inputs):
        dst = os.path.join(args.out, f"ink_splat_{args.start + i}.png")
        convert(src, args.size).save(dst)
        print(dst)


if __name__ == "__main__":
    main()
