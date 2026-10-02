"""SANDCAT: a light, long-travel dune buggy built from scrap. Tube cage, blown V8 in the back,
armoured wedge nose with spikes, rusted side plates, spare tyre and jerrycans.

    blender -b -P tools/blender/build_buggy.py -- models/vehicles/buggy.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/buggy.glb"
reset()

FR = 0.42   # front tyre radius
RR = 0.48   # rear tyre radius
body = []

# Floor pan and side rails.
body.append(box("pan", (1.25, 2.9, 0.07), (0, 0.05, 0.5), "dark", bev=0.01))
for s in (-1, 1):
    body.append(tube(f"rail{s}", (s * 0.64, -1.45, 0.55), (s * 0.64, 1.55, 0.55), 0.045))
    body.append(tube(f"rail_hi{s}", (s * 0.64, -1.1, 0.95), (s * 0.6, 0.6, 0.85), 0.035))

# Roll cage: main hoop behind the seats, A-pillars, roof, braces.
hoop_y = -0.32
for s in (-1, 1):
    body.append(bent_tube(f"hoop{s}", [(s * 0.64, hoop_y, 0.55), (s * 0.6, hoop_y - 0.02, 1.25), (s * 0.48, hoop_y - 0.06, 1.55), (0, hoop_y - 0.08, 1.6)], 0.045))
    body.append(bent_tube(f"apillar{s}", [(s * 0.64, 0.75, 0.55), (s * 0.55, 0.55, 1.1), (s * 0.46, 0.25, 1.5)], 0.04))
    body.append(tube(f"roof{s}", (s * 0.46, 0.25, 1.5), (s * 0.48, hoop_y - 0.06, 1.55), 0.04))
    body.append(tube(f"brace_back{s}", (s * 0.52, hoop_y - 0.05, 1.45), (s * 0.55, -1.45, 0.8), 0.038))
    body.append(tube(f"door_bar{s}", (s * 0.66, 0.6, 0.62), (s * 0.66, hoop_y, 0.9), 0.035))
body.append(tube("roof_x", (-0.46, 0.25, 1.5), (0.46, 0.25, 1.5), 0.04))
body.append(tube("diag", (-0.48, hoop_y - 0.06, 1.55), (0.6, hoop_y, 0.6), 0.035))
body.append(tube("rear_x", (-0.58, -1.45, 0.8), (0.58, -1.45, 0.8), 0.04))

# Wedge nose with a rusted armour plate, bolts and a row of spikes.
nose = box("nose", (1.15, 1.05, 0.34), (0, 1.35, 0.68), "paint", taper=(0.85, 0.7), bev=0.03)
nose.rotation_euler = (math.radians(-9), 0, 0)
body.append(nose)
plate = box("nose_plate", (1.05, 0.62, 0.025), (0, 1.62, 0.86), "rust", rot=(math.radians(-14), 0, 0), bev=0.008)
part("noseplate", plate)
part("noseplate", bolts("nose_bolts", (0, 1.62, 0.875), (1, 0, 0), (0, 0.97, -0.24), 5, 2, 0.22, 0.5, (0, 0.24, 0.97)))
part("hoodscoop", box("hood_scoop", (0.36, 0.5, 0.12), (0, 1.15, 0.92), "dark", bev=0.02, taper=(0.8, 0.8)))
# Bull bar with spikes.
part("bullbar", bent_tube("bullbar", [(-0.7, 1.85, 0.42), (-0.62, 2.12, 0.5), (0.62, 2.12, 0.5), (0.7, 1.85, 0.42)], 0.045, "chrome"))
part("bullbar", tube("bull_up_l", (-0.35, 2.1, 0.5), (-0.3, 1.95, 0.9), 0.035, "chrome"))
part("bullbar", tube("bull_up_r", (0.35, 2.1, 0.5), (0.3, 1.95, 0.9), 0.035, "chrome"))
for i, x in enumerate((-0.5, -0.25, 0.0, 0.25, 0.5)):
    part("bullbar", spike(f"nose_spike{i}", (x, 2.13, 0.5), (x * 1.1, 2.48, 0.53), 0.05))
# Headlights in cages on the bull bar.
for s in (-1, 1):
    part("bullbar", cyl(f"lamp{s}", 0.1, 0.14, (s * 0.3, 2.0, 0.92), "chrome", rot=(math.pi / 2, 0, 0)))
    part("bullbar", cyl(f"lens{s}", 0.085, 0.02, (s * 0.3, 2.075, 0.92), "lamp", rot=(math.pi / 2, 0, 0), bev=0))

# Side armour: rusty plates bolted on.
for s in (-1, 1):
    p = box(f"side{s}", (0.03, 1.4, 0.38), (s * 0.69, 0.1, 0.72), "rust", rot=(0, math.radians(s * 6), 0), bev=0.006)
    part(f"side_{'l' if s < 0 else 'r'}", p)
    part(f"side_{'l' if s < 0 else 'r'}", bolts(f"side_bolts{s}", (s * 0.71, 0.1, 0.72), (0, 1, 0), (0, 0, 1), 6, 2, 0.24, 0.28, (s, 0, 0)))
    part(f"pod_{'l' if s < 0 else 'r'}", box(f"pod{s}", (0.18, 0.9, 0.18), (s * 0.76, -0.2, 0.42), "paint", bev=0.03))

# Cockpit: seats, wheel, dash.
for s in (-1, 1):
    body.append(box(f"seat{s}", (0.42, 0.45, 0.1), (s * 0.27, -0.05, 0.62), "leather", bev=0.03))
    body.append(box(f"seatback{s}", (0.42, 0.1, 0.62), (s * 0.27, -0.27, 0.95), "leather", rot=(math.radians(-12), 0, 0), bev=0.04))
body.append(box("dash", (1.1, 0.2, 0.22), (0, 0.62, 0.92), "dark", bev=0.02))
wheel_obj = cyl("steering", 0.16, 0.03, (-0.27, 0.45, 1.0), "leather", rot=(math.radians(60), 0, 0), verts=20)
body.append(wheel_obj)
body.append(tube("column", (-0.27, 0.62, 0.86), (-0.27, 0.45, 1.0), 0.02, "dark"))

# The engine: a blown V8 sitting out in the open behind the cage.
eng_y = -1.05
body.append(box("block", (0.62, 0.7, 0.42), (0, eng_y, 0.82), "dark", bev=0.03))
for s in (-1, 1):
    head = box(f"head{s}", (0.2, 0.68, 0.18), (s * 0.3, eng_y, 1.04), "metal", rot=(0, math.radians(s * 30), 0), bev=0.02)
    body.append(head)
    for k in range(4):
        # Exhaust headers sweeping back and out, joined into a collector each side.
        y = eng_y + 0.25 - k * 0.17
        part(f"exhaust_{'l' if s < 0 else 'r'}", bent_tube(f"header{s}{k}", [(s * 0.4, y, 0.98), (s * 0.55, y - 0.05, 0.92), (s * 0.62, eng_y - 0.45, 0.9), (s * 0.6, -1.7, 1.05)], 0.025, "rust"))
    part(f"exhaust_{'l' if s < 0 else 'r'}", cyl(f"pipe_tip{s}", 0.06, 0.25, (s * 0.6, -1.8, 1.1), "rust", rot=(math.radians(70), 0, 0)))
part("blower", box("blower", (0.34, 0.5, 0.2), (0, eng_y, 1.2), "chrome", bev=0.03))
for k, y in enumerate((eng_y + 0.12, eng_y - 0.12)):
    part("blower", cyl(f"stack{k}", 0.07, 0.22, (0, y, 1.42), "chrome", verts=18))
part("blower", box("scoop", (0.4, 0.42, 0.14), (0, eng_y + 0.05, 1.42), "paint", taper=(0.9, 0.7), bev=0.03))
part("fan", cyl("radiator_fan", 0.22, 0.05, (0, -1.6, 0.85), "dark", rot=(math.pi / 2, 0, 0), verts=24))

# Rear: fenders over the big tyres, spare tyre on the cage, jerrycans.
for s in (-1, 1):
    f = box(f"fender{s}", (0.38, 1.05, 0.03), (s * 0.98, -1.25, 1.0), "rust", rot=(0, math.radians(s * 12), 0), bev=0.006)
    part(f"fender_{'l' if s < 0 else 'r'}", f)
    part(f"can_{'l' if s < 0 else 'r'}", box(f"can{s}", (0.14, 0.32, 0.42), (s * 0.5, -1.55, 1.0), "paint", bev=0.02))
spare = wheel("spare", (0, -0.55, 1.6), 0.36, 0.24, knobs=16)
spare.rotation_euler = (0, 0, math.pi / 2)
spare.location = (0, -0.48, 1.2)
spare.rotation_euler = (math.radians(75), 0, math.pi / 2)
part("spare", spare)
part("aerial", bent_tube("aerial", [(0.45, hoop_y - 0.06, 1.55), (0.47, hoop_y - 0.1, 2.3), (0.5, hoop_y - 0.2, 2.6)], 0.008, "dark"))
part("aerial", box("flag", (0.01, 0.28, 0.18), (0.5, hoop_y - 0.3, 2.5), "cloth", bev=0))
skull = cyl("skull", 0.08, 0.12, (0, 1.9, 0.98), "bone", verts=12)
part("skull", skull)

# Shock towers and coilovers (static: they read as suspension from the chase cam).
for (sx, sy, r) in ((-1, 1.35, FR), (1, 1.35, FR), (-1, -1.25, RR), (1, -1.25, RR)):
    body.append(tube(f"arm_lo{sx}{sy}", (sx * 0.6, sy + 0.2, 0.5), (sx * 0.82, sy, r), 0.03, "metal"))
    body.append(tube(f"arm_lo2{sx}{sy}", (sx * 0.6, sy - 0.2, 0.5), (sx * 0.82, sy, r), 0.03, "metal"))
    body.append(cyl(f"coil{sx}{sy}", 0.06, 0.5, (sx * 0.72, sy, (r + 1.0) / 2 + 0.05), "chrome", rot=(0, math.radians(-sx * 25), 0), verts=12))

chassis = join("body", body)
join_parts()
wheel("wheel_fl", (-0.95, 1.35, FR), FR, 0.3)
wheel("wheel_fr", (0.95, 1.35, FR), FR, 0.3)
wheel("wheel_rl", (-1.0, -1.25, RR), RR, 0.42, deep_dish=True)
wheel("wheel_rr", (1.0, -1.25, RR), RR, 0.42, deep_dish=True)
empty("fx_exhaust", (0.6, -1.9, 1.15))
export(os.path.abspath(out))
