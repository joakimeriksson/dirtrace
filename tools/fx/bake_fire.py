"""Bakes fire and smoke for the game: a real gas simulation (Blender's Mantaflow), looked at from
the side and written as an 8x8 sheet of 64 frames.

  blender -b -P tools/fx/bake_fire.py -- blast  assets/fx/blast   [resolution]
  blender -b -P tools/fx/bake_fire.py -- burn   assets/fx/burn    [resolution]

<out>_smoke.png  R, G, B: how much light reaches the smoke from the right, from above and from the
                 left; A: how much it hides. The game lights it with its own sun.
<out>_fire.png   grey: how hot the flames are, seen through the smoke in front of them.
`burn` is made to loop: its last frames are faded into its first.
"""
import math
import os
import random
import shutil
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
KIND, OUT = args[0], args[1]
RES = int(args[2]) if len(args) > 2 else 128
CELL, GRID = 256, 8
FRAMES = GRID * GRID
random.seed(7)

# How each is simulated: length in frames, frames skipped, size of the space (width, height in m).
SPEC = {
    "blast": {"last": 76, "skip": 2, "step": 1.15, "w": 12.6, "h": 13.0, "density": 3.6, "fade": 0},
    "burn": {"last": 150, "skip": 56, "step": 1.0, "w": 6.6, "h": 7.4, "density": 2.6, "fade": 24},
}[KIND]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24
scene.frame_start, scene.frame_end = 1, SPEC["last"]
cache = tempfile.mkdtemp(prefix="bake_fire_")

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, SPEC["h"] / 2 - 0.4))
domain = bpy.context.object
domain.scale = (SPEC["w"], SPEC["w"], SPEC["h"])
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
mod = domain.modifiers.new("Fluid", "FLUID")
mod.fluid_type = "DOMAIN"
d = mod.domain_settings
d.domain_type = "GAS"
d.resolution_max = RES
d.cache_directory = cache
d.cache_type = "ALL"
d.cache_frame_start, d.cache_frame_end = 1, SPEC["last"]
d.use_adaptive_domain = False
d.use_adaptive_timesteps = True
d.cfl_condition = 4.0
for side in ("front", "back", "left", "right", "top"):
    setattr(d, "use_collision_border_" + side, False)
d.use_collision_border_bottom = True
d.gravity = (0, 0, -9.81)
d.time_scale = 1.15 if KIND == "blast" else 1.0


def source(at, radius, until, **kw):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=radius, location=at)
    o = bpy.context.object
    m = o.modifiers.new("Fluid", "FLUID")
    m.fluid_type = "FLOW"
    f = m.flow_settings
    f.flow_type = "BOTH"
    f.flow_behavior = "INFLOW"
    f.surface_distance = 0.6
    for k, v in kw.items():
        setattr(f, k, v)
    if until:
        f.use_inflow = True
        f.keyframe_insert("use_inflow", frame=until[0])
        if until[0] > 1:
            f.use_inflow = False
            f.keyframe_insert("use_inflow", frame=1)
        f.use_inflow = False
        f.keyframe_insert("use_inflow", frame=until[1])
    return o


if KIND == "blast":
    d.alpha, d.beta = 0.25, 3.0          # smoke's weight, heat's lift
    d.vorticity = 0.35
    d.burning_rate = 0.16
    d.flame_smoke = 1.6
    d.flame_vorticity = 0.7
    d.flame_ignition, d.flame_max_temp = 1.4, 2.6
    # A tank going up isn't round: one big burst and smaller ones thrown out of it.
    source((0, 0, 1.2), 1.05, (1, 9), fuel_amount=2.4, density=0.8, temperature=3.0, use_initial_velocity=True, velocity_normal=14.0, velocity_coord=(0, 0, 9.0))
    for i in range(7):
        a = i * math.tau / 7 + random.uniform(-0.3, 0.3)
        v = random.uniform(10.0, 24.0)
        up = random.uniform(5.0, 24.0)
        t0 = random.choice([1, 1, 2, 4])
        source((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.7 + random.uniform(0, 0.6)), random.uniform(0.3, 0.6), (t0, t0 + random.randint(5, 10)),
               fuel_amount=1.8, density=0.7, temperature=2.2, use_initial_velocity=True, velocity_normal=2.0,
               velocity_coord=(math.cos(a) * v, math.sin(a) * v, up))
else:
    d.alpha, d.beta = 0.2, 1.7
    d.vorticity = 0.3
    d.burning_rate = 0.8
    d.flame_smoke = 1.1
    d.flame_vorticity = 0.8
    d.flame_ignition, d.flame_max_temp = 1.3, 2.4
    for x, y, r in ((0, 0, 0.42), (0.62, 0.2, 0.28), (-0.55, -0.25, 0.3), (0.1, -0.6, 0.2)):
        o = source((x, y, 0.1), r, None, fuel_amount=1.1, density=0.3, temperature=1.6, use_initial_velocity=True, velocity_coord=(0, 0, 1.2))
        # The seat of the fire shifts about, so the flames never stand still.
        for f in range(1, SPEC["last"] + 1, 6):
            o.location = (x + random.uniform(-0.16, 0.16), y + random.uniform(-0.16, 0.16), 0.1)
            o.keyframe_insert("location", frame=f)

bpy.context.view_layer.objects.active = domain
domain.select_set(True)
with bpy.context.temp_override(object=domain, active_object=domain, selected_objects=[domain]):
    bpy.ops.fluid.bake_all()


