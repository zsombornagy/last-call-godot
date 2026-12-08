#!/usr/bin/env python3
"""Speak the caller's lines with macOS text-to-speech and put them down a bad phone line.

Needs macOS (`say`, `afconvert`) and numpy. Output: audio/call_*.wav, one per line, named by
the keys in LINES. main.gd reads the same keys, so a line's subtitle and audio stay paired;
its timing comes from the length of the file.

    VOICE="Daniel" python3 tools/make_voice.py [key ...]     # all lines, or just these
"""
import os
import pathlib
import subprocess
import tempfile
import sys
import wave
import zlib

import numpy as np

SR = 22050
OUT = pathlib.Path(__file__).resolve().parent.parent / "audio"
VOICE = os.environ.get("VOICE", "Daniel")
RATE = 138          # words a minute: unhurried
rng = np.random.default_rng(28)     # reseeded per line, so one line can be redone alone

# Keep in step with main.gd. The text here is what is spoken; the subtitle text lives there.
LINES = {
    # First call, in the alley
    "picked_up": "You picked up.",
    "dont_talk": "Good. Don't hang up, and don't talk.",
    "power": "They're about to cut the power.",
    "look": "Now look at the street.",
    "run": "Run.",
    "shutter": "The shutter behind you. Go.",
    # The phone in the maze
    "still_running": "You're still running. Good.",
    "every_street": "Every street here comes back to a phone. I know. I tried them all.",
    "posters": "The posters on the walls. The newest ones are me. The twenty-eighth of November.",
    "same": "I picked up. The same as you.",
    "someone": "Someone has to answer, or it never stops ringing.",
    "thanks": "So, thank you.",
    "yours": "It's your phone now.",
}


def speak(text):
    with tempfile.TemporaryDirectory() as d:
        aiff, wav = pathlib.Path(d, "a.aiff"), pathlib.Path(d, "a.wav")
        subprocess.run(["say", "-v", VOICE, "-r", str(RATE), "-o", str(aiff), text], check=True)
        subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEI16@{SR}", "-c", "1", str(aiff), str(wav)], check=True)
        with wave.open(str(wav)) as w:
            x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64) / 32768
    return x


def band(x, lo, hi, soft=0.35):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** (2 / soft)) / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def line(x):
    """Lower and slower, then a narrow, slightly broken telephone channel."""
    # Resample by 0.93: a touch deeper and slower, which un-cheerfuls the voice
    n = int(len(x) / 0.93)
    x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)
    x = np.concatenate([np.zeros(int(0.12 * SR)), x / (np.abs(x).max() + 1e-9), np.zeros(int(0.35 * SR))])
    n = len(x)
    # Slow level wander and a couple of short dropouts, as on a failing line
    wander = 0.8 + 0.2 * np.interp(np.arange(n), np.linspace(0, n, 8), rng.uniform(0, 1, 8))
    gate = np.ones(n)
    for _ in range(rng.integers(0, 3)):
        i = rng.integers(int(0.3 * SR), max(int(0.31 * SR), n - int(0.3 * SR)))
        k = int(rng.uniform(0.02, 0.06) * SR)
        gate[i:i + k] *= 0.15
    gate = np.convolve(gate, np.ones(64) / 64, "same")
    x = x * wander * gate
    hiss = band(rng.standard_normal(n), 400, 3200) * 0.025
    hum = np.sin(2 * np.pi * 50 * np.arange(n) / SR) * 0.012
    crackle = (rng.random(n) > 0.9992) * rng.standard_normal(n) * 0.5
    y = band(x * 1.6, 320, 3300) + hiss + hum + band(crackle, 600, 4000)
    y = np.tanh(y * 1.8) / np.tanh(1.8)      # cheap carbon-mic grit
    fade = np.minimum(1, np.minimum(np.arange(n), n - 1 - np.arange(n)) / (0.02 * SR))
    return y * fade


def save(name, y, peak=0.7):
    y = y / (np.abs(y).max() + 1e-9) * peak
    with wave.open(str(OUT / f"call_{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((y * 32767).astype("<i2").tobytes())
    print(f"call_{name}.wav  {len(y) / SR:.1f}s")


if __name__ == "__main__":
    for key, text in LINES.items():
        if len(sys.argv) > 1 and key not in sys.argv[1:]:
            continue
        rng = np.random.default_rng(zlib.crc32(key.encode()))
        save(key, line(speak(text)))
