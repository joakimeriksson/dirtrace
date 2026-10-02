"""IRON MAW: an armoured war rig. Boxy cab behind slit-window armour, a blown V8 punching
through the hood, a spiked ram, twin smoke stacks, and a caged flatbed loaded with fuel drums
and spare tyres.

    blender -b -P tools/blender/build_rig.py -- models/vehicles/rig.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/rig.glb"
reset()

R = 0.62
body = []

# Ladder frame.
for s in (-1, 1):
    body.append(box(f"rail{s}", (0.16, 5.0, 0.26), (s * 0.55, 0.0, 0.92), "dark", bev=0.015))
for y in (-2.2, -1.0, 0.4, 1.7):
    body.append(box(f"xmember{y}", (1.1, 0.14, 0.14), (0, y, 0.92), "dark", bev=0.01))

# Cab: slab-sided, sloped roof, armour over the windscreen with slits.
cab_y = 0.55
body.append(box("cab", (2.05, 1.55, 1.05), (0, cab_y, 1.62), "paint", taper=(0.94, 0.85), bev=0.05))
part("roof", box("cab_roof", (1.95, 1.3, 0.12), (0, cab_y - 0.08, 2.2), "rust", bev=0.03))
# Windscreen armour: a sloped plate with three slits.
plate = box("screen_armour", (1.9, 0.06, 0.62), (0, cab_y + 0.78, 1.8), "rust", rot=(math.radians(18), 0, 0), bev=0.01)
part("screen", plate)
for k, z in enumerate((1.68, 1.82, 1.96)):
    part("screen", box(f"slit{k}", (1.5, 0.05, 0.045), (0, cab_y + 0.81 - (z - 1.8) * 0.33, z), "glass", rot=(math.radians(18), 0, 0), bev=0))
for s in (-1, 1):
    part(f"door_{'l' if s < 0 else 'r'}", box(f"door{s}", (0.04, 1.2, 0.75), (s * 1.03, cab_y, 1.55), "rust", bev=0.008))
    part(f"door_{'l' if s < 0 else 'r'}", bolts(f"door_bolts{s}", (s * 1.055, cab_y, 1.55), (0, 1, 0), (0, 0, 1), 5, 3, 0.26, 0.28, (s, 0, 0)))
    part(f"door_{'l' if s < 0 else 'r'}", box(f"window{s}", (0.03, 0.5, 0.16), (s * 1.06, cab_y + 0.25, 1.95), "glass", bev=0))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror{s}", (0.06, 0.2, 0.3), (s * 1.25, cab_y + 0.6, 1.95), "chrome", bev=0.01))
    part(f"mirror_{'l' if s < 0 else 'r'}", tube(f"mirror_arm{s}", (s * 1.03, cab_y + 0.6, 1.9), (s * 1.25, cab_y + 0.6, 1.95), 0.02))
    part(f"step_{'l' if s < 0 else 'r'}", box(f"step{s}", (0.3, 0.6, 0.06), (s * 0.95, cab_y, 0.85), "metal", bev=0.01))

# Hood and the blower bursting through it.
hood_y = 2.0
body.append(box("hood", (1.75, 1.35, 0.55), (0, hood_y, 1.42), "paint", taper=(0.95, 0.95), bev=0.05))
part("blower", box("blower", (0.42, 0.7, 0.26), (0, hood_y - 0.05, 1.82), "chrome", bev=0.04))
for k in range(3):
    part("blower", cyl(f"vstack{k}", 0.075, 0.24, (0, hood_y + 0.2 - k * 0.22, 2.06), "chrome", verts=18))
part("hoodscoop", box("hood_scoop", (0.6, 0.85, 0.16), (0, hood_y - 0.05, 2.06), "dark", taper=(0.85, 0.75), bev=0.03))
part("grille", box("grille", (1.5, 0.08, 0.7), (0, hood_y + 0.7, 1.32), "dark", bev=0.02))
for k in range(9):
    part("grille", box(f"grille_bar{k}", (0.04, 0.05, 0.66), (-0.6 + k * 0.15, hood_y + 0.75, 1.32), "chrome", bev=0))
for s in (-1, 1):
    part(f"lamp_{'l' if s < 0 else 'r'}", cyl(f"headlamp{s}", 0.14, 0.12, (s * 0.62, hood_y + 0.74, 1.72), "chrome", rot=(math.pi / 2, 0, 0)))
    part(f"lamp_{'l' if s < 0 else 'r'}", cyl(f"headlens{s}", 0.11, 0.02, (s * 0.62, hood_y + 0.8, 1.72), "lamp", rot=(math.pi / 2, 0, 0), bev=0))

# The ram: a cow-catcher wedge of plates with spikes.
ram_y = hood_y + 1.0
for k in range(7):
    x = -0.9 + k * 0.3
    part("ram", box(f"ram_bar{k}", (0.08, 0.06, 0.9), (x, ram_y - 0.05, 0.85), "rust", rot=(math.radians(-35), 0, math.radians(-x * 12)), bev=0.01))
part("ram", box("ram_top", (2.0, 0.16, 0.14), (0, ram_y - 0.25, 1.2), "dark", bev=0.02))
part("ram", box("ram_bottom", (2.2, 0.2, 0.12), (0, ram_y + 0.22, 0.48), "dark", bev=0.02))
for k in range(6):
    x = -0.85 + k * 0.34
    part("ram", spike(f"ram_spike{k}", (x, ram_y + 0.25, 0.5), (x * 1.05, ram_y + 0.75, 0.48), 0.06))
for k in range(4):
    x = -0.6 + k * 0.4
    part("ram", spike(f"top_spike{k}", (x, ram_y - 0.2, 1.25), (x, ram_y + 0.15, 1.45), 0.045))

# Fenders: angular steel over each wheel.
for (sx, sy) in ((-1, 1.85), (1, 1.85), (-1, -1.75), (1, -1.75)):
    part(f"fender{sx}{sy}", box(f"fender{sx}{sy}", (0.55, 1.4, 0.04), (sx * 1.22, sy, 1.42), "rust", rot=(0, math.radians(sx * 8), 0), bev=0.01))
    part(f"fender{sx}{sy}", box(f"flap{sx}{sy}", (0.5, 0.03, 0.4), (sx * 1.22, sy - 0.72, 1.2), "rubber", bev=0))

# Twin stacks behind the cab.
for s in (-1, 1):
    part(f"stack_{'l' if s < 0 else 'r'}", bent_tube(f"stack{s}", [(s * 0.7, cab_y - 0.85, 1.0), (s * 0.95, cab_y - 0.9, 1.3), (s * 0.95, cab_y - 0.9, 2.9), (s * 0.95, cab_y - 1.05, 3.05)], 0.09, "rust"))
    part(f"stack_{'l' if s < 0 else 'r'}", cyl(f"stack_cap{s}", 0.11, 0.1, (s * 0.95, cab_y - 1.08, 3.07), "dark", rot=(math.radians(60), 0, 0)))
    part(f"stack_{'l' if s < 0 else 'r'}", box(f"heatshield{s}", (0.04, 0.24, 0.9), (s * 1.06, cab_y - 0.9, 2.2), "chrome", bev=0.01))

# Flatbed with a cage, drums and spares.
bed_y = -1.55
body.append(box("bed", (2.25, 2.3, 0.14), (0, bed_y, 1.15), "metal", bev=0.02))
for s in (-1, 1):
    part(f"bedwall_{'l' if s < 0 else 'r'}", box(f"bedwall{s}", (0.05, 2.25, 0.45), (s * 1.1, bed_y, 1.45), "rust", bev=0.01))
    for k in range(4):
        y = bed_y + 1.0 - k * 0.66
        part(f"cage_{'l' if s < 0 else 'r'}", tube(f"cage_post{s}{k}", (s * 1.08, y, 1.2), (s * 1.0, y, 2.15), 0.04))
    part(f"cage_{'l' if s < 0 else 'r'}", tube(f"cage_rail{s}", (s * 1.0, bed_y + 1.0, 2.15), (s * 1.0, bed_y - 1.0, 2.15), 0.04))
for k in range(3):
    y = bed_y + 1.0 - k * 1.0
    body.append(tube(f"cage_x{k}", (-1.0, y, 2.15), (1.0, y, 2.15), 0.04))
for k, (x, y) in enumerate(((-0.55, bed_y + 0.6), (-0.05, bed_y + 0.65), (-0.5, bed_y + 0.05))):
    part(f"drum{k}", cyl(f"drum{k}", 0.29, 0.88, (x, y, 1.66), "paint" if k == 1 else "rust", verts=20))
    part(f"drum{k}", cyl(f"drum_rim{k}", 0.3, 0.04, (x, y, 1.82), "dark", verts=20, bev=0))
spare1 = wheel("spare1", (0.45, bed_y - 0.4, 1.55), 0.5, 0.34, knobs=18)
spare1.rotation_euler = (0, math.radians(90), 0)
spare1.location = (0.45, bed_y - 0.35, 1.42)
part("spare", spare1)
part("tailgate", box("tailgate", (2.2, 0.05, 0.5), (0, bed_y - 1.15, 1.42), "rust", bev=0.01))
part("bumper", bent_tube("rear_bumper", [(-1.1, bed_y - 1.3, 0.9), (-1.1, bed_y - 1.45, 0.9), (1.1, bed_y - 1.45, 0.9), (1.1, bed_y - 1.3, 0.9)], 0.06, "dark"))
for s in (-1, 1):
    body.append(cyl(f"tail{s}", 0.07, 0.05, (s * 0.9, bed_y - 1.2, 1.25), "lamp", rot=(math.pi / 2, 0, 0), bev=0))
    part(f"tank_{'l' if s < 0 else 'r'}", cyl(f"tank{s}", 0.25, 1.1, (s * 0.85, -0.25, 0.75), "chrome", rot=(math.pi / 2, 0, 0), verts=20))

# Roof: light bar and a row of spikes along the cab edge.
part("lightbar", tube("lightbar", (-0.9, cab_y + 0.45, 2.38), (0.9, cab_y + 0.45, 2.38), 0.04, "dark"))
for k in range(4):
    x = -0.66 + k * 0.44
    part("lightbar", cyl(f"roof_lamp{k}", 0.09, 0.12, (x, cab_y + 0.5, 2.42), "chrome", rot=(math.pi / 2, 0, 0)))
    part("lightbar", cyl(f"roof_lens{k}", 0.075, 0.02, (x, cab_y + 0.57, 2.42), "lamp", rot=(math.pi / 2, 0, 0), bev=0))
for k in range(6):
    y = cab_y + 0.5 - k * 0.24
    for s in (-1, 1):
        part("roofspikes", spike(f"roof_spike{k}{s}", (s * 0.95, y, 2.25), (s * 1.08, y, 2.48), 0.035))
part("skull", cyl("skull", 0.1, 0.16, (0, hood_y + 0.78, 1.95), "bone", verts=12))

# Axles and leaf springs, so the underside isn't empty from the chase cam.
for sy in (1.85, -1.75):
    body.append(tube(f"axle{sy}", (-1.0, sy, R), (1.0, sy, R), 0.07, "dark"))
    for s in (-1, 1):
        body.append(box(f"leaf{s}{sy}", (0.1, 1.1, 0.08), (s * 0.55, sy, R + 0.15), "metal", bev=0.01))
        body.append(cyl(f"shock{s}{sy}", 0.05, 0.4, (s * 0.75, sy + 0.2, R + 0.25), "chrome", verts=10))

join("body", body)
join_parts()
wheel("wheel_fl", (-1.2, 1.85, R), R, 0.46, knobs=24, deep_dish=True)
wheel("wheel_fr", (1.2, 1.85, R), R, 0.46, knobs=24, deep_dish=True)
wheel("wheel_rl", (-1.25, -1.75, R), R, 0.52, knobs=24, deep_dish=True)
wheel("wheel_rr", (1.25, -1.75, R), R, 0.52, knobs=24, deep_dish=True)
empty("fx_exhaust", (0.95, cab_y - 1.1, 3.1))
export(os.path.abspath(out))
