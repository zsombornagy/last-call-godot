#!/usr/bin/env python3
"""Speak the caller's lines and put them down a bad phone line.

The voice is ElevenLabs text-to-speech. Each line's take is kept in tools/voice/<key>.mp3,
so the phone processing can be redone at no cost; a line with no take is generated only
if an API key is in ~/.config/elevenlabs/key (or ELEVENLABS_API_KEY), and otherwise falls
back to macOS `say`. Delete a take to have it generated again.

Needs macOS (`afconvert`, and `say` for the fallback) and numpy. Output: audio/call_*.wav,
one per line, named by the keys in LINES. main.gd reads the same keys, so a line's
subtitle and audio stay paired; its timing comes from the length of the file.

    python3 tools/make_voice.py [key ...]     # all lines, or just these
"""
import json
import re
import os
import urllib.request
import pathlib
import subprocess
import tempfile
import sys
import wave
import zlib

import numpy as np

SR = 22050
OUT = pathlib.Path(__file__).resolve().parent.parent / "audio"
TAKES = pathlib.Path(__file__).resolve().parent / "voice"
# Voices designed with ElevenLabs Voice Design: "an ordinary man in his early thirties,
# soft and warm, frightened, talking quietly and quickly into a payphone" and a woman in
# her late twenties to match.
VOICES = {"man": "MHR5U9rt7gTyTPX5WhED", "woman": "uoaA62a0O5P8xaNtrwf2"}
# Who calls on the first night, and who from the second (files call_<key> and call_b_<key>)
ORDER = ["woman", "man"]
ELEVEN_MODEL = "eleven_v3"
VOICE = os.environ.get("VOICE", "Daniel")   # macOS fallback
RATE = 138          # words a minute: unhurried
rng = np.random.default_rng(28)     # reseeded per line, so one line can be redone alone

# Keep in step with main.gd. The text here is what is spoken, with v3 delivery cues in
# brackets (not spoken); the subtitle text lives in main.gd.
LINES = {
    # In the alley: frightened, grateful someone answered
    "hello": "[breathless] Oh, thank God. Someone picked up.",
    "stay": "[whispering] Please, don't hang up. Stay on the line with me.",
    "lights": "[nervous] The lights are going to go out. It always starts with the lights.",
    "look": "[quietly] Look at the street. Don't let it get close.",
    "run": "[urgent, low voice] Run.",
    "shutter": "[urgently] The shutter behind you, it's open. Go!",
    "way_out": "[breathless] There's another phone in there. Find it. It's the way out.",
    # The phone in the maze: ashamed, and getting out at your expense
    "found": "[out of breath, quietly] You found it. Okay. Just... listen to me.",
    "sorry": "[ashamed] I'm sorry. Someone did this to me on the twenty-eighth of November, and I've been in here ever since.",
    "posters": "[quietly] Did you see the posters on the walls? Every one of them answered this phone. Someone always has to stay.",
    "yours": "[desperate, voice breaking] I can't stay here any longer. I have to get out. [long pause] [quietly] It's you now.",
}
# The second caller, from night 2: Alex Moran, who answered the night before. The same
# beats in his own words: rawer, he was where you are only last night. Files are
# call_b_<key>.wav.
LINES_NEXT = {
    "hello": "[panicked, breathless] Hello? Oh God, you picked up. Okay. Okay.",
    "stay": "[urgent, quiet] Don't hang up. Please. I need you on the line.",
    "lights": "[nervous] Any second now the lights go out. That's how it starts.",
    "look": "[whispering] Look down the street. Do you see it?",
    "run": "[urgent, low voice] Go. Now.",
    "shutter": "[urgently] Behind you, the shutter. Get through it.",
    "way_out": "[breathless] There's a phone ringing in there. Get to it. It's the only way out.",
    "found": "[out of breath] You got there. Good. Just listen.",
    "sorry": "[ashamed] I'm sorry. Last night I was standing where you are. I can't do another night.",
    "posters": "[quietly] My face is on the wall by the phone already. Yours will be up next to it tomorrow.",
    "yours": "[desperate, voice breaking] Someone has to stay, and it's not going to be me. [long pause] [quietly] It's you now.",
}


