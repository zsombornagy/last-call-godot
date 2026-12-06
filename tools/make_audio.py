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


def rain():
    sec = 14
    ch = []
    for _ in range(2):
        hiss = band(noise(sec), 900, 9000) * 0.5
        body = band(noise(sec), 180, 1400) * 0.55
        tin = drops(sec, 1500, 1800, 5200, 0.004, 1.1)
        plip = drops(sec, 160, 600, 1500, 0.016, 0.8)
        ch.append(hiss + body + tin + plip)
    save("rain_loop", np.stack(ch, 1), 0.6)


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
    """A shoe on wet asphalt: heel strike, then the roll onto the toe, each with a hard
    contact click, a dull thump through the sole, a smear of water and a few flung drops."""
    sec = 0.42
    n = int(sec * SR)
    x = np.zeros(n)
    heel_t = 0.004
    toe_t = heel_t + (rng.uniform(0.045, 0.07) if run else rng.uniform(0.08, 0.12))
    for at, g in [(heel_t, 1.0), (toe_t, rng.uniform(0.45, 0.65))]:
        i = int(at * SR)
        m = n - i
        tt = np.arange(m) / SR
        g *= 1.35 if run else 1.0
        # Sole thump: a low, quickly damped resonance (shoe and slab)
        f0 = rng.uniform(95, 140)
        thump = np.sin(2 * np.pi * f0 * tt) * np.exp(-tt / 0.022) * 0.9
        # Contact click: broadband, a few milliseconds, the hard grit of asphalt
        click = band(rng.standard_normal(m), 1800, 9000) * np.exp(-tt / 0.0035) * 0.8
        grit = (rng.random(m) > 0.985) * rng.standard_normal(m) * np.exp(-tt / 0.03) * 0.35
        # Water pressed out from under the sole: a soft filtered swish with a slower rise
        smear = band(rng.standard_normal(m), 700, 4200) * (1 - np.exp(-tt / 0.008)) * np.exp(-tt / (0.06 if run else 0.045)) * 0.5
        x[i:] += (thump + click + band(grit, 2000, 8000) + smear) * g
    # Flung droplets: short upward chirps that land a moment later
    for _ in range(rng.integers(3, 8) if run else rng.integers(1, 4)):
        i = int(rng.uniform(0.02, 0.25) * SR)
        m = int(0.03 * SR)
        tt = np.arange(m) / SR
        f = rng.uniform(1400, 3200)
        x[i:i + m] += np.sin(2 * np.pi * (f * tt + f * 6 * tt ** 2)) * np.exp(-tt / 0.006) * rng.uniform(0.05, 0.18)
    return x * np.minimum(1, (n - np.arange(n)) / (0.04 * SR))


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
    for k in range(8):
        save(f"step_walk_{k + 1}", footstep(False), 0.55)
        save(f"step_run_{k + 1}", footstep(True), 0.7)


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
