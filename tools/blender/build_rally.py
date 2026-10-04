"""SANDSTORM: a stripped-out rally hatchback that never went home. Low and wide on flared
arches, a light pod on the bonnet, a towering rear wing, mud flaps, a caged cabin behind
wire-meshed windows, a side-exit exhaust and a roof scoop.

    blender -b -P tools/blender/build_rally.py -- models/vehicles/rally.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/rally.glb"
reset()

R = 0.36                 # tyre radius
FY, RY = 1.3, -1.22      # axles
TX = 0.8                 # half track
body = []

# The shell: a low tub, a raked bonnet, a short cabin with a sloping hatch.
body.append(box("tub", (1.72, 3.9, 0.5), (0, 0.02, 0.68), "paint", bev=0.06))
bonnet = box("bonnet", (1.62, 1.25, 0.18), (0, 1.32, 0.98), "paint", taper=(0.96, 0.9), bev=0.05)
bonnet.rotation_euler = (math.radians(-6), 0, 0)
body.append(bonnet)
body.append(box("cabin", (1.58, 1.75, 0.62), (0, -0.25, 1.24), "paint", taper=(0.84, 0.62), bev=0.06))
hatch = box("hatch", (1.5, 0.7, 0.06), (0, -1.38, 1.18), "paint", bev=0.02)
hatch.rotation_euler = (math.radians(38), 0, 0)
body.append(hatch)
# Glass: dark, with wire mesh guards over the windscreen and side windows.
screen = box("screen", (1.28, 0.05, 0.5), (0, 0.45, 1.28), "glass", bev=0.01)
screen.rotation_euler = (math.radians(-52), 0, 0)
body.append(screen)
for k in range(7):
    m = tube(f"mesh_v{k}", (-0.58 + k * 0.19, 0.62, 1.08), (-0.5 + k * 0.165, 0.32, 1.46), 0.008, "dark")
    body.append(m)
for s in (-1, 1):
    body.append(box(f"window{s}", (0.03, 1.05, 0.36), (s * 0.74, -0.2, 1.3), "glass", rot=(0, math.radians(s * 12), 0), bev=0.01))
    for k in range(5):
        body.append(tube(f"mesh_s{s}{k}", (s * 0.765, -0.66 + k * 0.23, 1.14), (s * 0.71, -0.66 + k * 0.23, 1.46), 0.008, "dark"))
# Roll cage glimpsed through the glass.
for s in (-1, 1):
    body.append(bent_tube(f"cage{s}", [(s * 0.62, 0.45, 0.9), (s * 0.55, 0.15, 1.48), (s * 0.55, -0.75, 1.5), (s * 0.62, -1.05, 0.95)], 0.03, "metal"))
body.append(tube("cage_x", (-0.55, -0.75, 1.5), (0.55, -0.75, 1.5), 0.03, "metal"))
body.append(box("roof", (1.3, 1.0, 0.04), (0, -0.3, 1.56), "rust", bev=0.01))
part("roof_scoop", box("roof_scoop", (0.36, 0.5, 0.12), (0, 0.05, 1.62), "dark", taper=(0.8, 0.7), bev=0.02))

# Flared arches over every wheel, in raw steel.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    flare = []
    for k, ang in enumerate((-55, -18, 18, 55)):
        a = math.radians(ang)
        flare.append(box(f"flare{sx}{sy}{k}", (0.2, 0.34, 0.03), (sx * (TX + 0.05), sy + (R + 0.1) * math.sin(a), R + (R + 0.1) * math.cos(a)), "rust", rot=(-a, 0, 0), bev=0.008))
    for f in flare:
        part(f"flare_{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}", f)
    part(f"mudflap_{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}", box(f"flap{sx}{sy}", (0.26, 0.02, 0.32), (sx * TX, sy - R - 0.12, 0.3), "rubber", bev=0))

# Front: bumper with a skid plate and tow hook, grille, the four-lamp pod on the bonnet.
part("front_bumper", box("bumper_f", (1.76, 0.22, 0.24), (0, 2.02, 0.5), "dark", bev=0.04))
part("front_bumper", box("skid_f", (1.2, 0.6, 0.03), (0, 1.8, 0.33), "metal", rot=(math.radians(14), 0, 0), bev=0.01))
part("front_bumper", tube("tow_f", (0.45, 2.12, 0.46), (0.45, 2.22, 0.46), 0.03, "paint"))
body.append(box("grille", (1.1, 0.05, 0.22), (0, 1.97, 0.78), "dark", bev=0.01))
for s in (-1, 1):
    body.append(cyl(f"headlamp{s}", 0.1, 0.06, (s * 0.6, 1.97, 0.8), "lamp", rot=(math.pi / 2, 0, 0), bev=0))
part("light_pod", box("pod", (1.2, 0.16, 0.2), (0, 1.72, 1.14), "dark", bev=0.03))
for k in range(4):
    part("light_pod", cyl(f"pod_lamp{k}", 0.085, 0.08, (-0.45 + k * 0.3, 1.82, 1.14), "chrome", rot=(math.pi / 2, 0, 0)))
    part("light_pod", cyl(f"pod_lens{k}", 0.07, 0.01, (-0.45 + k * 0.3, 1.865, 1.14), "lamp", rot=(math.pi / 2, 0, 0), bev=0))
for s in (-1, 1):
    body.append(cyl(f"pin{s}", 0.025, 0.04, (s * 0.55, 1.62, 1.06), "chrome", verts=8))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror{s}", (0.06, 0.12, 0.1), (s * 0.92, 0.42, 1.18), "dark", bev=0.01))
    # Door panels with race-number roundels.
    body.append(cyl(f"roundel{s}", 0.22, 0.01, (s * 0.865, -0.15, 0.78), "bone", rot=(0, math.pi / 2, 0), verts=24, bev=0))
    body.append(box(f"skirt{s}", (0.06, 2.0, 0.12), (s * 0.88, 0.05, 0.42), "dark", bev=0.01))

# Rear: the wing on tall struts, bumper, twin lamps, a spare strapped to the hatch.
part("wing", box("wing", (1.7, 0.38, 0.05), (0, -1.6, 1.68), "paint", rot=(math.radians(-8), 0, 0), bev=0.015))
for s in (-1, 1):
    part("wing", box(f"endplate{s}", (0.03, 0.42, 0.22), (s * 0.85, -1.6, 1.62), "dark", bev=0.008))
    part("wing", tube(f"strut{s}", (s * 0.45, -1.45, 1.1), (s * 0.45, -1.55, 1.66), 0.025, "metal"))
    body.append(box(f"taillamp{s}", (0.3, 0.04, 0.12), (s * 0.62, -1.94, 0.92), "lamp", bev=0.01))
part("rear_bumper", box("bumper_r", (1.7, 0.2, 0.22), (0, -1.98, 0.52), "dark", bev=0.04))
# Exhaust: out under the right door, flared tip.
body.append(bent_tube("exhaust", [(0.2, 0.9, 0.36), (0.6, 0.2, 0.34), (0.86, -0.3, 0.38)], 0.04, "rust"))
body.append(cyl("exhaust_tip", 0.07, 0.16, (0.92, -0.32, 0.38), "chrome", rot=(0, math.radians(80), 0), verts=14))

# Suspension struts and hubs behind the wheels.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    body.append(cyl(f"strut{sx}{sy}", 0.05, 0.5, (sx * (TX - 0.18), sy, R + 0.32), "chrome", rot=(0, math.radians(-sx * 12), 0), verts=10))
    body.append(tube(f"arm{sx}{sy}", (sx * 0.4, sy + 0.18, 0.4), (sx * (TX - 0.12), sy, R), 0.022, "metal"))

join("body", body)
join_parts()
wheel("wheel_fl", (-TX, FY, R), R, 0.26, knobs=26, spokes=5)
wheel("wheel_fr", (TX, FY, R), R, 0.26, knobs=26, spokes=5)
wheel("wheel_rl", (-TX, RY, R), R, 0.26, knobs=26, spokes=5)
wheel("wheel_rr", (TX, RY, R), R, 0.26, knobs=26, spokes=5)
empty("fx_exhaust", (0.98, -0.34, 0.38))
export(os.path.abspath(out))
