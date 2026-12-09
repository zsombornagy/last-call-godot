#!/usr/bin/env python3
"""The rain loop, from a field recording: heavy rain on a balcony in an alley, with a
slight echo and distant wet city traffic, by kyles on Freesound (CC0):
https://freesound.org/people/kyles/sounds/635627/

Downloads Freesound's high-quality preview, cuts a steady stretch clear of the bumps at
the start and at 53 s, and crossfades its end into its start so it loops without a seam.
Needs macOS (afconvert, to decode the MP3) and numpy. Output: audio/rain_loop.wav.
"""
import pathlib
import subprocess
import tempfile
import urllib.request
import wave

import numpy as np

URL = "https://cdn.freesound.org/previews/635/635627_612689-hq.mp3"
OUT = pathlib.Path(__file__).resolve().parent.parent / "audio" / "rain_loop.wav"
START, LENGTH, FADE = 60.0, 45.0, 4.0      # seconds
RMS = 0.125                                # about the level the old synthesised loop sat at


def main():
    with tempfile.TemporaryDirectory() as d:
        mp3, wav = pathlib.Path(d, "rain.mp3"), pathlib.Path(d, "rain.wav")
        req = urllib.request.Request(URL, headers={"User-Agent": "make_rain.py"})
        mp3.write_bytes(urllib.request.urlopen(req).read())
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@44100", str(mp3), str(wav)], check=True)
        with wave.open(str(wav)) as w:
            sr, ch = w.getframerate(), w.getnchannels()
            x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64).reshape(-1, ch) / 32768
    a, n, f = int(START * sr), int(LENGTH * sr), int(FADE * sr)
    body = x[a:a + n].copy()
    tail = x[a + n:a + n + f]
    # Equal-power crossfade: the bit after the cut fades out over the start of the loop
    k = np.linspace(0, 1, f)[:, None]
    body[:f] = body[:f] * np.sin(k * np.pi / 2) + tail * np.cos(k * np.pi / 2)
    body *= RMS / np.sqrt((body ** 2).mean())
    body = np.tanh(body / 0.9) * 0.9          # the odd big drop is rounded off, not clipped
    with wave.open(str(OUT), "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((body * 32767).astype("<i2").tobytes())
    print(f"{OUT.name}  {LENGTH:.0f}s, peak {np.abs(body).max():.2f}")


if __name__ == "__main__":
    main()
