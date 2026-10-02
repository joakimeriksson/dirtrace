#!/usr/bin/env python3
"""Turn the frame bursts from tools/still_test.tscn into numbers and heat maps.

    python3 tools/still_diff.py <dir>

For each view: how much of the picture changed between frames that should be identical, and a
<view>_heat.jpg with the changed pixels in red over a dimmed frame.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image

d = sys.argv[1]
views = sorted({os.path.basename(f).rsplit("_", 1)[0] for f in glob.glob(os.path.join(d, "*_0.png"))})
for view in views:
    frames = [np.asarray(Image.open(f).convert("RGB"), dtype=np.float32) for f in sorted(glob.glob(os.path.join(d, f"{view}_[0-9].png")))]
    stack = np.stack(frames)
    spread = (stack.max(axis=0) - stack.min(axis=0)).max(axis=2)
    step = np.abs(np.diff(stack, axis=0)).max(axis=3)
    changed = (spread > 16).mean() * 100
    print(f"{view:<12} mean spread {spread.mean():5.2f}   pixels changing >16: {changed:5.2f}%   per-step mean {step.mean():5.2f}")
    base = frames[0] * 0.35
    heat = np.clip(spread * 4.0, 0, 255)
    base[..., 0] = np.maximum(base[..., 0], heat)
    Image.fromarray(base.astype(np.uint8)).resize((960, 540)).save(os.path.join(d, f"{view}_heat.jpg"), quality=85)
