"""BONESHAKER: a big-single motocross bike. Plastics in the racer's colour with white number
plates, gold upside-down forks, laced wheels on round-section knobbly tyres, a high four-stroke silencer, a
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
RAKE = math.atan2(FY - HEAD.y, HEAD.z - R)   # the fork legs run down the steering axis
PIVOT = Vector((0, 0.0, 0.42))               # swingarm bolt
SHOCK_TOP, SHOCK_FOOT = Vector((0, -0.17, 0.87)), Vector((0, -0.23, 0.47))
NUM = "44"
FRAME = "alloy"
body = []

# Frame: backbone, twin down tubes, sub-frame; an alloy swingarm with the chain and sprocket.
body.append(bent_tube("backbone", [HEAD, (0, 0.2, 0.98), (0, -0.2, 0.88)], 0.035, FRAME))
for s in (-1, 1):
    body.append(bent_tube(f"downtube{s}", [HEAD - Vector((0, 0.02, 0.08)), (s * 0.06, 0.31, 0.58), (s * 0.08, 0.12, 0.32), (s * 0.08, -0.2, 0.36), (s * 0.08, -0.2, 0.88)], 0.03, FRAME))
    body.append(tube(f"subframe{s}", (s * 0.08, -0.2, 0.86), (s * 0.08, -0.75, 0.98), 0.022, FRAME))
    body.append(tube(f"subframe_lo{s}", (s * 0.1, -0.16, 0.5), (s * 0.115, -0.62, 0.95), 0.018, FRAME))
    body.append(cyl(f"peg{s}", 0.025, 0.14, (s * 0.2, -0.12, 0.42), "dark", rot=(0, math.pi / 2, 0), verts=8))
body.append(orient(cyl("sprocket_f", 0.05, 0.015, (0, 0, 0), "dark", verts=12, bev=0), (-0.13, 0.1, 0.4), (1, 0, 0)))

# Swingarm: two alloy arms and a cross-brace on the pivot bolt, carrying the chain, its guide and
# the rear caliper. The game swings it with the rear wheel, and squeezes the shock to match.
swing = []
axle = Vector((0, RY, R))
for s in (-1, 1):
    a, b = PIVOT + Vector((s * 0.105, 0, 0)), axle + Vector((s * 0.105, -0.05, 0))
    swing.append(box(f"arm{s}", (0.034, (b - a).length, 0.075), (a + b) / 2, "alloy", rot=(math.atan2(a.z - b.z, a.y - b.y), 0, 0), bev=0.014))
    swing.append(box(f"axle_block{s}", (0.042, 0.1, 0.06), axle + Vector((s * 0.105, 0, 0)), "gunmetal", bev=0.01))
    swing.append(orient(cyl(f"axle_nut_r{s}", 0.022, 0.03, (0, 0, 0), "chrome", verts=6, bev=0), axle + Vector((s * 0.135, 0, 0)), (s, 0, 0)))
swing.append(box("brace", (0.21, 0.07, 0.08), PIVOT.lerp(axle, 0.34) + Vector((0, 0, 0.01)), "alloy", bev=0.02))
swing.append(orient(cyl("pivot_bolt", 0.026, 0.27, (0, 0, 0), "gunmetal", verts=12, bev=0.004), PIVOT, (1, 0, 0)))
swing.append(bent_tube("chain_top", [(-0.13, 0.09, 0.445), (-0.13, RY, R + 0.1)], 0.011, "dark", res=0))
swing.append(bent_tube("chain_bot", [(-0.13, 0.09, 0.36), (-0.13, RY, R - 0.1)], 0.011, "dark", res=0))
swing.append(box("chain_guide", (0.03, 0.08, 0.06), (-0.13, RY + 0.17, R - 0.085), "black", bev=0.01))
swing.append(box("caliper_r", (0.04, 0.09, 0.07), (0.07, RY + 0.1, R + 0.05), "gold", bev=0.012))
shock = coilover("shock_m", SHOCK_TOP, SHOCK_FOOT, r=0.048, turns=7)

# Engine: a finned four-stroke single, crankcase covers, a high-mounted silencer.
body.append(box("crankcase", (0.22, 0.38, 0.28), (0, 0.12, 0.42), "dark", bev=0.03))
body.append(box("cylinder", (0.16, 0.16, 0.24), (0, 0.22, 0.66), "alloy", rot=(math.radians(15), 0, 0), bev=0.02))
body.append(box("head", (0.2, 0.2, 0.08), (0, 0.25, 0.8), "dark", rot=(math.radians(15), 0, 0), bev=0.02))
for k in range(4):
    body.append(box(f"fin{k}", (0.24, 0.22, 0.012), (0, 0.24 - k * 0.01, 0.6 + k * 0.04), "alloy", rot=(math.radians(15), 0, 0), bev=0))
body.append(orient(cyl("clutch", 0.11, 0.05, (0, 0, 0), "gold", verts=20, bev=0.01), (0.12, 0.08, 0.42), (1, 0, 0)))
body.append(orient(cyl("ignition", 0.1, 0.04, (0, 0, 0), "dark", verts=20, bev=0.01), (-0.12, 0.12, 0.42), (-1, 0, 0)))
part("pipe", bent_tube("header", [(0, 0.34, 0.74), (0.07, 0.31, 0.62), (0.12, 0.27, 0.44), (0.14, 0.05, 0.42), (0.16, -0.22, 0.64), (0.17, -0.38, 0.75)], 0.032, "chrome", res=2))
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
    ], "paint", x=s * 0.195, fine=5, smooth=50)
    part(f"shroud_{side}", shroud.obj)
    part(f"shroud_{side}", text(f"shroud_brand{s}", "BRUSVERK", (s * 0.222, 0.36, 0.86), 0.09, (s, 0, 0), (0, 0.4, 1), role="white", width=0.34))
    part(f"shroud_{side}", box(f"shroud_flash{s}", (0.012, 0.36, 0.04), (s * 0.222, 0.36, 0.74), "white", rot=(math.radians(22), 0, 0), bev=0.004))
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
steer, fork = [], []   # what turns with the bars; what also slides up and down with the wheel
axis = Vector((0, -math.sin(RAKE), math.cos(RAKE)))
for s in (-1, 1):
    top = HEAD + Vector((s * 0.09, 0, 0)) + axis * 0.12
    bottom = Vector((s * 0.09, FY, R))
    steer.append(tube(f"outer{s}", top, top.lerp(bottom, 0.56), 0.042, "gold", verts=14))
    fork.append(tube(f"stanchion{s}", top.lerp(bottom, 0.3), bottom, 0.03, "chrome", verts=12))
    fork.append(box(f"guard{s}", (0.03, 0.075, 0.24), top.lerp(bottom, 0.86) + Vector((s * 0.02, 0.03, 0)), "white", rot=(-RAKE, 0, 0), bev=0.01))
    fork.append(orient(cyl(f"axle_nut{s}", 0.04, 0.05, (0, 0, 0), "alloy", verts=10, bev=0.005), bottom + Vector((s * 0.02, 0, 0)), (s, 0, 0)))
fork.append(box("caliper", (0.04, 0.1, 0.12), (-0.075, FY - 0.08, R + 0.1), "gold", bev=0.015))
steer.append(box("triple_top", (0.28, 0.1, 0.04), HEAD + axis * 0.12, "gold", rot=(-RAKE, 0, 0), bev=0.012))
steer.append(box("triple_bot", (0.28, 0.1, 0.05), HEAD - axis * 0.06, "gold", rot=(-RAKE, 0, 0), bev=0.012))
bar_c = HEAD + axis * 0.2 + Vector((0, -0.06, 0))
steer.append(bent_tube("bars", [bar_c + Vector((-0.38, -0.08, 0.06)), bar_c + Vector((-0.2, 0, 0.02)), bar_c + Vector((0.2, 0, 0.02)), bar_c + Vector((0.38, -0.08, 0.06))], 0.016, "alloy"))
steer.append(box("bar_pad", (0.2, 0.06, 0.06), bar_c + Vector((0, 0.0, 0.05)), "accent", bev=0.02))
for s in (-1, 1):
    steer.append(cyl(f"grip{s}", 0.022, 0.13, bar_c + Vector((s * 0.34, -0.07, 0.055)), "rubber", rot=(0, math.pi / 2, math.radians(s * 12)), verts=10))
    steer.append(box(f"handguard{s}", (0.16, 0.028, 0.085), bar_c + Vector((s * 0.34, 0.02, 0.06)), "paint", rot=(0, 0, math.radians(s * 12)), bev=0.02))
# Number plate with a small lamp, and the high front fender with a white stripe.
plate_c = HEAD + axis * 0.1 + Vector((0, 0.13, 0))
plate_n = Vector((0, math.cos(RAKE), math.sin(RAKE)))
steer.append(plate("number_plate", 0.3, 0.26, plate_c, plate_n, axis, "white", r=0.05, t=0.02))
steer.append(text("plate_num", NUM, plate_c + plate_n * 0.013, 0.17, plate_n, axis, "black", bold=0.06))
for o in lamp("headlamp", plate_c + plate_n * 0.01 - axis * 0.1, plate_n, square=(0.1, 0.04), depth=0.02, bezel="black"):
    steer.append(o)
fender_z = 0.95   # high: the wheel comes up 15 cm under it
steer.append(Shell("front_fender", [
    (FY - 0.32, 0.075, 0.07, fender_z - 0.04, fender_z, 0.01, 0.03),
    (FY + 0.05, 0.085, 0.08, fender_z - 0.02, fender_z + 0.03, 0.01, 0.03),
    (FY + 0.38, 0.07, 0.06, fender_z - 0.07, fender_z - 0.04, 0.01, 0.02),
], "paint", fine=5, smooth=50).obj)
steer.append(Shell("front_fender_stripe", [(FY - 0.2, 0.025, 0.025, fender_z - 0.01, fender_z + 0.006, 0.004, 0.004), (FY + 0.05, 0.025, 0.025, fender_z + 0.01, fender_z + 0.036, 0.004, 0.004), (FY + 0.3, 0.025, 0.025, fender_z - 0.05, fender_z - 0.034, 0.004, 0.004)], "white", n=1).obj)
steer_pivot(join("steer", steer), HEAD, RAKE)
steer_pivot(join("fork", fork), HEAD, RAKE)

# Rider: seated, hands on the grips, boots on the pegs. The game poses the segments every
# frame (lean, crouch, stand up in the air) and turns them into a ragdoll in a crash.
build_rider(hip=(0, -0.38, 1.12), chest=(0, -0.08, 1.48), neck=(0, 0.0, 1.6),
            grips={s: bar_c + Vector((s * 0.34, -0.07, 0.055)) for s in (-1, 1)},
            knees={s: (s * 0.2, 0.15, 0.9) for s in (-1, 1)}, feet={s: (s * 0.2, -0.12, 0.45) for s in (-1, 1)},
            number=NUM)

join("body", body)
reorigin(join("swingarm", swing), PIVOT)
reorigin(join("shock", shock), SHOCK_TOP)
empty("shock_foot", SHOCK_FOOT)
join_parts()
moto_wheel("wheel_f", (0, FY, R), R, 0.108, rim_r=0.274, rows=38, knob=0.015, disc=-0.058, disc_r=0.125)
moto_wheel("wheel_r", (0, RY, R), R, 0.134, rim_r=0.25, rows=36, knob=0.018, rear=True, disc=0.062, disc_r=0.11, sprocket=-0.13)
exhaust("fx_exhaust", (0.18, -0.782, 0.962), (0, -0.88, 0.47), 0.06)
export(os.path.abspath(out))
