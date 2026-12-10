#!/usr/bin/env python3
"""The README's pictures, from frames the game renders itself.

    godot --path . --resolution 1280x720 -- --docs=DIR                       # before/after pairs
    godot --path . --resolution 1280x720 --write-movie DIR/f.png --fixed-fps 20 -- --gif   # every other frame is kept
    python tools/make_docs.py DIR

Writes docs/compare_*.jpg (each pair side by side, labelled), docs/maze.jpg, and
docs/preview.gif. The GIF uses one palette for every frame and Floyd-Steinberg dithering,
so the dark gradients don't break into bands the way per-frame palettes did.
"""
import glob
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

DOCS = pathlib.Path(__file__).resolve().parent.parent / "docs"
PAIRS = {"scatter": ("Off", "On"), "wet": ("Dry", "Wet"), "ssr": ("Off", "On")}


def label(im, text):
    d = ImageDraw.Draw(im)
    try:
        f = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 26)
    except OSError:
        f = ImageFont.load_default()
    d.rectangle([0, 0, d.textlength(text, font=f) + 24, 42], fill=(0, 0, 0))
    d.text((12, 7), text, font=f, fill=(235, 235, 235))


def pairs(src):
    for k, (a, b) in PAIRS.items():
        ims = [Image.open(src / f"{k}_{s}.png").convert("RGB").resize((800, 450), Image.LANCZOS) for s in ("off", "on")]
        out = Image.new("RGB", (1608, 450), (0, 0, 0))
        for i, (im, t) in enumerate(zip(ims, (a, b))):
            label(im, t)
            out.paste(im, (i * 808, 0))
        out.save(DOCS / f"compare_{k}.jpg", quality=88)
    top = Image.open(src / "maze_top.png").convert("RGB")
    w, h = top.size
    top.crop(((w - h) // 2, 0, (w + h) // 2, h)).resize((540, 540), Image.LANCZOS).save(DOCS / "maze.jpg", quality=88)


def gif(src):
    W, H = 560, 315
    frames = [Image.open(f).convert("RGB").resize((W, H), Image.LANCZOS) for f in sorted(glob.glob(str(src / "f[0-9]*.png")))[::2]]
    # One palette from a strip of frames across the whole clip, dark and lit alike
    strip = Image.new("RGB", (W, H * 8))
    for i in range(8):
        strip.paste(frames[i * (len(frames) - 1) // 7], (0, H * i))
    pal = strip.quantize(colors=255, method=Image.Quantize.MEDIANCUT)
    out = [f.quantize(palette=pal, dither=Image.Dither.FLOYDSTEINBERG) for f in frames]
    out[0].save(DOCS / "preview.gif", save_all=True, append_images=out[1:], duration=100, loop=0, optimize=False)
    print(f"preview.gif  {len(out)} frames, {(DOCS / 'preview.gif').stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    src = pathlib.Path(sys.argv[1])
    if (src / "scatter_on.png").exists():
        pairs(src)
    if glob.glob(str(src / "f[0-9]*.png")):
        gif(src)
