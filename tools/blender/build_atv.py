"""RATTLER: a sport quad. Moulded fenders in the racer's colour over a gunmetal tube frame, a
long flat saddle, nerf bars, a front number plate with twin lamps, an alloy bumper and grab
bar, coil-overs at every corner, an upswept silencer, a whip flag, and a rider in motocross
kit. Number 12.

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
NUM = "12"
FRAME = "gunmetal"
body = []

# Frame: twin rails, posts, the engine cradle.
for s in (-1, 1):
    body.append(bent_tube(f"rail{s}", [(s * 0.2, 0.75, 0.42), (s * 0.22, 0.3, 0.32), (s * 0.22, -0.5, 0.34), (s * 0.2, -0.8, 0.5)], 0.03, FRAME))
    body.append(tube(f"upper{s}", (s * 0.18, 0.55, 0.72), (s * 0.18, -0.75, 0.7), 0.026, FRAME))
    body.append(tube(f"post{s}", (s * 0.22, 0.3, 0.32), (s * 0.18, 0.3, 0.72), 0.025, FRAME))
    body.append(tube(f"post_r{s}", (s * 0.22, -0.4, 0.34), (s * 0.18, -0.4, 0.7), 0.025, FRAME))
    # Front A-arms and a coil-over each side.
    for dz in (-0.04, 0.12):
        body.append(tube(f"wish{s}{dz}", (s * 0.18, FY + 0.12, 0.4 + dz), (s * (FX - 0.1), FY, FR + dz * 0.6), 0.018, FRAME))
        body.append(tube(f"wish_b{s}{dz}", (s * 0.18, FY - 0.12, 0.4 + dz), (s * (FX - 0.1), FY, FR + dz * 0.6), 0.018, FRAME))
    body += coilover(f"shock_f{s}", (s * 0.17, FY + 0.05, 0.72), (s * 0.36, FY + 0.02, 0.38), r=0.045, turns=6)
body.append(tube("axle_r", (-RX + 0.12, RY, RR), (RX - 0.12, RY, RR), 0.035, "dark"))
body.append(box("swingarm", (0.3, 0.6, 0.08), (0, RY + 0.32, 0.36), "alloy", bev=0.015))
body += coilover("shock_r", (0, -0.2, 0.74), (0, -0.48, 0.42), r=0.05, turns=6)

# Engine: a big single, finned, with a skid plate under it.
body.append(box("crankcase", (0.32, 0.42, 0.26), (0, 0.0, 0.4), "dark", bev=0.03))
body.append(box("cover", (0.04, 0.24, 0.18), (0.17, 0.0, 0.42), "alloy", bev=0.02))
body.append(box("cylinder", (0.18, 0.18, 0.26), (0, 0.12, 0.62), "alloy", rot=(math.radians(-12), 0, 0), bev=0.02))
for k in range(5):
    body.append(box(f"fin{k}", (0.26, 0.24, 0.012), (0, 0.13, 0.56 + k * 0.035), "alloy", rot=(math.radians(-12), 0, 0), bev=0))
body.append(box("skid", (0.46, 1.0, 0.03), (0, 0.15, 0.27), "alloy", bev=0.01))
# Exhaust: out of the head, under the seat, up behind the rider into a silencer.
body.append(bent_tube("pipe", [(0.06, 0.2, 0.66), (0.16, 0.05, 0.62), (0.22, -0.4, 0.66), (0.24, -0.78, 0.86)], 0.035, "chrome", res=2))
body.append(cyl("silencer", 0.06, 0.34, (0.24, -0.82, 0.92), "alloy", rot=(math.radians(60), 0, 0), verts=14))
body.append(cyl("silencer_cap", 0.062, 0.04, (0.24, -0.97, 1.0), "black", rot=(math.radians(60), 0, 0), verts=14))

# Bodywork. Front: a nose between two arched fenders, with the number plate and lamps.
nose = Shell("nose", [
    (0.22, 0.24, 0.2, 0.52, 0.82, 0.04, 0.08),
    (0.6, 0.27, 0.22, 0.5, 0.8, 0.04, 0.1),
    (0.95, 0.24, 0.2, 0.52, 0.7, 0.04, 0.08),
    (1.06, 0.18, 0.14, 0.56, 0.66, 0.03, 0.04),
], "paint", fine=5, smooth=50)
part("nose", nose.obj)
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    for (cy, r, name, x) in ((FY, FR, "front", FX - 0.02), (RY, RR, "rear", RX - 0.02)):
        rf = r + 0.1
        angs = (-75, -45, -15, 15, 45, 72) if name == "front" else (-70, -40, -10, 20, 50, 78)
        stations = [(cy + rf * math.sin(math.radians(a)), 0.17, 0.16, r + rf * math.cos(math.radians(a)) - 0.025, r + rf * math.cos(math.radians(a)) + 0.02, 0.012, 0.02) for a in angs]
        part(f"fender_{name}_{side}", Shell(f"fender_{name}{s}", stations, "paint", x=s * x, n=2).obj)
        edge = [(y, 0.012, 0.012, zb - 0.01, zt, 0.004, 0.004) for (y, _, _, zb, zt, _, _) in stations]
        part(f"fender_{name}_{side}", Shell(f"fender_{name}_edge{s}", edge, "black", x=s * (x + 0.17), n=1).obj)
part("nose", plate("front_plate", 0.32, 0.2, (0, 1.0, 0.66), (0, 1, 0.45), role="white", r=0.04, t=0.012))
part("nose", text("front_num", NUM, (0, 1.008, 0.664), 0.17, (0, 1, 0.45), role="black", bold=0.06))
for s in (-1, 1):
    body += lamp(f"lamp{s}", (s * 0.17, 0.95, 0.76), (0, 1, 0.1), square=(0.11, 0.06), depth=0.05, bezel="black")
# Tank, saddle, side plates with the number, footwells and nerf bars.
body.append(box("tank", (0.38, 0.42, 0.18), (0, 0.28, 0.86), "paint", taper=(0.82, 0.86), bev=0.06))
body.append(box("tank_stripe", (0.08, 0.43, 0.02), (0, 0.28, 0.955), "white", taper=(0.82, 0.86), bev=0.005))
body.append(cyl("tank_cap", 0.04, 0.03, (0, 0.34, 0.97), "chrome", verts=10))
body.append(Shell("seat", [(-0.72, 0.15, 0.13, 0.8, 0.88, 0.03, 0.05), (-0.3, 0.17, 0.15, 0.8, 0.92, 0.03, 0.06), (0.08, 0.16, 0.13, 0.82, 0.92, 0.03, 0.05)], "black", fine=5, smooth=50).obj)
rear = Shell("tail", [(-0.98, 0.2, 0.18, 0.72, 0.84, 0.03, 0.05), (-0.75, 0.24, 0.22, 0.66, 0.84, 0.04, 0.06), (-0.4, 0.24, 0.22, 0.62, 0.8, 0.04, 0.06)], "paint", fine=5, smooth=50)
part("tail", rear.obj)
for o in lamp("taillamp", (0, -0.99, 0.78), (0, -1, 0), square=(0.14, 0.05), depth=0.03, lens="taillamp", bezel="black"):
    part("tail", o)
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    px = s * 0.22
    body.append(box(f"sideplate{s}", (0.03, 0.42, 0.24), (px, -0.32, 0.7), "white", bev=0.012))
    body.append(text(f"side_num{s}", NUM, (px + s * 0.017, -0.32, 0.7), 0.17, (s, 0, 0), role="black", bold=0.06))
    body.append(box(f"footboard{s}", (0.2, 0.42, 0.03), (s * 0.34, -0.02, 0.37), "alloy", bev=0.006))
    for k in range(4):
        body.append(box(f"tread{s}{k}", (0.18, 0.02, 0.02), (s * 0.34, -0.18 + k * 0.1, 0.39), "dark", bev=0))
    part(f"nerf_{side}", bent_tube(f"nerf{s}", [(s * 0.22, 0.3, 0.36), (s * 0.46, 0.22, 0.38), (s * 0.48, -0.22, 0.38), (s * 0.24, -0.36, 0.36)], 0.02, "alloy"))
    part(f"nerf_{side}", tube(f"nerf_mid{s}", (s * 0.47, 0.0, 0.38), (s * 0.24, 0.0, 0.34), 0.016, "alloy"))
    body.append(text(f"tail_brand{s}", "RATTLER", (s * 0.233, -0.72, 0.77), 0.07, (s, 0, 0), role="white", width=0.26))

# Front bumper and rear grab bar, a whip flag.
part("front_rack", bent_tube("bumper", [(-0.3, 0.92, 0.4), (-0.26, 1.18, 0.46), (0.26, 1.18, 0.46), (0.3, 0.92, 0.4)], 0.024, "alloy"))
part("front_rack", tube("bumper_x", (-0.26, 1.18, 0.46), (-0.2, 1.06, 0.6), 0.018, "alloy"))
part("front_rack", tube("bumper_x2", (0.26, 1.18, 0.46), (0.2, 1.06, 0.6), 0.018, "alloy"))
part("rear_rack", bent_tube("grab", [(-0.24, -0.6, 0.78), (-0.24, -1.04, 0.74), (0.24, -1.04, 0.74), (0.24, -0.6, 0.78)], 0.022, "alloy"))
part("aerial", bent_tube("aerial", [(-0.24, -1.0, 0.76), (-0.27, -1.04, 1.6), (-0.3, -1.08, 1.95)], 0.008, "black"))
part("aerial", box("flag", (0.01, 0.24, 0.16), (-0.3, -1.2, 1.86), "accent", bev=0))
part("aerial", box("flag_band", (0.012, 0.24, 0.045), (-0.3, -1.2, 1.86), "white", bev=0))

# Steering: column, bars with a crossbar pad and hand guards, all turning about the column.
steer = []
axis = Vector((0, -math.sin(RAKE), math.cos(RAKE)))
top = COLUMN + axis * 0.32
steer.append(tube("column", COLUMN, top, 0.025, "dark"))
bar_c = top + Vector((0, -0.02, 0.03))
steer.append(bent_tube("bars", [bar_c + Vector((-0.4, -0.06, 0.05)), bar_c + Vector((-0.2, 0, 0.0)), bar_c + Vector((0.2, 0, 0.0)), bar_c + Vector((0.4, -0.06, 0.05))], 0.016, "alloy"))
for s in (-1, 1):
    steer.append(cyl(f"grip{s}", 0.022, 0.13, bar_c + Vector((s * 0.36, -0.05, 0.045)), "rubber", rot=(0, math.pi / 2, math.radians(s * 10)), verts=10))
    steer.append(box(f"guard{s}", (0.14, 0.04, 0.1), bar_c + Vector((s * 0.36, 0.04, 0.05)), "accent", rot=(0, 0, math.radians(s * 10)), bev=0.02))
steer.append(box("bar_pad", (0.22, 0.06, 0.06), bar_c + Vector((0, 0.02, 0.03)), "accent", bev=0.02))
steer_pivot(join("steer", steer), COLUMN, RAKE)

# Rider: astride the saddle, hands on the grips, boots on the footboards.
grips = {s: bar_c + Vector((s * 0.36, -0.05, 0.045)) for s in (-1, 1)}
build_rider(hip=(0, -0.2, 1.0), chest=(0, 0.06, 1.36), neck=(0, 0.13, 1.48), grips=grips,
            knees={s: (s * 0.32, 0.22, 0.82) for s in (-1, 1)}, feet={s: (s * 0.34, -0.06, 0.38) for s in (-1, 1)},
            number=NUM)

join("body", body)
join_parts()
tyre_wheel("wheel_fl", (-FX, FY, FR), FR, 0.22, tread="block", lugs=18, spokes=5, rim_ratio=0.56)
tyre_wheel("wheel_fr", (FX, FY, FR), FR, 0.22, tread="block", lugs=18, spokes=5, rim_ratio=0.56)
tyre_wheel("wheel_rl", (-RX, RY, RR), RR, 0.28, tread="mt", lugs=16, spokes=5, rim_ratio=0.56, dish=0.3)
tyre_wheel("wheel_rr", (RX, RY, RR), RR, 0.28, tread="mt", lugs=16, spokes=5, rim_ratio=0.56, dish=0.3)
exhaust("fx_exhaust", (0.24, -0.988, 1.01), (0, -0.866, 0.5), 0.052)
export(os.path.abspath(out))
