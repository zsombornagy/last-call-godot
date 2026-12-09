#!/usr/bin/env python3
"""Missing posters, and the sticker on the payphone. Needs numpy and Pillow.

Each poster is one image: photocopied paper, MISSING, a photo of the person, their name
and when they were last seen, and tear-off tabs with a number, most of them taken. The
rain has been at them: water stains, ink run down from the letters, the paper cockled.

The photos are drawn, not photographed: a head and shoulders lit from one side, put
through a cheap copier until only the shapes of a face are left, which is what a photo on
a poster in the rain looks like anyway. Nobody real is pictured.

Output: art/posters/*.png at 2000 px a metre (a poster is 0.42 x 0.6 m). Deterministic.
"""
import pathlib
import textwrap
import zlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "posters"
MEDIUM = str(ROOT / "fonts" / "BarlowCondensed-Medium.ttf")
LIGHT = str(ROOT / "fonts" / "BarlowCondensed-Light.ttf")
W, H = 840, 1200

# Everyone who answered the phone, newest first. Keep in step with Alley.ANSWERED.
# face: hair style, hair tone (0 black .. 1 grey), glasses, face width, age (stain)
PEOPLE = {
    "hanna_oh": dict(name="HANNA OH", pron="HER", seen="28 November", hair="long", tone=0.12, glasses=False, wide=0.93, age=0.0),
    "peter_lang": dict(name="PETER LANG", pron="HIM", seen="19 August 2023", hair="receding", tone=0.45, glasses=True, wide=1.06, age=0.3),
    "mina_seo": dict(name="MINA SEO", pron="HER", seen="3 March 2019", hair="long", tone=0.08, glasses=False, wide=0.94, age=0.55),
    "anna_reyes": dict(name="ANNA REYES", pron="HER", seen="11 January 2016", hair="bob", tone=0.2, glasses=True, wide=0.97, age=0.75),
    # Whoever answers on the night you play: his posters go up from the second night
    "alex_moran": dict(name="ALEX MORAN", pron="HIM", seen="9 December", hair="short", tone=0.3, glasses=False, wide=1.02, age=0.0),
    "david_park": dict(name="DAVID PARK", pron="HIM", seen="2 October 2012", hair="side", tone=0.12, glasses=False, wide=1.03, age=0.95),
}

STREET = "using the payphone on this street."
POSTERS = {
    # The alley: the caller's own posters by the phone, the others further off
    "hanna_oh_sister": ("hanna_oh", "late at night, using the payphone on this street.", "She told her sister it kept ringing, and that someone had to answer it."),
    "hanna_oh_phone": ("hanna_oh", "late at night, using the payphone on this street.", ""),
    "alex_moran_phone": ("alex_moran", "late at night, using the payphone on this street.", ""),
    "peter_lang_inn": ("peter_lang", "near the inn.", "Please call. We just want to know."),
    "mina_seo_work": ("mina_seo", "on her way home from work.", ""),
    # The maze
    **{f"{k}_street": (k, STREET, "") for k in PEOPLE},
}


def blur(a, r):
    im = Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), dtype=np.float64) / 255


