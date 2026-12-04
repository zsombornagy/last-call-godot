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


def voice():
    """Wordless murmur down a bad line: formant-filtered buzz with speech-like rhythm."""
    sec = 3.2
    n = int(sec * SR)
    tt = t(sec)
    pitch = 92 + 9 * np.sin(2 * np.pi * 0.7 * tt) - 8 * tt / sec
    saw = 2 * ((np.cumsum(pitch) / SR) % 1) - 1
    out = np.zeros(n)
    at = 0.05
    while at < sec - 0.4:
        d = rng.uniform(0.09, 0.22)
        i, m = int(at * SR), int(d * SR)
        seg = saw[i:i + m]
        f1, f2 = rng.uniform(300, 750), rng.uniform(900, 2100)
        s = band(seg, f1 * 0.8, f1 * 1.2) + 0.7 * band(seg, f2 * 0.9, f2 * 1.1)
        out[i:i + m] += s / (np.std(s) + 1e-9) * np.hanning(m) * rng.uniform(0.5, 1)
        at += d * rng.uniform(0.8, 1.1) + (rng.uniform(0.15, 0.35) if rng.random() < 0.18 else 0)
    crackle = (rng.random(n) > 0.9993) * rng.standard_normal(n) * 8
    x = np.tanh(band(out + noise(sec) * 0.12 + crackle, 350, 3000) * 1.4)
    save("voice_line", x, 0.55)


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

    for k in range(5):
        n = int(0.34 * SR)
        step = band(noise(0.34), 90, 420) * env(n, 0.002, 0.035) * 3
        squelch = band(noise(0.34), 900, 5500) * (env(n, 0.012, 0.05) + np.roll(env(n, 0.01, 0.04), int(0.07 * SR)) * 0.5)
        save(f"step_{k + 1}", step + squelch * rng.uniform(0.6, 1.1), 0.5)


if __name__ == "__main__":
    rain()
    city()
    thunder("thunder_far", 8, False)
    thunder("thunder_near", 7, True)
    ring()
    handset("phone_pickup", [820, 1310, 2240])
    handset("phone_hangup", [610, 980, 1730])
    voice()
    misc()
