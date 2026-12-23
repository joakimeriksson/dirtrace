"""BONESHAKER: a big-single motocross bike. Plastics in the racer's colour with white number
plates, gold upside-down forks, wire wheels on knobbly tyres, a high four-stroke silencer, a
chain you can see, and a rider in motocross kit. Number 44.

    blender -b -P tools/blender/build_bike.py -- models/vehicles/bike.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/bike.glb"
reset()

R = 0.36
FY = 0.78    # front axle
RY = -0.72   # rear axle
HEAD = Vector((0, 0.5, 1.0))   # steering head
RAKE = math.radians(26)
NUM = "44"
FRAME = "alloy"
body = []

# Frame: backbone, twin down tubes, sub-frame; an alloy swingarm with the chain and sprocket.
body.append(bent_tube("backbone", [HEAD, (0, 0.2, 0.98), (0, -0.2, 0.88)], 0.035, FRAME))
for s in (-1, 1):
    body.append(bent_tube(f"downtube{s}", [HEAD - Vector((0, 0.02, 0.08)), (s * 0.06, 0.38, 0.55), (s * 0.08, 0.12, 0.32), (s * 0.08, -0.2, 0.36), (s * 0.08, -0.2, 0.88)], 0.03, FRAME))
    body.append(tube(f"subframe{s}", (s * 0.08, -0.2, 0.86), (s * 0.08, -0.75, 0.98), 0.022, FRAME))
    body.append(tube(f"subframe_lo{s}", (s * 0.08, -0.2, 0.5), (s * 0.08, -0.62, 0.95), 0.018, FRAME))
    body.append(box(f"swingarm{s}", (0.04, 0.7, 0.08), (s * 0.1, (RY - 0.12) / 2, (R + 0.42) / 2), FRAME, rot=(math.atan2(0.42 - R, 0.6), 0, 0), bev=0.015))
    body.append(cyl(f"peg{s}", 0.025, 0.14, (s * 0.2, -0.12, 0.42), "dark", rot=(0, math.pi / 2, 0), verts=8))
body.append(bent_tube("chain_top", [(-0.13, 0.1, 0.44), (-0.13, RY, R + 0.1)], 0.012, "dark", res=0))
body.append(bent_tube("chain_bot", [(-0.13, 0.1, 0.36), (-0.13, RY, R - 0.1)], 0.012, "dark", res=0))
body.append(orient(cyl("sprocket_r", 0.1, 0.008, (0, 0, 0), "gunmetal", verts=24, bev=0), (-0.13, RY, R), (1, 0, 0)))
body.append(orient(cyl("sprocket_f", 0.05, 0.015, (0, 0, 0), "dark", verts=12, bev=0), (-0.13, 0.1, 0.4), (1, 0, 0)))
body.append(orient(cyl("disc_r", 0.11, 0.008, (0, 0, 0), "chrome", verts=20, bev=0), (0.13, RY, R), (1, 0, 0)))
body += coilover("shock", (0, -0.2, 0.86), (0, -0.4, 0.46), r=0.05, turns=7)

# Engine: a finned four-stroke single, crankcase covers, a high-mounted silencer.
body.append(box("crankcase", (0.22, 0.38, 0.28), (0, 0.12, 0.42), "dark", bev=0.03))
body.append(box("cylinder", (0.16, 0.16, 0.24), (0, 0.22, 0.66), "alloy", rot=(math.radians(15), 0, 0), bev=0.02))
body.append(box("head", (0.2, 0.2, 0.08), (0, 0.25, 0.8), "dark", rot=(math.radians(15), 0, 0), bev=0.02))
for k in range(4):
    body.append(box(f"fin{k}", (0.24, 0.22, 0.012), (0, 0.24 - k * 0.01, 0.6 + k * 0.04), "alloy", rot=(math.radians(15), 0, 0), bev=0))
body.append(orient(cyl("clutch", 0.11, 0.05, (0, 0, 0), "gold", verts=20, bev=0.01), (0.12, 0.08, 0.42), (1, 0, 0)))
body.append(orient(cyl("ignition", 0.1, 0.04, (0, 0, 0), "dark", verts=20, bev=0.01), (-0.12, 0.12, 0.42), (-1, 0, 0)))
part("pipe", bent_tube("header", [(0, 0.34, 0.74), (0.06, 0.44, 0.64), (0.1, 0.36, 0.44), (0.14, 0.05, 0.42), (0.16, -0.22, 0.64), (0.17, -0.38, 0.75)], 0.032, "chrome", res=2))
part("pipe", cyl("silencer", 0.07, 0.44, (0.17, -0.55, 0.84), "alloy", rot=(math.radians(62), 0, 0), verts=16))
part("pipe", cyl("silencer_cap", 0.072, 0.05, (0.18, -0.76, 0.95), "black", rot=(math.radians(62), 0, 0), verts=16))
part("pipe", cyl("silencer_band", 0.074, 0.03, (0.17, -0.44, 0.78), "black", rot=(math.radians(62), 0, 0), verts=16))

# Plastics: tank, radiator shrouds with the sponsor, the long flat seat, side number plates,
# the rear fender sweeping up to the tail lamp.
part("tank", box("tank", (0.3, 0.46, 0.2), (0, 0.22, 1.0), "paint", taper=(0.75, 0.9), bev=0.07))
part("tank", cyl("tank_cap", 0.035, 0.03, (0, 0.3, 1.11), "black", verts=10))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    shroud = Shell(f"shroud{s}", [
        (0.18, 0.025, 0.025, 0.66, 1.06, 0.01, 0.01),
        (0.42, 0.025, 0.025, 0.58, 1.06, 0.01, 0.01),
        (0.56, 0.02, 0.02, 0.66, 0.98, 0.01, 0.01),
    ], "paint", x=s * 0.17, fine=5, smooth=50)
    part(f"shroud_{side}", shroud.obj)
    part(f"shroud_{side}", text(f"shroud_brand{s}", "BRUSVERK", (s * 0.197, 0.36, 0.86), 0.09, (s, 0, 0), (0, 0.4, 1), role="white", width=0.34))
    part(f"shroud_{side}", box(f"shroud_flash{s}", (0.012, 0.36, 0.04), (s * 0.197, 0.36, 0.74), "white", rot=(math.radians(22), 0, 0), bev=0.004))
    # Radiator behind the shroud.
    body.append(box(f"radiator{s}", (0.04, 0.18, 0.28), (s * 0.12, 0.42, 0.78), "black", bev=0.01))
    part(f"sideplate_{side}", Shell(f"sideplate{s}", [
        (-0.7, 0.012, 0.012, 0.86, 1.02, 0.004, 0.004),
        (-0.24, 0.016, 0.016, 0.7, 1.0, 0.04, 0.02),
    ], "white", x=s * 0.12, fine=5, smooth=50).obj)
    part(f"sideplate_{side}", text(f"side_num{s}", NUM, (s * 0.137, -0.45, 0.9), 0.17, (s, 0, 0), role="black", bold=0.06))
part("seat", Shell("seat", [(-0.86, 0.1, 0.09, 1.0, 1.06, 0.02, 0.04), (-0.3, 0.13, 0.12, 0.98, 1.08, 0.02, 0.05), (0.15, 0.12, 0.1, 1.02, 1.12, 0.02, 0.05)], "black", fine=5, smooth=50).obj)
part("rear_fender", Shell("rear_fender", [
    (-1.16, 0.06, 0.05, 1.1, 1.13, 0.01, 0.01),
    (-0.86, 0.12, 0.1, 0.99, 1.04, 0.01, 0.02),
    (-0.6, 0.12, 0.11, 0.94, 1.0, 0.01, 0.02),
], "paint", fine=5, smooth=50).obj)
for o in lamp("taillamp", (0, -1.06, 1.06), (0, -1, 0.3), square=(0.1, 0.04), depth=0.03, lens="taillamp", bezel="black"):
    part("rear_fender", o)

# Steering: gold upside-down forks with guards, bars with a pad and hand guards, the high
# front fender and the number plate, all turning about the raked head.
steer = []
axis = Vector((0, -math.sin(RAKE), math.cos(RAKE)))
for s in (-1, 1):
    top = HEAD + Vector((s * 0.09, 0, 0)) + axis * 0.12
    bottom = Vector((s * 0.09, FY, R))
    steer.append(tube(f"outer{s}", top, top.lerp(bottom, 0.5), 0.042, "gold", verts=14))
    steer.append(tube(f"stanchion{s}", top.lerp(bottom, 0.45), bottom, 0.03, "chrome", verts=12))
    steer.append(box(f"guard{s}", (0.03, 0.08, 0.26), top.lerp(bottom, 0.78) + Vector((s * 0.02, 0.03, 0)), "white", rot=(-RAKE, 0, 0), bev=0.01))
    steer.append(orient(cyl(f"axle_nut{s}", 0.04, 0.05, (0, 0, 0), "alloy", verts=10, bev=0.005), bottom + Vector((s * 0.02, 0, 0)), (s, 0, 0)))
steer.append(orient(cyl("disc_f", 0.13, 0.008, (0, 0, 0), "chrome", verts=24, bev=0), (-0.06, FY, R), (1, 0, 0)))
steer.append(box("caliper", (0.04, 0.1, 0.12), (-0.075, FY - 0.08, R + 0.1), "gold", bev=0.015))
steer.append(box("triple_top", (0.28, 0.1, 0.04), HEAD + axis * 0.12, "gold", rot=(-RAKE, 0, 0), bev=0.012))
steer.append(box("triple_bot", (0.28, 0.1, 0.05), HEAD - axis * 0.06, "gold", rot=(-RAKE, 0, 0), bev=0.012))
bar_c = HEAD + axis * 0.2 + Vector((0, -0.06, 0))
steer.append(bent_tube("bars", [bar_c + Vector((-0.38, -0.08, 0.06)), bar_c + Vector((-0.2, 0, 0.02)), bar_c + Vector((0.2, 0, 0.02)), bar_c + Vector((0.38, -0.08, 0.06))], 0.016, "alloy"))
steer.append(box("bar_pad", (0.2, 0.06, 0.06), bar_c + Vector((0, 0.0, 0.05)), "accent", bev=0.02))
for s in (-1, 1):
    steer.append(cyl(f"grip{s}", 0.022, 0.13, bar_c + Vector((s * 0.34, -0.07, 0.055)), "rubber", rot=(0, math.pi / 2, math.radians(s * 12)), verts=10))
    steer.append(box(f"handguard{s}", (0.16, 0.028, 0.085), bar_c + Vector((s * 0.34, 0.02, 0.06)), "paint", rot=(0, 0, math.radians(s * 12)), bev=0.02))
# Number plate with a small lamp, and the high front fender with a white stripe.
plate_c = HEAD + axis * 0.04 + Vector((0, 0.13, 0))
plate_n = Vector((0, math.cos(RAKE), math.sin(RAKE)))
steer.append(plate("number_plate", 0.3, 0.26, plate_c, plate_n, axis, "white", r=0.05, t=0.02))
steer.append(text("plate_num", NUM, plate_c + plate_n * 0.013, 0.17, plate_n, axis, "black", bold=0.06))
for o in lamp("headlamp", plate_c + plate_n * 0.01 - axis * 0.1, plate_n, square=(0.1, 0.04), depth=0.02, bezel="black"):
    steer.append(o)
fender_z = R + R * 1.065 + 0.07
steer.append(Shell("front_fender", [
    (FY - 0.32, 0.075, 0.07, fender_z - 0.04, fender_z, 0.01, 0.03),
    (FY + 0.05, 0.085, 0.08, fender_z - 0.02, fender_z + 0.03, 0.01, 0.03),
    (FY + 0.38, 0.07, 0.06, fender_z - 0.07, fender_z - 0.04, 0.01, 0.02),
], "paint", fine=5, smooth=50).obj)
steer.append(Shell("front_fender_stripe", [(FY - 0.2, 0.025, 0.025, fender_z - 0.01, fender_z + 0.006, 0.004, 0.004), (FY + 0.05, 0.025, 0.025, fender_z + 0.01, fender_z + 0.036, 0.004, 0.004), (FY + 0.3, 0.025, 0.025, fender_z - 0.05, fender_z - 0.034, 0.004, 0.004)], "white", n=1).obj)
steer_pivot(join("steer", steer), HEAD, RAKE)

# Rider: seated, hands on the grips, boots on the pegs. The game poses the segments every
# frame (lean, crouch, stand up in the air) and turns them into a ragdoll in a crash.
build_rider(hip=(0, -0.38, 1.12), chest=(0, -0.08, 1.48), neck=(0, 0.0, 1.6),
            grips={s: bar_c + Vector((s * 0.34, -0.07, 0.055)) for s in (-1, 1)},
            knees={s: (s * 0.2, 0.15, 0.9) for s in (-1, 1)}, feet={s: (s * 0.2, -0.12, 0.45) for s in (-1, 1)},
            number=NUM)

join("body", body)
join_parts()
tyre_wheel("wheel_f", (0, FY, R), R, 0.16, tread="mx", lugs=20, rim="wire", rim_role="black", spokes=28, rim_ratio=0.74, beadlock=None, outward=0, hub_role="alloy")
tyre_wheel("wheel_r", (0, RY, R), R, 0.2, tread="mx", lugs=20, rim="wire", rim_role="black", spokes=28, rim_ratio=0.7, beadlock=None, outward=0, hub_role="alloy")
exhaust("fx_exhaust", (0.18, -0.782, 0.962), (0, -0.88, 0.47), 0.06)
export(os.path.abspath(out))
