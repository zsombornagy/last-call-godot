#!/usr/bin/env python3
"""Synthesise every sound in the demo. Needs numpy. Output: audio/*.wav (deterministic)."""
import pathlib
import wave

import numpy as np

SR = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "audio"
rng = np.random.default_rng(1977)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def save(name, x, peak=0.8):
    x = np.asarray(x, dtype=np.float64)
    x = x / (np.abs(x).max() + 1e-9) * peak
    if x.ndim == 1:
        x = x[:, None]
    OUT.mkdir(exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(x.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{name}.wav  {len(x) / SR:.1f}s")


def band(x, lo, hi, soft=0.25):
    """Zero-phase band-pass via FFT with smooth edges. Circular, so noise loops seamlessly."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** (2 / soft)) / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def env(n, a, d):
    e = np.exp(-np.arange(n) / SR / d)
    k = max(int(a * SR), 1)
    e[:k] *= np.linspace(0, 1, k)
    return e


def drops(sec, count, flo, fhi, dec, gain):
    """Scattered resonant plips, wrapped around the loop point."""
    out = np.zeros(int(sec * SR))
    for _ in range(count):
        n = int(dec * 8 * SR)
        f = rng.uniform(flo, fhi)
        tt = np.arange(n) / SR
        s = np.sin(2 * np.pi * (f * tt + f * 0.9 * tt ** 2)) * np.exp(-tt / dec) * rng.uniform(0.15, 1) ** 2 * gain
        i = rng.integers(0, len(out))
        np.add.at(out, (i + np.arange(n)) % len(out), s)
    return out


def shaped(n, tilt, lo, hi):
    """Circular noise with a spectral tilt (dB per octave, negative darkens) between
    gentle high-pass `lo` and low-pass `hi` corners."""
    f = np.fft.rfftfreq(n, 1 / SR)
    fm = np.maximum(f, 1.0)
    g = (fm / 1000) ** (tilt / 6.02) / (1 + (lo / fm) ** 4) / (1 + (fm / hi) ** 2)
    return np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * g, n)


def scatter(n, rate, grain, alpha=1.6):
    """Circular train of `rate` impacts a second, each a copy of `grain`, with heavy-tailed
    (Pareto) loudness: a few near drops over a great many faint ones."""
    imp = np.zeros(n)
    k = rng.poisson(rate * n / SR)
    np.add.at(imp, rng.integers(0, n, k), np.minimum(rng.pareto(alpha, k) + 0.2, 12) * rng.choice([-1, 1], k))
    g = np.zeros(n)
    g[:len(grain)] = grain
    return np.fft.irfft(np.fft.rfft(imp) * np.fft.rfft(g), n)


def bubble(f, dec, sweep=0.6):
    """A drop's entrained bubble: a sine gliding upward as it rings out (Minnaert)."""
    tt = np.arange(int(dec * 7 * SR)) / SR
    ph = 2 * np.pi * f * (tt + sweep * tt ** 2 / (2 * dec * 7))
    return np.sin(ph) * np.exp(-tt / dec) * np.minimum(tt / 0.0004, 1)


def place(out, s, i):
    np.add.at(out, (i + np.arange(len(s))) % len(out), s)


def rain():
    """Heavy rain in a narrow street: a dark roar from everywhere, a dense patter on
    asphalt and puddles, plinks from the puddles, and a few gutters dripping steadily."""
    global rng
    # Its own stream, so tweaking it changes no other sound. The shared one still advances
    # as the earlier rain recipe drew from it, to keep every sound after it as it was.
    for _ in range(2):
        noise(14), noise(14)
        for count in (1500, 160):
            for _ in range(count):
                rng.uniform(), rng.uniform(), rng.integers(0, 14 * SR)
    main, rng = rng, np.random.default_rng(31)
    sec = 14
    n = sec * SR
    tt = t(sec)
    roar_common = shaped(n, -3.0, 90, 2500)
    ch = []
    for c in range(2):
        # The far wash: darker than white noise, with slow gusts (whole cycles per loop)
        roar = shaped(n, -3.0, 90, 2500) * 0.75 + roar_common * 0.45
        gust = 1 + 0.18 * np.sin(2 * np.pi * tt * 3 / sec + c) + 0.1 * np.sin(2 * np.pi * tt * 7 / sec + 2 * c)
        roar *= gust
        # The patter: thousands of tiny impacts, each a short burst of coloured noise
        gt = np.arange(int(0.012 * SR)) / SR
        near_g = band(rng.standard_normal(len(gt)), 600, 5000) * np.exp(-gt / 0.0025)
        far_g = band(rng.standard_normal(len(gt)), 1200, 7000) * np.exp(-gt / 0.0012)
        patter = scatter(n, 700, near_g) * 0.05 + scatter(n, 4000, far_g) * 0.02
        patter *= gust ** 1.5
        # Drops into puddles: soft rising plinks, mostly faint
        plink = np.zeros(n)
        for _ in range(int(sec * 22)):
            place(plink, bubble(rng.uniform(900, 3400), rng.uniform(0.004, 0.012)) * rng.uniform(0.05, 1) ** 2.5, rng.integers(0, n))
        # Gutters and awnings dripping into standing water, each at its own pace
        drip = np.zeros(n)
        for _ in range(3):
            period = rng.uniform(0.35, 1.1)
            f = rng.uniform(380, 900)
            g = rng.uniform(0.3, 0.8)
            k = int(sec / period)
            period = sec / k               # an exact number of drips per loop
            for j in range(k):
                at = int(((j + rng.normal(0, 0.06)) * period % sec) * SR)
                d = bubble(f * rng.uniform(0.92, 1.08), rng.uniform(0.012, 0.025), 0.9)
                d[:int(0.004 * SR)] += band(rng.standard_normal(int(0.004 * SR)), 800, 6000) * 0.3
                place(drip, d * g * rng.uniform(0.6, 1.0), at)
        ch.append(roar * 1.0 + patter + plink * 0.05 + drip * 0.09)
    x = np.stack(ch, 1)
    x /= np.sqrt((x ** 2).mean())
    save("rain_loop", np.tanh(x * 0.28) / 0.28, 0.6)
    rng = main


def city():
    sec = 20
    ch = []
    for _ in range(2):
        x = band(noise(sec), 30, 160) * 1.0 + band(noise(sec), 200, 600) * 0.12
        lfo = 1 + 0.35 * np.sin(2 * np.pi * t(sec) * 2 / sec + rng.uniform(0, 6))
        ch.append(x * lfo)
    save("city_loop", np.stack(ch, 1), 0.5)


def thunder(name, sec, close):
    n = int(sec * SR)
    ch = []
    for _ in range(2):
        x = np.zeros(n)
        for k in range(14):
            at = int(abs(rng.normal(0, 0.16 if close else 0.45)) * n * 0.6)
            m = n - at
            x[at:] += band(noise(sec), 24, rng.uniform(90, 420 if close else 160))[:m] * env(m, 0.02 if close else 0.25, rng.uniform(0.5, 1.8)) * rng.uniform(0.3, 1)
        if close:
            x += band(noise(sec), 500, 6000) * env(n, 0.001, 0.12) * 0.7
        ch.append(x * np.linspace(1, 0, n) ** 0.5)
    save(name, np.tanh(np.stack(ch, 1) / np.std(ch) * 0.5), 0.9)


def ring():
    """Electronic payphone warble: two tones alternating, one second on, two off."""
    tt = t(1.0)
    gate = (np.floor(tt * 25) % 2).astype(int)
    f = np.where(gate == 0, 1180.0, 1480.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.tanh(2.2 * np.sin(ph)) + 0.25 * np.sin(3 * ph)
    x = band(np.concatenate([x * np.minimum(1, np.minimum(tt / 0.004, (1 - tt) / 0.02)), np.zeros(2 * SR)]), 500, 5200)
    echo = np.zeros_like(x)
    for d, g in [(0.037, 0.3), (0.061, 0.22), (0.113, 0.16), (0.19, 0.09), (0.29, 0.05)]:
        echo += np.roll(x, int(d * SR)) * g
    save("phone_ring", x + echo, 0.7)


def handset(name, freqs):
    n = int(0.35 * SR)
    x = np.zeros(n)
    for at, g in [(0.0, 1.0), (0.07, 0.6), (0.11, 0.3)]:
        i = int(at * SR)
        for f in freqs:
            x[i:] += np.sin(2 * np.pi * f * np.arange(n - i) / SR) * env(n - i, 0.0005, 0.012) * g
        x[i:] += noise(0.35)[: n - i] * env(n - i, 0.0005, 0.005) * g
    save(name, x, 0.6)


def misc():
    tt = t(4)
    line = np.sin(2 * np.pi * 425 * tt) * 0.8 + noise(4) * 0.03
    save("dial_tone", line, 0.3)

    tt = t(2)
    hum = sum(np.sin(2 * np.pi * 120 * k * tt) / k ** 0.8 * (1 if k % 2 else 0.5) for k in range(1, 18))
    save("neon_buzz", hum + band(noise(2), 2000, 7000) * 0.6, 0.35)

    n = int(1.6 * SR)
    tt = t(1.6)
    clunk = sum(np.sin(2 * np.pi * f * tt) * env(n, 0.001, d) for f, d in [(58, 0.22), (97, 0.14), (213, 0.06), (640, 0.02)])
    f = 120 * np.exp(-tt * 1.3)
    wind = np.tanh(2 * np.sin(2 * np.pi * np.cumsum(f) / SR)) * env(n, 0.02, 0.4) * 0.35
    save("power_down", clunk + wind + noise(1.6) * env(n, 0.0005, 0.012) * 0.8, 0.85)
    save("power_up", clunk * 0.7 + band(noise(1.6), 2500, 8000) * env(n, 0.001, 0.03)
         + np.sin(2 * np.pi * 120 * tt) * np.minimum(tt * 4, 1) * np.exp(-tt * 2.5) * 0.35, 0.6)

    n = int(6 * SR)
    tt = t(6)
    drone = sum(np.sin(2 * np.pi * f * tt + p) * g for f, g, p in [(41.2, 1, 0), (43.65, 0.8, 1), (61.7, 0.5, 2), (87.3, 0.22, 3), (92.5, 0.2, 4)])
    save("dread", drone * np.sin(np.pi * np.linspace(0, 1, n)) ** 1.5 + band(noise(6), 200, 900) * np.linspace(0, 1, n) ** 3 * np.linspace(1, 0, n) * 0.6, 0.8)



def footstep(run):
    """A shoe on wet asphalt, heard through rain: mostly felt rather than heard. A soft,
    muffled heel and the toe rolling down after it, a faint wet slap where the sole meets
    the film of water, and a little grit. Nothing tonal, nothing that chirps."""
    sec = 0.4
    n = int(sec * SR)
    x = np.zeros(n)
    heel_t = 0.004
    toe_t = heel_t + (rng.uniform(0.045, 0.07) if run else rng.uniform(0.08, 0.12))
    for at, g in [(heel_t, 1.0), (toe_t, rng.uniform(0.4, 0.6))]:
        i = int(at * SR)
        m = n - i
        tt = np.arange(m) / SR
        g *= 1.3 if run else 1.0
        # Muffled body: low noise, softly attacked, quickly gone
        body = band(rng.standard_normal(m), rng.uniform(60, 90), rng.uniform(320, 480), 0.5) * np.minimum(tt / 0.003, 1) * np.exp(-tt / 0.018)
        # Wet slap: a short soft burst of mid noise as the sole flattens the water
        slap = band(rng.standard_normal(m), 500, 2600, 0.5) * np.minimum(tt / 0.002, 1) * np.exp(-tt / (0.022 if run else 0.016)) * 0.35
        # Grit under the sole, very quiet
        grit = band(rng.standard_normal(m), 2500, 7000) * np.exp(-tt / 0.004) * 0.06
        x[i:] += (body + slap + grit) * g
    if run:
        # Spray: a little hiss of water thrown off the shoe
        i = int(toe_t * SR)
        m = int(0.12 * SR)
        tt = np.arange(m) / SR
        x[i:i + m] += band(rng.standard_normal(m), 1500, 6000) * np.sin(np.pi * np.minimum(tt / 0.12, 1)) ** 2 * 0.05
    return x * np.minimum(1, (n - np.arange(n)) / (0.05 * SR))


def shutter():
    """A roller shutter going up: a ratchet of slat clatter over a motorless rumble."""
    sec = 2.8
    n = int(sec * SR)
    tt = t(sec)
    rumble = band(noise(sec), 60, 400) * np.sin(np.pi * np.minimum(tt / sec, 1)) ** 0.5 * 0.6
    x = rumble
    at = 0.05
    while at < sec - 0.2:
        i = int(at * SR)
        m = int(0.05 * SR)
        f = rng.uniform(700, 1600)
        tk = np.arange(m) / SR
        x[i:i + m] += (np.sin(2 * np.pi * f * tk) + band(rng.standard_normal(m), 1500, 7000) * 0.8) * np.exp(-tk / 0.008) * rng.uniform(0.4, 1)
        at += rng.uniform(0.045, 0.075) * (1 + 0.6 * at / sec)
    i = int((sec - 0.25) * SR)
    m = n - i
    x[i:] += np.sin(2 * np.pi * 85 * np.arange(m) / SR) * np.exp(-np.arange(m) / SR / 0.06) * 2   # stop clunk
    save("shutter", x, 0.8)


def footsteps():
    global rng
    main, rng = rng, np.random.default_rng(8)
    for k in range(8):
        save(f"step_walk_{k + 1}", footstep(False), 0.55)
        save(f"step_run_{k + 1}", footstep(True), 0.7)
    rng = main


def stinger(name, sec, low, high, boom, seed):
    """The sting when you see it: a bowed, dissonant cluster that hits at once and
    wavers, a low slam under it, a thin screech sliding up, all in a dark wet space."""
    global rng
    main, rng = rng, np.random.default_rng(seed)
    n = int(sec * SR)
    tt = t(sec)
    ch = []
    for c in range(2):
        x = np.zeros(n)
        for f0, g in [(f, 1.0) for f in high] + [(f, 0.8) for f in low]:
            f0 *= rng.uniform(0.997, 1.003)
            vib = 1 + (0.004 + 0.01 * np.minimum(tt / sec * 2, 1)) * np.sin(2 * np.pi * rng.uniform(5.2, 6.8) * tt + rng.uniform(0, 6))
            ph = 2 * np.pi * np.cumsum(f0 * vib) / SR
            # Band-limited saw: a bowed string's bright edge
            v = sum(np.sin(k * ph) / k for k in range(1, int(7000 / f0) + 1))
            bow = band(rng.standard_normal(n), f0 * 0.8, f0 * 6) * 0.15
            e = np.minimum(tt / 0.012, 1) * (0.45 + 0.55 * np.exp(-tt / 0.25)) * np.minimum(1, (sec - tt) / (sec * 0.7)) ** 1.5
            x += (v + bow) * e * g
        x /= len(high) + len(low)
        # Slam: a falling sub thump and a burst of air
        f = 58 * np.exp(-tt * 1.6) + 30
        x += np.tanh(2.5 * np.sin(2 * np.pi * np.cumsum(f) / SR)) * np.exp(-tt / 0.5) * boom
        x += band(rng.standard_normal(n), 150, 7000) * np.exp(-tt / 0.03) * 0.6 * boom
        # Screech: thin and high, sliding up, fading in after the hit
        fs = 2300 * (1 + 0.25 * tt / sec)
        x += np.sin(2 * np.pi * np.cumsum(fs) / SR) * np.minimum(tt / 0.3, 1) * np.exp(-tt / (sec * 0.35)) * 0.06
        # A dark, wet space: exponentially decaying noise as the impulse response
        m = int(2.2 * SR)
        ir = band(rng.standard_normal(m), 150, 5000) * np.exp(-np.arange(m) / SR / 0.55)
        wet = np.fft.irfft(np.fft.rfft(x, n + m) * np.fft.rfft(ir, n + m), n + m)[:n]
        ch.append(x + wet / np.abs(wet).max() * np.abs(x).max() * 0.45)
    out = np.stack(ch, 1)
    save(name, out * np.minimum(1, (n - np.arange(n)) / (0.3 * SR))[:, None], 0.9)
    rng = main


def stingers():
    stinger("stinger", 4.0, [146.8, 155.6], [1046.5, 1108.7, 1174.7], 1.0, 66)
    stinger("stinger_2", 2.4, [130.8], [987.8, 1046.5, 1480.0], 0.6, 67)
    stinger("stinger_3", 2.4, [164.8, 174.6], [1244.5, 1318.5], 0.6, 68)


if __name__ == "__main__":
    rain()
    city()
    thunder("thunder_far", 8, False)
    thunder("thunder_near", 7, True)
    ring()
    handset("phone_pickup", [820, 1310, 2240])
    handset("phone_hangup", [610, 980, 1730])
    misc()
    footsteps()
    shutter()
    stingers()