def grid(values, res):
    a = np.empty(res[0] * res[1] * res[2], np.float32)
    if len(values) != len(a):
        return np.zeros((res[2], res[1], res[0]), np.float32)
    values.foreach_get(a) if hasattr(values, "foreach_get") else a.__setitem__(slice(None), values[:])
    return a.reshape(res[2], res[1], res[0])   # z, y, x


def through(sigma, axis, reverse, k):
    """How much light gets to each cell from one side."""
    s = np.flip(sigma, axis) if reverse else sigma
    t = np.exp(-k * (np.cumsum(s, axis) - s * 0.5))
    return np.flip(t, axis) if reverse else t


def resize(img, w, h):
    """Bilinear, sampling at cell centres."""
    H, W = img.shape
    y = np.clip((np.arange(h) + 0.5) * H / h - 0.5, 0, H - 1)
    x = np.clip((np.arange(w) + 0.5) * W / w - 0.5, 0, W - 1)
    y0, x0 = np.floor(y).astype(int), np.floor(x).astype(int)
    y1, x1 = np.minimum(y0 + 1, H - 1), np.minimum(x0 + 1, W - 1)
    fy, fx = (y - y0)[:, None], (x - x0)[None, :]
    a = img[np.ix_(y0, x0)] * (1 - fx) + img[np.ix_(y0, x1)] * fx
    b = img[np.ix_(y1, x0)] * (1 - fx) + img[np.ix_(y1, x1)] * fx
    return a * (1 - fy) + b * fy


def look(frame):
    scene.frame_set(frame)
    ev = domain.evaluated_get(bpy.context.evaluated_depsgraph_get())
    s = ev.modifiers["Fluid"].domain_settings
    res = tuple(s.domain_resolution)
    dens = np.clip(grid(s.density_grid, res), 0, None)
    flame = np.clip(grid(s.flame_grid, res), 0, None)
    dx = SPEC["h"] / res[2]
    sigma = dens * SPEC["density"] * dx
    lights = [through(sigma, 2, True, 0.55), through(sigma, 0, True, 0.55), through(sigma, 2, False, 0.55)]
    # Along the view (y): what each cell adds, dimmed by the smoke in front of it.
    t = np.exp(-(np.cumsum(sigma, 1) - sigma))
    here = t * (1.0 - np.exp(-sigma))
    alpha = here.sum(1)
    lit = [(here * l).sum(1) / np.maximum(alpha, 1e-4) for l in lights]
    fire = (np.exp(-0.45 * (np.cumsum(sigma, 1) - sigma)) * flame).sum(1) * dx
    return [np.flip(a, 0) for a in lit + [alpha, fire]]   # top row first


def png(path, a):
    h, w = a.shape[:2]
    c = a.shape[2] if a.ndim == 3 else 1
    raw = b"".join(b"\0" + a[y].tobytes() for y in range(h))
    chunk = lambda t, b: struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, {1: 0, 4: 6}[c], 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def cells(frame):
    out = []
    for a in look(frame):
        H, W = a.shape
        # The space is a little taller than wide: fit its height, centred, in a square cell.
        w = max(1, round(CELL * W / H))
        im = resize(a, w, CELL)
        pad = (CELL - w) // 2
        full = np.zeros((CELL, CELL), np.float32)
        full[:, pad:pad + w] = im[:, :CELL]
        out.append(full)
    return out


need = FRAMES + SPEC["fade"]
seq = [cells(min(SPEC["last"], round(SPEC["skip"] + i * SPEC["step"]))) for i in range(need)]
if SPEC["fade"]:
    for i in range(SPEC["fade"]):
        k = (i + 1) / (SPEC["fade"] + 1)
        seq[i] = [a * k + b * (1 - k) for a, b in zip(seq[i], seq[FRAMES + i])]
seq = seq[:FRAMES]

# Nothing may touch the edge of a cell: it would show as a straight cut.
ax = np.abs(np.linspace(-1, 1, CELL))
edge = np.clip((1 - ax) / 0.2, 0, 1)
edge = edge * edge * (3 - 2 * edge)
top = np.clip(np.linspace(0, 1, CELL) / 0.12, 0, 1)
bottom = np.clip((1 - np.linspace(0, 1, CELL)) / 0.03, 0, 1)
mask = (top * bottom)[:, None] * np.interp(np.linspace(-1, 1, CELL) * SPEC["h"] / SPEC["w"], np.linspace(-1, 1, CELL), edge, 0, 0)[None, :]

peak = np.percentile(np.concatenate([s[4][s[4] > 0.01].ravel() for s in seq] or [np.ones(1)]), 99.7)
smoke = np.zeros((CELL * GRID, CELL * GRID, 4), np.uint8)
fire = np.zeros((CELL * GRID, CELL * GRID), np.uint8)
for i, (r, u, l, a, f) in enumerate(seq):
    y, x = i // GRID * CELL, i % GRID * CELL
    sl = np.s_[y:y + CELL, x:x + CELL]
    for c, ch in enumerate((r, u, l, a * mask)):
        smoke[sl + (c,)] = np.clip(ch * 255 + 0.5, 0, 255).astype(np.uint8)
    fire[sl] = np.clip((f / peak * mask) ** 0.8 * 255 + 0.5, 0, 255).astype(np.uint8)
os.makedirs(os.path.dirname(OUT) or ".", exist_ok=True)
png(OUT + "_smoke.png", smoke)
png(OUT + "_fire.png", fire)
shutil.rmtree(cache, ignore_errors=True)
print("BAKED", KIND, "fire peak %.3f" % peak, "alpha max per 8 frames", ["%.2f" % s[3].max() for s in seq[::8]])
