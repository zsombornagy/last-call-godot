#!/usr/bin/env python3
"""Chalk writing on the walls, half washed down by the rain. Needs numpy and Pillow.

Each piece is written by hand in Rock Salt (tools/fonts), a letter at a time with a
wobble, then scuffed by the brick it was dragged over, worn away in streaks by the rain
and run down the wall below itself in milky drips. Output: art/chalk/*.png, white with
alpha, applied as decals. Deterministic.
"""
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "chalk"
FONT = ROOT / "tools" / "fonts" / "RockSalt-Regular.ttf"
PX = 150            # font size; the decals are sized from the image at 400 px a metre

PIECES = {
    "dont_pick_up": "DON'T PICK UP",
    "comes_back": "IT ALWAYS COMES BACK",
    "someone": "SOMEONE HAS\nTO ANSWER",
    "was_here": "I WAS HERE\n28 NOV",
    "which_way": "WHICH WAY\nDID I COME",
    "tally": "|11",       # Hanna Oh, a mark a day since 28 November
    "passage": "|9\nIT ALWAYS COMES BACK",
}


def blur(a, r):
    im = Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), dtype=np.float64) / 255


def smooth_noise(rng, shape, rx, ry):
    """Noise with features about rx by ry pixels, scaled to 0..1."""
    small = rng.random((max(2, shape[0] // ry + 3), max(2, shape[1] // rx + 3)))
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((shape[1] + 3 * rx, shape[0] + 3 * ry), Image.BICUBIC)
    a = np.asarray(im, dtype=np.float64)[ry:ry + shape[0], rx:rx + shape[1]] / 255
    return (a - a.min()) / (a.max() - a.min() + 1e-9)


def write(rng, text):
    """Lay the writing out by hand: each letter turned, nudged and sized a little
    differently, lines drifting off level. Tally marks (`|n`) are drawn stroke by stroke."""
    font = ImageFont.truetype(str(FONT), PX)
    lines = text.split("\n")
    w = int(max(len(l) for l in lines) * PX * 0.82 + PX)
    h = int(len(lines) * PX * 1.35 + PX * 1.2)
    img = Image.new("L", (w, h))
    right = 0
    y = PX * 0.3
    for line in lines:
        x = PX * 0.3 + rng.uniform(0, PX * 0.3)
        slope = rng.uniform(-0.04, 0.04)
        if line.startswith("|"):
            n = int(line[1:])
            for k in range(n):
                if k % 5 == 4:
                    # The fifth mark strikes through the four before it
                    x0 = x - PX * 0.68
                    a = (x0, y + PX * 0.75 + rng.uniform(-8, 8))
                    b = (x + PX * 0.06, y + PX * 0.2 + rng.uniform(-8, 8))
                    ImageDraw.Draw(img).line([a, b], fill=255, width=int(PX * 0.07))
                    x += PX * 0.32
                    continue
                top = y + PX * 0.12 + rng.uniform(-6, 6) + slope * x
                ImageDraw.Draw(img).line([(x + rng.uniform(-5, 5), top), (x + rng.uniform(-9, 9), top + PX * 0.82 + rng.uniform(-8, 8))], fill=255, width=int(PX * rng.uniform(0.06, 0.08)))
                x += PX * rng.uniform(0.15, 0.2)
        else:
            for ch in line:
                if ch == " ":
                    x += PX * rng.uniform(0.38, 0.5)
                    continue
                s = rng.uniform(0.9, 1.1)
                f = ImageFont.truetype(str(FONT), int(PX * s))
                box = f.getbbox(ch)
                gw, gh = box[2] + 20, int(PX * 1.9)
                g = Image.new("L", (gw, gh))
                ImageDraw.Draw(g).text((10, 0), ch, font=f, fill=255)
                g = g.rotate(rng.uniform(-6, 6), resample=Image.BICUBIC, center=(gw / 2, gh / 2))
                img.paste(255, (int(x), int(y + slope * x + rng.uniform(-6, 6))), g)
                x += box[2] * rng.uniform(0.86, 0.98)
        right = max(right, x)
        y += PX * 1.35
    a = np.asarray(img, dtype=np.float64) / 255
    rows = np.where(a.max(1) > 0)[0]
    a = a[:, : int(right + PX * 0.3)]
    return a[: rows.max() + int(PX * 0.25)] if len(rows) else a


def chalk(rng, ink):
    """Scuff, wash and run the writing, and give it room below to run into."""
    h, w = ink.shape
    run_room = int(h * 0.7)
    a = np.zeros((h + run_room, w))
    a[:h] = ink
    shape = a.shape
    # Dragged over rough brick: the chalk catches on the high spots and skips the pits
    grain = blur(rng.random(shape), 0.9)
    grain = (grain - grain.mean()) / grain.std()
    tooth = np.clip(grain * 0.45 + 0.75, 0, 1)
    pressure = 0.6 + 0.4 * smooth_noise(rng, shape, 90, 60)
    c = a * tooth * pressure
    # The rain wears it away in vertical streaks and blotches; some of it nearly gone
    streaks = smooth_noise(rng, shape, 6, 140)
    blotch = smooth_noise(rng, shape, 160, 120)
    wash = np.clip(0.32 + 0.95 * blotch * (0.45 + 0.75 * streaks), 0.2, 1.0)
    c = c * wash
    # What it washes off runs down the wall below: each column of the wall drains at
    # its own rate, a few in long thin dribbles
    decay = np.where(rng.random(w) < 0.22, rng.uniform(0.994, 0.999, w), rng.uniform(0.96, 0.99, w))
    decay = blur(decay[None, :].repeat(3, 0), 1.2)[1]
    run = np.zeros_like(c)
    acc = np.zeros(w)
    for y in range(shape[0]):
        acc = np.maximum(c[y] * 0.7, acc * decay)
        run[y] = acc
    run = blur(run, 1.4) * (0.55 + 0.45 * smooth_noise(rng, shape, 4, 50))
    out = np.maximum(c, run * 0.62)
    out = np.clip(out * 1.15, 0, 1)
    # Trim the runs where they have faded out
    rows = np.where(out.max(1) > 0.03)[0]
    return out[: rows.max() + 1]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for i, (name, text) in enumerate(PIECES.items()):
        rng = np.random.default_rng(1000 + i)
        a = chalk(rng, write(rng, text))
        rgba = np.zeros(a.shape + (4,), np.uint8)
        rgba[..., :3] = (236, 236, 228)
        rgba[..., 3] = (a * 255).astype(np.uint8)
        Image.fromarray(rgba).save(OUT / f"{name}.png", optimize=True)
        print(f"{name}.png  {a.shape[1]}x{a.shape[0]}")


if __name__ == "__main__":
    main()