def api_key():
    k = os.environ.get("ELEVENLABS_API_KEY")
    f = pathlib.Path.home() / ".config" / "elevenlabs" / "key"
    return k or (f.read_text().strip() if f.exists() else None)


def eleven(name, voice, text):
    """One take from ElevenLabs, saved for good, so it is paid for once."""
    body = {"text": text, "model_id": ELEVEN_MODEL, "voice_settings": {"stability": 0.5}}
    req = urllib.request.Request(
        f"https://api.elevenlabs.io/v1/text-to-speech/{voice}?output_format=mp3_44100_128",
        data=json.dumps(body).encode(), headers={"xi-api-key": api_key(), "Content-Type": "application/json"})
    TAKES.mkdir(exist_ok=True)
    (TAKES / f"{name}.mp3").write_bytes(urllib.request.urlopen(req).read())


def speak(name, voice, text):
    take = TAKES / f"{name}.mp3"
    if not take.exists() and api_key() and not voice.endswith("_ID"):
        eleven(name, voice, text)
    with tempfile.TemporaryDirectory() as d:
        aiff, wav = pathlib.Path(d, "a.aiff"), pathlib.Path(d, "a.wav")
        if take.exists():
            aiff = take
        else:
            plain = " ".join(re.sub(r"\[[^]]*\]", " ", text).split())
            subprocess.run(["say", "-v", VOICE, "-r", str(RATE), "-o", str(aiff), plain], check=True)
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


def tighten(x, longest=0.35, edge=0.08):
    """Cuts every pause longer than `longest` seconds down to that: the caller has no
    time to waste."""
    hop = int(0.02 * SR)
    env = np.array([np.sqrt(np.mean(x[i:i + hop] ** 2)) for i in range(0, len(x), hop)])
    quiet = env < env.max() * 10 ** (-36 / 20)
    keep = np.ones(len(x), bool)
    i = 0
    while i < len(quiet):
        if quiet[i]:
            j = i
            while j < len(quiet) and quiet[j]:
                j += 1
            run = (j - i) * hop / SR
            if run > longest:
                a = i * hop + int(edge * SR)                    # leave a little either side
                b = a + int((run - longest) * SR)
                keep[a:min(b, len(x))] = False
            i = j
        else:
            i += 1
    return x[keep]


def stretch(x, rate):
    """Faster speech at the same pitch (WSOLA): overlapping 30 ms grains taken from further
    along each time, each nudged to line up with the last so the joins don't click."""
    if abs(rate - 1.0) < 1e-3:
        return x
    n, hop, tol = int(0.03 * SR), int(0.015 * SR), int(0.006 * SR)
    win = np.hanning(n)
    out = np.zeros(int(len(x) / rate) + n)
    norm = np.zeros_like(out)
    prev = x[:n]
    k = 0
    while True:
        pos = int(k * hop * rate)
        if pos + n + tol >= len(x):
            break
        best, score = pos, -np.inf
        target = prev[hop:hop + n] if len(prev) >= hop + n else None
        if target is not None:
            for d in range(-tol, tol + 1, 2):
                p = pos + d
                if p < 0:
                    continue
                c = np.dot(x[p:p + n], target)
                if c > score:
                    best, score = p, c
        grain = x[best:best + n]
        o = k * hop
        out[o:o + n] += grain * win
        norm[o:o + n] += win
        prev = x[best:best + n + hop]
        k += 1
    return out[:k * hop + n] / np.maximum(norm[:k * hop + n], 1e-3)


# How much faster each voice is played than ElevenLabs delivered it
PACE = {"woman": 1.18, "man": 1.0}


if __name__ == "__main__":
    # Night 1 is ORDER[0] saying LINES; from night 2, ORDER[1] saying LINES_NEXT.
    # Takes: tools/voice/<voice>_<key>.mp3, and <voice>_<key>_next.mp3 for the second night.
    for night, who in enumerate(ORDER):
        prefix = "b_" if night else ""
        for key in LINES:
            name = prefix + key
            if len(sys.argv) > 1 and name not in sys.argv[1:]:
                continue
            text = LINES_NEXT[key] if night else LINES[key]
            take = f"{who}_{key}" + ("_next" if night else "")
            rng = np.random.default_rng(zlib.crc32(key.encode()))
            save(name, line(stretch(tighten(speak(take, VOICES[who], text)), PACE[who])))
