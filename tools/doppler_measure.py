#!/usr/bin/env python3
"""Pitch shifts in the Doppler test's recordings (tools/doppler_test.gd), in semitones against
the still reference: the log-frequency spectrum of each stretch is slid against the reference's
and the best-matching shift wins, so it follows the whole engine spectrum, not one peak.

    python3 tools/doppler_measure.py <dir>

The pass is shown as a trace of half-second windows next to what the physics says (with the
game's 1.5x). The engine's balance of partials wanders over seconds, so now and then a window
matches the wrong partial and reads several semitones off; judge by the trace, not one window.
"""
import math
import sys
import wave

import numpy as np

STEP = 2.0   # cents per bin of the log-frequency grid


def load(path):
    with wave.open(path) as w:
        n, ch, rate = w.getnframes(), w.getnchannels(), w.getframerate()
        x = np.frombuffer(w.readframes(n), dtype="<i2").astype(np.float32).reshape(-1, ch).mean(axis=1)
    return x / 32768.0, rate


def logspec(x, rate, n=8192):
    hop = n // 4
    win = np.hanning(n)
    frames = [np.abs(np.fft.rfft(x[i:i + n] * win)) for i in range(0, max(len(x) - n, 1), hop)]
    mag = np.mean(frames, axis=0)
    freqs = np.fft.rfftfreq(n, 1.0 / rate)
    grid = 60.0 * 2 ** (np.arange(0, 1200 * np.log2(3000 / 60.0), STEP) / 1200.0)
    s = np.log(np.interp(grid, freqs, mag) + 1e-6)
    return s - s.mean()


def shift(ref, s, reach=900):
    k = int(reach / STEP)
    best, arg = -np.inf, 0
    for d in range(-k, k + 1):
        a = ref[max(0, -d):len(ref) - max(0, d)]
        b = s[max(0, d):len(s) - max(0, -d)]
        c = float(np.dot(a - a.mean(), b - b.mean()) / (np.linalg.norm(a - a.mean()) * np.linalg.norm(b - b.mean())))
        if c > best:
            best, arg = c, d
    return arg * STEP / 100.0   # semitones


d = sys.argv[1]
ref_x, rate = load(f"{d}/doppler_still.wav")
ref = logspec(ref_x, rate)
x, _ = load(f"{d}/doppler_pass.wav")
sec = rate
C, V, SCALE = 343.0, 40.0, 1.5   # as in doppler_test.gd and EngineAudio
print("pass: where the engine is, measured and expected semitones")
for t in np.arange(0.0, len(x) / sec - 0.49, 0.5):
    along = -120.0 + V * (t + 0.25)
    toward = -along / math.hypot(along, 15.0)
    want = SCALE * 12.0 * math.log2(C / (C - V * toward))
    got = shift(ref, logspec(x[int(t * sec):int((t + 0.5) * sec)], rate, n=4096), reach=600)
    print(f"  x {along:+5.0f} m   {got:+.2f}   {want:+.2f}")
x, _ = load(f"{d}/doppler_follow.wav")
print(f"follow (chase cam)  {shift(ref, logspec(x[int(0.3 * sec):], rate)):+.2f} st")
