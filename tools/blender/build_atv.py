"""RATTLER: a scrapyard quad. Tube frame under moulded fenders, a fat saddle, a spiked front
rack, a rear rack with a jerrycan and a spare, upswept exhaust, and a goggled rider.

    blender -b -P tools/blender/build_atv.py -- models/vehicles/atv.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/atv.glb"
reset()

FR, RR = 0.31, 0.34      # tyre radii
FY, RY = 0.64, -0.6      # axles
FX, RX = 0.5, 0.52       # half track
COLUMN = Vector((0, 0.42, 0.72))   # bottom of the steering column
RAKE = math.radians(22)
body = []

# Frame: twin rails, cross members, the engine cradle.
for s in (-1, 1):
    body.append(bent_tube(f"rail{s}", [(s * 0.2, 0.75, 0.42), (s * 0.22, 0.3, 0.32), (s * 0.22, -0.5, 0.34), (s * 0.2, -0.8, 0.5)], 0.03, "dark"))
    body.append(tube(f"upper{s}", (s * 0.18, 0.55, 0.72), (s * 0.18, -0.75, 0.7), 0.026, "dark"))
    body.append(tube(f"post{s}", (s * 0.22, 0.3, 0.32), (s * 0.18, 0.3, 0.72), 0.025, "dark"))
    body.append(tube(f"post_r{s}", (s * 0.22, -0.4, 0.34), (s * 0.18, -0.4, 0.7), 0.025, "dark"))
    # Wishbones and swing arm (static: they read as suspension from the chase cam).
    for dz in (-0.04, 0.12):
        body.append(tube(f"wish{s}{dz}", (s * 0.18, FY + 0.12, 0.4 + dz), (s * (FX - 0.1), FY, FR + dz * 0.6), 0.018, "metal"))
        body.append(tube(f"wish_b{s}{dz}", (s * 0.18, FY - 0.12, 0.4 + dz), (s * (FX - 0.1), FY, FR + dz * 0.6), 0.018, "metal"))
    body.append(cyl(f"shock_f{s}", 0.035, 0.32, (s * 0.3, FY + 0.02, 0.52), "chrome", rot=(0, math.radians(s * -30), 0), verts=10))
body.append(tube("axle_r", (-RX + 0.12, RY, RR), (RX - 0.12, RY, RR), 0.035, "dark"))
body.append(box("swingarm", (0.3, 0.6, 0.08), (0, RY + 0.32, 0.36), "metal", bev=0.01))
body.append(cyl("shock_r", 0.04, 0.36, (0, -0.32, 0.55), "chrome", rot=(math.radians(-50), 0, 0), verts=10))

# Engine: a big single, finned, with a skid plate under it.
body.append(box("crankcase", (0.32, 0.42, 0.26), (0, 0.0, 0.4), "dark", bev=0.03))
body.append(box("cylinder", (0.18, 0.18, 0.26), (0, 0.12, 0.62), "metal", rot=(math.radians(-12), 0, 0), bev=0.02))
for k in range(5):
    body.append(box(f"fin{k}", (0.26, 0.24, 0.012), (0, 0.13, 0.56 + k * 0.035), "metal", rot=(math.radians(-12), 0, 0), bev=0))
body.append(box("skid", (0.46, 1.0, 0.03), (0, 0.15, 0.27), "rust", bev=0.01))
# Exhaust: out of the head, under the seat, up behind the rider.
body.append(bent_tube("pipe", [(0.06, 0.2, 0.66), (0.16, 0.05, 0.62), (0.22, -0.4, 0.66), (0.24, -0.78, 0.86)], 0.035, "rust"))
body.append(cyl("silencer", 0.055, 0.32, (0.24, -0.82, 0.92), "chrome", rot=(math.radians(-60), 0, 0), verts=14))

# Bodywork: tank, saddle, side plates, footboards.
body.append(box("tank", (0.36, 0.42, 0.18), (0, 0.28, 0.86), "paint", taper=(0.82, 0.86), bev=0.06))
body.append(cyl("tank_cap", 0.04, 0.03, (0, 0.32, 0.96), "chrome", verts=10))
body.append(box("seat", (0.34, 0.72, 0.11), (0, -0.25, 0.85), "leather", bev=0.04))
for s in (-1, 1):
    body.append(box(f"sideplate{s}", (0.03, 0.4, 0.22), (s * 0.19, -0.3, 0.72), "paint", bev=0.012))
    body.append(box(f"footboard{s}", (0.2, 0.42, 0.03), (s * 0.34, -0.02, 0.37), "metal", bev=0.006))
    for k in range(4):
        body.append(box(f"tread{s}{k}", (0.18, 0.02, 0.02), (s * 0.34, -0.18 + k * 0.1, 0.39), "dark", bev=0))
    # Fenders arching over the wheels, front and rear: three tilted plates each.
    for (cy, r, name) in ((FY, FR, "front"), (RY, RR, "rear")):
        plates = []
        for k, ang in enumerate((-50, 0, 50)):
            a = math.radians(ang)
            y = cy + (r + 0.12) * math.sin(a)
            z = r + (r + 0.12) * math.cos(a)
            plates.append(box(f"fender_{name}{s}{k}", (0.3, 0.26, 0.025), (s * (FX if name == "front" else RX), y, z), "paint", rot=(-a, 0, 0), bev=0.01))
        for p in plates:
            part(f"fender_{name}_{'l' if s < 0 else 'r'}", p)
    # Fender bridges along the side, joining front and rear.
    body.append(box(f"bridge{s}", (0.22, 0.6, 0.025), (s * 0.4, 0.02, 0.62), "paint", bev=0.008))

# Front rack: a bull bar with spikes and two lamps.
part("front_rack", bent_tube("bull", [(-0.38, 0.9, 0.42), (-0.32, 1.05, 0.55), (0.32, 1.05, 0.55), (0.38, 0.9, 0.42)], 0.025, "chrome"))
part("front_rack", tube("rack_f", (-0.3, 0.95, 0.74), (0.3, 0.95, 0.74), 0.02, "chrome"))
for s in (-1, 1):
    part("front_rack", tube(f"rack_post{s}", (s * 0.3, 0.95, 0.74), (s * 0.3, 0.75, 0.66), 0.018, "chrome"))
    part("front_rack", cyl(f"lamp{s}", 0.07, 0.08, (s * 0.15, 1.0, 0.8), "chrome", rot=(math.pi / 2, 0, 0)))
    part("front_rack", cyl(f"lens{s}", 0.058, 0.01, (s * 0.15, 1.045, 0.8), "lamp", rot=(math.pi / 2, 0, 0), bev=0))
for i, x in enumerate((-0.24, 0.0, 0.24)):
    part("front_rack", spike(f"spike{i}", (x, 1.06, 0.55), (x * 1.1, 1.28, 0.56), 0.03))

# Rear rack: a jerrycan, a spare tyre on its side, an aerial with a flag.
part("rear_rack", box("rack_r", (0.62, 0.42, 0.03), (0, -0.72, 0.9), "dark", bev=0.008))
for s in (-1, 1):
    part("rear_rack", tube(f"rack_r_post{s}", (s * 0.28, -0.55, 0.72), (s * 0.28, -0.6, 0.9), 0.018, "dark"))
part("rear_rack", box("can", (0.14, 0.3, 0.36), (-0.16, -0.72, 1.1), "paint", bev=0.02))
spare = wheel("spare", (0, 0, 0), 0.28, 0.2, knobs=14, spokes=4)
spare.rotation_euler = (0, math.pi / 2, 0)
spare.location = (0.14, -0.74, 1.03)
part("rear_rack", spare)
part("aerial", bent_tube("aerial", [(-0.28, -0.88, 0.9), (-0.3, -0.92, 1.6), (-0.32, -0.98, 1.95)], 0.008, "dark"))
part("aerial", box("flag", (0.01, 0.24, 0.16), (-0.32, -1.1, 1.86), "cloth", bev=0))
body.append(cyl("taillamp", 0.03, 0.03, (0, -0.94, 0.86), "lamp", rot=(math.pi / 2, 0, 0), bev=0))

# Steering: column, handlebars, a skull on the bar pad, all turning about the column.
steer = []
axis = Vector((0, -math.sin(RAKE), math.cos(RAKE)))
top = COLUMN + axis * 0.32
steer.append(tube("column", COLUMN, top, 0.025, "dark"))
bar_c = top + Vector((0, -0.02, 0.03))
steer.append(bent_tube("bars", [bar_c + Vector((-0.4, -0.06, 0.05)), bar_c + Vector((-0.2, 0, 0.0)), bar_c + Vector((0.2, 0, 0.0)), bar_c + Vector((0.4, -0.06, 0.05))], 0.016, "chrome"))
for s in (-1, 1):
    steer.append(cyl(f"grip{s}", 0.022, 0.13, bar_c + Vector((s * 0.36, -0.05, 0.045)), "rubber", rot=(0, math.pi / 2, math.radians(s * 10)), verts=10))
steer.append(box("bar_pad", (0.2, 0.06, 0.06), bar_c + Vector((0, 0.02, 0.03)), "dark", bev=0.02))
steer.append(ball("skull", 0.06, bar_c + Vector((0, 0.08, 0.08)), "bone", scale=(1, 0.8, 1.05)))
steer_pivot(join("steer", steer), COLUMN, RAKE)

# Rider: astride the saddle, hands on the grips, boots on the footboards.
grips = {s: bar_c + Vector((s * 0.36, -0.05, 0.045)) for s in (-1, 1)}
build_rider(hip=(0, -0.2, 1.0), chest=(0, 0.06, 1.36), neck=(0, 0.13, 1.48), grips=grips,
            knees={s: (s * 0.32, 0.22, 0.82) for s in (-1, 1)}, feet={s: (s * 0.34, -0.06, 0.38) for s in (-1, 1)})

join("body", body)
join_parts()
wheel("wheel_fl", (-FX, FY, FR), FR, 0.22, knobs=16, spokes=4)
wheel("wheel_fr", (FX, FY, FR), FR, 0.22, knobs=16, spokes=4)
wheel("wheel_rl", (-RX, RY, RR), RR, 0.28, knobs=18, spokes=4, deep_dish=True)
wheel("wheel_rr", (RX, RY, RR), RR, 0.28, knobs=18, spokes=4, deep_dish=True)
empty("fx_exhaust", (0.24, -0.98, 1.0))
export(os.path.abspath(out))
