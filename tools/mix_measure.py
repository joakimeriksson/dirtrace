#!/usr/bin/env python3
"""How loud a rival is against your own engine, by distance, from tools/mix_test recordings.

    python3 tools/mix_measure.py <dir with your solo run> <dir with the rivals solo run>
"""
import glob
import os
import sys

import numpy as np
from scipy.io import wavfile


def rms_db(path):
    _, x = wavfile.read(path)
    x = x.astype(float) / 32768.0
    if x.ndim == 1:
        x = x[:, None]
    # Power summed over the channels, not a mono fold-down: folding halves a sound panned to one
    # side (-6 dB) while leaving one in the middle alone, and the rival is off to the side.
    return 10 * np.log10((x ** 2).mean(axis=0).sum() + 1e-12)


you_dir, rival_dir = sys.argv[1], sys.argv[2]
you = np.median([rms_db(p) for p in glob.glob(os.path.join(you_dir, "mix_*.wav"))])
print(f"your engine: {you:.1f} dBFS")
for p in sorted(glob.glob(os.path.join(rival_dir, "mix_*.wav")), key=lambda p: int(p.split("_")[-1][:-4])):
    d = int(p.split("_")[-1][:-4])
    print(f"rival {d:4d} m to the side: {rms_db(p) - you:+5.1f} dB against you")
