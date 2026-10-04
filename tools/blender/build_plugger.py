"""MUDHOG: a mud plugger. A rust-bucket pickup jacked up on portal axles and tractor-sized
tyres, with a snorkel, a roof light bar, a winch bumper, stacks through the bed, and a cage
in the bed holding a spare as big as a small car.

    blender -b -P tools/blender/build_plugger.py -- models/vehicles/plugger.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/plugger.glb"
reset()

R = 0.82                 # tyre radius
FY, RY = 1.65, -1.55     # axles
TX = 1.22                # half track
FLOOR = 1.45             # underside of the body
body = []

# Chassis: deep rails, axles with differentials, four long-travel coil-overs per corner pair.
for s in (-1, 1):
    body.append(box(f"rail{s}", (0.18, 4.6, 0.28), (s * 0.5, 0.05, FLOOR - 0.12), "dark", bev=0.015))
for sy in (FY, RY):
    body.append(tube(f"axle{sy}", (-TX + 0.25, sy, R), (TX - 0.25, sy, R), 0.09, "dark"))
    body.append(ball(f"diff{sy}", 0.24, (0.15, sy, R), "dark", scale=(1.0, 0.9, 0.9)))
    for s in (-1, 1):
        body.append(cyl(f"coil{s}{sy}", 0.11, 0.9, (s * 0.62, sy + 0.18, (R + FLOOR) / 2 + 0.05), "chrome", rot=(0, math.radians(s * -14), 0), verts=12))
        body.append(cyl(f"coil_b{s}{sy}", 0.11, 0.9, (s * 0.62, sy - 0.18, (R + FLOOR) / 2 + 0.05), "chrome", rot=(0, math.radians(s * -14), 0), verts=12))
        body.append(tube(f"link{s}{sy}", (s * 0.5, sy + (0.9 if sy > 0 else -0.9), FLOOR - 0.2), (s * 0.5, sy, R + 0.05), 0.05, "metal"))
body.append(tube("driveshaft", (0.1, FY - 0.3, R + 0.1), (0.1, RY + 0.3, R + 0.15), 0.06, "metal"))

# Cab: a boxy old pickup, with a sloping windscreen and doors in primer.
cab_y = 0.55
body.append(box("cab", (2.0, 1.55, 1.0), (0, cab_y, FLOOR + 0.55), "paint", taper=(0.95, 0.8), bev=0.06))
body.append(box("hood", (1.9, 1.5, 0.62), (0, cab_y + 1.45, FLOOR + 0.36), "paint", taper=(0.97, 0.97), bev=0.06))
screen = box("screen", (1.6, 0.05, 0.55), (0, cab_y + 0.66, FLOOR + 0.82), "glass", bev=0.01)
screen.rotation_euler = (math.radians(-22), 0, 0)
body.append(screen)
for s in (-1, 1):
    part(f"door_{'l' if s < 0 else 'r'}", box(f"door{s}", (0.04, 1.1, 0.7), (s * 1.0, cab_y, FLOOR + 0.45), "rust", bev=0.01))
    body.append(box(f"window{s}", (0.03, 0.75, 0.35), (s * 0.97, cab_y + 0.05, FLOOR + 0.92), "glass", bev=0.01))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror{s}", (0.06, 0.16, 0.24), (s * 1.18, cab_y + 0.6, FLOOR + 0.9), "chrome", bev=0.01))
body.append(box("grille", (1.5, 0.08, 0.5), (0, cab_y + 2.2, FLOOR + 0.3), "dark", bev=0.02))
for k in range(8):
    body.append(box(f"grille_bar{k}", (0.05, 0.05, 0.46), (-0.6 + k * 0.17, cab_y + 2.25, FLOOR + 0.3), "chrome", bev=0))
for s in (-1, 1):
    body.append(cyl(f"headlamp{s}", 0.13, 0.08, (s * 0.7, cab_y + 2.22, FLOOR + 0.48), "lamp", rot=(math.pi / 2, 0, 0), bev=0))

# Snorkel up the right A-pillar, light bar on the roof.
part("snorkel", bent_tube("snorkel", [(0.92, cab_y + 1.2, FLOOR + 0.5), (1.06, cab_y + 0.75, FLOOR + 0.62), (1.02, cab_y + 0.6, FLOOR + 1.35), (1.0, cab_y + 0.72, FLOOR + 1.48)], 0.07, "dark"))
part("snorkel", box("snorkel_head", (0.18, 0.24, 0.16), (1.0, cab_y + 0.8, FLOOR + 1.5), "dark", bev=0.03))
part("lightbar", tube("lightbar", (-0.85, cab_y + 0.3, FLOOR + 1.18), (0.85, cab_y + 0.3, FLOOR + 1.18), 0.04, "dark"))
for k in range(5):
    part("lightbar", cyl(f"roof_lamp{k}", 0.09, 0.1, (-0.7 + k * 0.35, cab_y + 0.36, FLOOR + 1.24), "chrome", rot=(math.pi / 2, 0, 0)))
    part("lightbar", cyl(f"roof_lens{k}", 0.075, 0.01, (-0.7 + k * 0.35, cab_y + 0.415, FLOOR + 1.24), "lamp", rot=(math.pi / 2, 0, 0), bev=0))

# Winch bumper with a drum and a hook, and a row of studs.
part("winch_bumper", box("bumper_f", (2.3, 0.3, 0.32), (0, cab_y + 2.42, FLOOR - 0.05), "dark", bev=0.04))
part("winch_bumper", cyl("winch", 0.13, 0.7, (0, cab_y + 2.58, FLOOR + 0.05), "metal", rot=(0, math.pi / 2, 0), verts=14))
part("winch_bumper", tube("hook", (0, cab_y + 2.72, FLOOR + 0.05), (0, cab_y + 2.82, FLOOR - 0.12), 0.03, "chrome"))
for k in range(6):
    part("winch_bumper", spike(f"stud{k}", (-1.0 + k * 0.4, cab_y + 2.57, FLOOR - 0.05), (-1.0 + k * 0.4, cab_y + 2.75, FLOOR - 0.05), 0.05))

# Bed: rust walls, stacks up through it, a roll cage holding the spare.
bed_y = -1.25
body.append(box("bed", (2.05, 2.1, 0.12), (0, bed_y, FLOOR + 0.08), "metal", bev=0.02))
for s in (-1, 1):
    part(f"bedwall_{'l' if s < 0 else 'r'}", box(f"bedwall{s}", (0.05, 2.1, 0.55), (s * 1.0, bed_y, FLOOR + 0.4), "rust", bev=0.01))
    part(f"stack_{'l' if s < 0 else 'r'}", bent_tube(f"stack{s}", [(s * 0.6, bed_y + 0.8, FLOOR - 0.1), (s * 0.75, bed_y + 0.85, FLOOR + 0.3), (s * 0.75, bed_y + 0.85, FLOOR + 2.0), (s * 0.75, bed_y + 0.7, FLOOR + 2.12)], 0.08, "rust"))
    body.append(bent_tube(f"bedcage{s}", [(s * 0.95, bed_y - 0.95, FLOOR + 0.6), (s * 0.85, bed_y - 0.7, FLOOR + 1.35), (s * 0.85, bed_y + 0.85, FLOOR + 1.35), (s * 0.95, bed_y + 1.0, FLOOR + 0.6)], 0.045, "metal"))
part("tailgate", box("tailgate", (2.0, 0.05, 0.55), (0, bed_y - 1.05, FLOOR + 0.4), "rust", bev=0.01))
body.append(tube("cage_x", (-0.85, bed_y + 0.85, FLOOR + 1.35), (0.85, bed_y + 0.85, FLOOR + 1.35), 0.045, "metal"))
spare = wheel("spare", (0, 0, 0), 0.7, 0.5, knobs=22, spokes=6, deep_dish=True)
spare.rotation_euler = (0, math.radians(90), 0)
spare.location = (0, bed_y - 0.25, FLOOR + 0.5)
part("spare", spare)
for s in (-1, 1):
    body.append(box(f"taillamp{s}", (0.14, 0.04, 0.22), (s * 0.85, bed_y - 1.08, FLOOR + 0.35), "lamp", bev=0.01))
body.append(cyl("skull", 0.12, 0.18, (0, cab_y + 2.3, FLOOR + 0.7), "bone", verts=12))

# Fender flares: big rubber eyebrows over the tyres.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    for k, ang in enumerate((-45, 0, 45)):
        a = math.radians(ang)
        part(f"flare_{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}", box(f"flare{sx}{sy}{k}", (0.42, 0.62, 0.04), (sx * (TX - 0.05), sy + (R + 0.18) * math.sin(a), R + (R + 0.18) * math.cos(a)), "rubber", rot=(-a, 0, 0), bev=0.01))

join("body", body)
join_parts()
for (name, sx, sy) in (("wheel_fl", -1, FY), ("wheel_fr", 1, FY), ("wheel_rl", -1, RY), ("wheel_rr", 1, RY)):
    wheel(name, (sx * TX, sy, R), R, 0.62, knobs=28, spokes=8, deep_dish=True)
empty("fx_exhaust", (0.75, bed_y + 0.68, FLOOR + 2.14))
export(os.path.abspath(out))