def smooth(rng, shape, scale):
    small = rng.random((shape[0] // scale + 3, shape[1] // scale + 3))
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((shape[1] + 3 * scale, shape[0] + 3 * scale), Image.BICUBIC)
    return np.asarray(im, dtype=np.float64)[scale:scale + shape[0], scale:scale + shape[1]] / 255


def soft(d, edge):
    """0 outside, 1 inside, for a signed distance d (negative inside)."""
    return np.clip(0.5 - d / edge, 0, 1)


def portrait(rng, p, w=320, h=400):
    """Head and shoulders, lit from the upper left, in greys: a passport-style photo."""
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float64)
    u = (xs - w / 2) / (w / 2)               # -1 .. 1 across
    v = (ys - h * 0.40) / (w / 2)            # 0 about the eyes
    wide = p["wide"]
    img = 0.7 - 0.06 * v - 0.07 * u           # plain backdrop, lighter behind the lit side

    # Hair that falls behind the shoulders goes on first
    hair_back, hair_front, tone = _hair(rng, p, u, v, w, h)
    img = img * (1 - hair_back) + hair_back * tone

    # Shoulders: broad and rounded, a dark knit with soft folds
    top = 0.6 + 0.09 * (np.abs(u) / 0.6) ** 2 + 1.6 * np.clip(np.abs(u) - 0.68, 0, None) ** 1.6
    body = soft(top - v, 0.03)
    fold = 0.03 * np.sin(u * 7 + v * 4 + 1.0) * soft(0.45 - np.abs(u), 0.3)
    cloth = 0.16 + 0.05 * (1 - u) + fold - 0.04 * np.clip(v - 0.75, 0, 1) + 0.04 * soft(np.abs(np.abs(u) - 0.5) - 0.06, 0.15) * soft(v - 0.78, 0.1)
    img = img * (1 - body) + body * cloth
    # Neck: tapering into the shoulders, in the jaw's shadow, darker on the far side
    nw = (0.16 + 0.06 * np.clip((v - 0.45) / 0.25, 0, 1) ** 2) * wide
    neck = soft(np.abs(u) - nw, 0.04) * soft(0.3 - v, 0.02) * soft(v - (top + 0.04), 0.03)
    nshade = 0.44 - 0.14 * soft(0.5 - v, 0.1) - 0.13 * np.clip(u / 0.15, 0, 1)
    img = img * (1 - neck) + neck * nshade
    # The edge of a collar around the base of the neck
    col = soft(np.abs(v - (0.6 + 0.35 * np.abs(u))) - 0.018, 0.02) * soft(np.abs(u) - 0.24, 0.03)
    img = img * (1 - col * 0.6) + col * 0.6 * 0.5

    # Head: egg-shaped, narrower at the chin, lit from the upper left
    cy, ry, rx0 = -0.06, 0.47, 0.345 * wide
    yy = (v - cy) / ry
    rx = rx0 * (1 - 0.2 * np.clip(yy, 0, 1) ** 2)
    x = u / rx
    r2 = x * x + yy * yy
    head = soft(np.sqrt(r2) - 1, 0.03)
    nz = np.sqrt(np.clip(1 - r2, 0, 1))
    lam = np.clip(-0.5 * x - 0.35 * yy + 0.8 * nz, 0, 1)
    skin = 0.22 + 0.62 * lam ** 1.2
    # Ears, just showing
    for s in (-1, 1):
        ear = soft(np.hypot((u - s * rx0 * 0.97) / 0.055, (v - cy - 0.02) / 0.1) - 1, 0.25)
        img = img * (1 - ear) + ear * (0.5 if s < 0 else 0.32)
    img = img * (1 - head) + head * skin
    # Cheekbones catch the light; the far cheek and the temples fall away
    img += head * 0.06 * soft(np.hypot((u + 0.17 * wide) / 0.1, (v - cy - 0.06) / 0.06) - 1, 0.8)
    img -= head * 0.07 * soft(np.hypot((u - 0.24 * wide) / 0.08, (v - cy - 0.1) / 0.14) - 1, 0.9)
    ey = cy - 0.02
    for s in (-1, 1):
        ex = s * 0.135 * wide
        # The socket: the darkest, softest thing in a face lit from above
        sock = soft(np.hypot((u - ex) / 0.105, (v - ey + 0.008) / 0.062) - 1, 0.7) * head
        img -= sock * (0.2 if s > 0 else 0.15)
        eye = soft(np.hypot((u - ex) / 0.055, (v - ey) / 0.02) - 1, 0.5) * head
        img = img * (1 - eye * 0.7) + eye * 0.7 * 0.12
        glint = soft(np.hypot(u - ex + 0.012, v - ey + 0.005) - 0.008, 0.006) * head
        img += glint * 0.25
        brow = soft(np.abs(v - (ey - 0.075 + 0.025 * ((u - ex) / 0.09) ** 2)) - 0.013, 0.012) * soft(np.abs(u - ex) - 0.085, 0.03) * head
        img = img * (1 - brow * 0.8) + brow * 0.8 * (0.1 + 0.4 * p["tone"])
        if p["glasses"]:
            rim = soft(np.abs(np.hypot((u - ex) / 0.095, (v - ey) / 0.062) - 1) - 0.07, 0.06)
            img = img * (1 - rim * 0.85) + rim * 0.85 * 0.1
    if p["glasses"]:
        bridge = soft(np.abs(v - ey + 0.01) - 0.007, 0.006) * soft(np.abs(u) - 0.045, 0.01)
        img = img * (1 - bridge) + bridge * 0.1
    # Nose: lit ridge, shaded far side, a dark underside and nostrils
    ridge = soft(np.abs(u + 0.012) - 0.018, 0.02) * soft(v - (cy + 0.14), 0.03) * soft((cy + 0.0) - v, 0.03) * head
    img += ridge * 0.05
    side = soft(np.abs(u - 0.03) - 0.025, 0.03) * soft(v - (cy + 0.16), 0.03) * soft((cy + 0.02) - v, 0.04) * head
    img -= side * 0.12
    under = soft(np.hypot(u / 0.06, (v - cy - 0.17) / 0.022) - 1, 0.5) * head
    img -= under * 0.2
    # Mouth: the line between the lips, the lower lip lit, a shadow under it
    my = cy + 0.27
    line = soft(np.abs(v - my - 0.01 * (u / 0.08) ** 2) - 0.006, 0.01) * soft(np.abs(u) - 0.08, 0.025) * head
    img = img * (1 - line * 0.8) + line * 0.8 * 0.13
    img += soft(np.hypot(u / 0.06, (v - my - 0.025) / 0.013) - 1, 0.6) * head * 0.04
    img -= soft(np.hypot(u / 0.09, (v - my - 0.065) / 0.025) - 1, 0.7) * head * 0.07
    # The jaw's edge on the far side, and its shadow on the neck
    img -= head * soft(0.4 - x, 0.5) * 0.06

    img = img * (1 - hair_front) + hair_front * tone_map(tone, u, v, rng, w, h)
    return np.clip(img, 0, 1)


def tone_map(tone, u, v, rng, w, h):
    """Hair's light: a sheen across the crown and strands running down through it."""
    strands = blur(np.repeat(smooth(rng, (h // 8 + 1, w), 2), 8, 0)[:h], 1.2)
    return tone + 0.1 * soft(np.hypot((u + 0.1) / 0.25, (v + 0.42) / 0.09) - 1, 0.8) + 0.07 * (strands - 0.5)


def _hair(rng, p, u, v, w, h):
    """The hair as a mass, less the window of the face. Returns the part behind the
    shoulders, the part in front, and its tone."""
    cy, ry, rx0 = -0.06, 0.47, 0.345 * p["wide"]
    style = p["hair"]
    # [width, height, lowest it reaches, hairline at the middle, how much the hairline rises to the sides]
    k_w, k_h, bottom, line, rise = {
        "short": (1.06, 1.06, cy - 0.04, cy - 0.31, -0.06),
        "side": (1.08, 1.07, cy - 0.02, cy - 0.32, -0.04),
        "receding": (1.04, 1.03, cy + 0.0, cy - 0.41, -0.12),
        "bob": (1.24, 1.1, cy + 0.34, cy - 0.2, 0.0),
        "long": (1.22, 1.1, cy + 1.0, cy - 0.3, 0.06),
    }[style]
    jitter = (smooth(rng, (1, w), 10)[0][None, :] - 0.5) * 0.03
    hx = u / (rx0 * k_w)
    hy = (v - cy + 0.03) / (ry * k_h)
    mass = soft(np.sqrt(hx * hx + hy * hy) - 1, 0.04)
    if style in ("bob", "long"):
        # Falls straight from the widest point
        mass = np.maximum(mass, soft(np.abs(u) - rx0 * k_w * (1 - 0.06 * np.clip(v - cy, 0, None)), 0.04) * soft(cy - 0.02 - v + 0.0, 0.04) * 0 + soft(np.abs(u) - rx0 * k_w, 0.04) * soft(v - bottom, 0.06) * (v > cy))
    mass *= soft(v - (bottom + jitter * 4), 0.06)
    if style == "long":
        # Thins towards the ends
        mass *= soft(np.abs(u) - rx0 * k_w * (1 - 0.18 * np.clip(v - cy - 0.3, 0, 1)), 0.05)
    if style == "side":
        line_u = line + 0.05 * np.clip(u / rx0 + 0.2, 0, 1.2)
    else:
        line_u = line - rise * (u / rx0) ** 2
    line_u = line_u + jitter
    yy = (v - cy) / ry
    rx = rx0 * (1 - 0.2 * np.clip(yy, 0, 1) ** 2)
    face = soft(np.hypot(u / (rx * 0.93), yy / 0.98) - 1, 0.05) * soft(line_u - v, 0.035)
    if style in ("short", "side", "receding"):
        face = np.maximum(face, soft(np.hypot(u / rx, yy) - 1, 0.04) * soft(cy - 0.12 - v, 0.04) * 0)
    front = np.clip(mass - face, 0, 1)
    back = mass * soft(v - (cy + 0.3), 0.05) * (1.0 if style == "long" else 0.0)
    tone = 0.05 + 0.6 * p["tone"]
    return back, front, tone


def photocopy(rng, img):
    """A copy of a copy: contrast crushed, toner grain, a streak from the drum."""
    img = blur(img, 2.2)
    img = np.clip((img - 0.25) * 1.8, 0, 1) ** 1.2
    img += (blur(rng.random(img.shape), 0.8) - 0.5) * 0.22
    streak = smooth(rng, (1, img.shape[1]), 3)[0]
    img -= (streak > 0.86) * 0.12
    return np.clip(img, 0, 1)


def wrap(draw, text, font, width):
    words, lines, cur = text.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if draw.textlength(t, font=font) <= width:
            cur = t
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def centred(draw, y, lines, font, fill, gap):
    for l in lines:
        w = draw.textlength(l, font=font)
        draw.text(((W - w) / 2, y), l, font=font, fill=fill)
        y += font.size + gap
    return y


def poster(key, who, where, extra):
    p = PEOPLE[who]
    rng = np.random.default_rng(zlib.crc32(key.encode()))
    face_rng = np.random.default_rng(zlib.crc32(who.encode()))      # same photo on every copy
    ink = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(ink)
    y = centred(d, 36, ["MISSING"], ImageFont.truetype(MEDIUM, 176), 255, 0)
    # The photo
    photo = photocopy(face_rng, portrait(face_rng, p))
    ph = Image.fromarray((photo * 255).astype(np.uint8))
    px, py = (W - ph.width) // 2, y + 26
    photo_box = (px, py, px + ph.width, py + ph.height)
    y = py + ph.height + 26
    y = centred(d, y, [p["name"]], ImageFont.truetype(MEDIUM, 84), 255, 6)
    y = centred(d, y, [f"HAVE YOU SEEN {p['pron']}?"], ImageFont.truetype(MEDIUM, 48), 255, 18)
    body = ImageFont.truetype(LIGHT, 40)
    y = centred(d, y, wrap(d, f"Last seen {p['seen']}, {where}", body, W - 140), body, 255, 4)
    if extra:
        y = centred(d, y + 12, wrap(d, extra, body, W - 160), body, 255, 4)
    # Tear-off tabs along the bottom, most of them taken
    tab_top = H - 190
    tabs = 9
    tw = (W - 40) / tabs
    taken = rng.random(tabs) < 0.65
    number = "010-%04d-%04d" % (rng.integers(0, 9999), rng.integers(0, 9999))
    small = ImageFont.truetype(MEDIUM, 30)
    for i in range(tabs):
        if taken[i]:
            continue
        t = Image.new("L", (175, int(tw)), 0)
        ImageDraw.Draw(t).text((8, (tw - 30) / 2 - 4), number, font=small, fill=255)
        t = t.rotate(90, expand=True)
        ink.paste(255, (int(20 + i * tw), tab_top + 8), t)
    a = np.asarray(ink, dtype=np.float64) / 255
    # Ink run: the letters bleed a little downward where the rain got them
    run = np.zeros_like(a)
    acc = np.zeros(W)
    decay = np.clip(0.9 + 0.08 * smooth(rng, (1, W), 6)[0], 0, 0.985)
    for r in range(H):
        acc = np.maximum(a[r], acc * decay)
        run[r] = acc
    a = np.maximum(a, blur(run, 1.0) * 0.25 * smooth(rng, a.shape, 40))

    # Paper: off-white, yellowing with age, cockled and stained
    age = p["age"]
    paper = np.array([0.9, 0.89, 0.85]) - np.array([0.04, 0.06, 0.14]) * age
    shade = 0.9 + 0.1 * smooth(rng, (H, W), 120) - 0.06 * blur(smooth(rng, (H, W), 25), 6)
    stain = np.clip((smooth(rng, (H, W), 60) - 0.6) * 3, 0, 1) * (0.15 + 0.4 * age)
    rgb = paper[None, None, :] * shade[..., None] * (1 - stain[..., None] * np.array([0.12, 0.16, 0.25]))
    rgb *= 0.97 + 0.03 * blur(rng.random((H, W)), 1.0)[..., None]       # fibre
    # The photo goes on before the ink, toned like the copy it is
    pr = rgb[photo_box[1]:photo_box[3], photo_box[0]:photo_box[2]]
    rgb[photo_box[1]:photo_box[3], photo_box[0]:photo_box[2]] = pr * (0.1 + 0.9 * photo[..., None])
    rgb *= (1 - a[..., None] * 0.88)
    alpha = np.ones((H, W))
    # Dashed cuts between the tabs, and the gaps where they were torn off
    for i in range(tabs + 1):
        xg = int(20 + i * tw)
        rgb[tab_top::14, max(xg - 1, 0):xg + 1] *= 0.6
    for i in range(tabs):
        if taken[i]:
            x0 = int(20 + i * tw) + 2
            x1 = int(20 + (i + 1) * tw) - 2
            depth = int(rng.uniform(0.85, 1.0) * 190)
            alpha[H - depth:, x0:x1] = 0.0     # torn off: the wall shows through
    # Tape at the top corners
    for cx in (70, W - 70):
        tape = Image.new("L", (W, H), 0)
        ImageDraw.Draw(tape).rectangle((cx - 55, -10, cx + 55, 50), fill=255)
        tape = tape.rotate(rng.uniform(-14, 14), center=(cx, 20))
        t = np.asarray(tape, dtype=np.float64)[..., None] / 255
        rgb = rgb * (1 - t * 0.25) + t * 0.25 * np.array([0.92, 0.9, 0.82])
    out = Image.fromarray((np.dstack([np.clip(rgb, 0, 1), alpha]) * 255).astype(np.uint8))
    out.save(OUT / f"{key}.png", optimize=True)
    print(f"{key}.png")


def sticker():
    """The yellow notice on the payphone, small enough that the words fill it."""
    w, h = 400, 180
    im = Image.new("RGB", (w, h), (210, 186, 70))
    d = ImageDraw.Draw(im)
    d.rectangle((8, 8, w - 9, h - 9), outline=(30, 26, 12), width=3)
    f = ImageFont.truetype(MEDIUM, 40)
    lines = ["THIS TELEPHONE DOES NOT", "ACCEPT INCOMING CALLS"]
    y = (h - len(lines) * 46) / 2
    for l in lines:
        tw = d.textlength(l, font=f)
        d.text(((w - tw) / 2, y), l, font=f, fill=(25, 22, 12))
        y += 46
    rng = np.random.default_rng(5)
    a = np.asarray(im, dtype=np.float64) / 255
    a *= (0.86 + 0.14 * smooth(rng, (h, w), 30))[..., None]
    Image.fromarray((a * 255).astype(np.uint8)).save(OUT / "phone_sticker.png", optimize=True)
    print("phone_sticker.png")


def stripes():
    """Red and white boards across the closed street, scuffed and rained on."""
    w, h = 800, 100
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float64)
    band = (np.floor((xs + ys) / 70) % 2)[..., None]
    rgb = band * np.array([0.78, 0.76, 0.72]) + (1 - band) * np.array([0.62, 0.1, 0.08])
    rng = np.random.default_rng(9)
    rgb *= (0.8 + 0.2 * smooth(rng, (h, w), 20))[..., None]
    rgb *= (1 - 0.25 * np.clip((smooth(rng, (h, w), 8) - 0.7) * 4, 0, 1))[..., None]
    rgb[:5] *= 0.5
    rgb[-5:] *= 0.5
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(OUT / "barrier_stripes.png", optimize=True)
    print("barrier_stripes.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for key, (who, where, extra) in POSTERS.items():
        poster(key, who, where, extra)
    sticker()
    stripes()


if __name__ == "__main__":
    main()
