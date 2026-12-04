"""Make a generated texture seamless (cross-fade with a half-offset copy, one axis at a time).

    python3 tools/make_tileable.py tex_wood_planks [--size 512] [--crop 0.8]

Reads art_work/<name>/image.png, writes art_work/<name>/tex.png. The game copy still goes through
tools/postprocess.py (palette + chunky pixels) as the last step.
"""
import argparse
import os

from PIL import Image, ImageChops

from _env import WORK


def ramp(n, horizontal):
    # weight of the shifted copy: 1 at the edges, 0 in the middle band
    m = Image.new("L", (n, 1) if horizontal else (1, n))
    for i in range(n):
        d = abs(i / (n - 1) - 0.5) * 2  # 0 centre .. 1 edge
        t = min(1.0, max(0.0, (d - 0.45) / 0.55))
        t = t * t * (3 - 2 * t)
        m.putpixel((i, 0) if horizontal else (0, i), int(t * 255))
    return m


def tileable(img):
    w, h = img.size
    sx = ImageChops.offset(img, w // 2, 0)
    img = Image.composite(sx, img, ramp(w, True).resize((w, h)))
    sy = ImageChops.offset(img, 0, h // 2)
    return Image.composite(sy, img, ramp(h, False).resize((w, h)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("--size", type=int, default=512)
    ap.add_argument("--crop", type=float, default=1.0, help="keep this central fraction first")
    a = ap.parse_args()
    img = Image.open(os.path.join(WORK, a.name, "image.png")).convert("RGB")
    if a.crop < 1:
        w, h = img.size
        cw, ch = int(w * a.crop), int(h * a.crop)
        img = img.crop(((w - cw) // 2, (h - ch) // 2, (w + cw) // 2, (h + ch) // 2))
    img = img.resize((a.size, a.size), Image.LANCZOS)
    out = os.path.join(WORK, a.name, "tex.png")
    tileable(img).save(out)
    print("tileable:", out)


if __name__ == "__main__":
    main()
