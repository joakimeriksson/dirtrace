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
from people import loft, on_surface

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
        body.append(tube(f"wish{s}{dz}", (s * 0.18, FY + 0.12, 0.4 + dz), (s * (FX - 0.14), FY, FR + dz * 0.6), 0.018, FRAME))
        body.append(tube(f"wish_b{s}{dz}", (s * 0.18, FY - 0.12, 0.4 + dz), (s * (FX - 0.14), FY, FR + dz * 0.6), 0.018, FRAME))
    body += coilover(f"shock_f{s}", (s * 0.17, FY + 0.05, 0.72), (s * 0.36, FY + 0.02, 0.38), r=0.045, turns=6)
body.append(tube("axle_r", (-RX + 0.12, RY, RR), (RX - 0.12, RY, RR), 0.035, "dark"))
body.append(box("swingarm", (0.3, 0.6, 0.08), (0, RY + 0.32, 0.36), "alloy", bev=0.015))
body += coilover("shock_r", (0, -0.2, 0.74), (0, -0.48, 0.42), r=0.05, turns=6)

# Engine: a big single, finned, with a skid plate under it.
body.append(skin("crankcase", [oval(y, zb, zt, w, w, 3.4) for y, zb, zt, w in ((-0.24, 0.32, 0.46, 0.09), (-0.16, 0.29, 0.52, 0.14), (0.1, 0.28, 0.53, 0.15), (0.2, 0.32, 0.48, 0.1))], "gunmetal"))
for s in (-1, 1):
    body.append(orient(cyl(f"cover{s}", 0.095, 0.05, (0, 0, 0), "alloy", verts=32, bev=0.012), (s * 0.155, 0.02, 0.41), (s, 0, 0)))
    body.append(bolts(f"cover_bolts{s}", [(s * 0.182, 0.02 + 0.078 * math.cos(k * 1.047), 0.41 + 0.078 * math.sin(k * 1.047)) for k in range(6)], (s, 0, 0), r=0.007))
body.append(box("cylinder", (0.18, 0.18, 0.26), (0, 0.12, 0.62), "alloy", rot=(math.radians(-12), 0, 0), bev=0.02))
for k in range(7):
    body.append(box(f"fin{k}", (0.23, 0.22, 0.006), (0, 0.13, 0.55 + k * 0.026), "alloy", rot=(math.radians(-12), 0, 0), bev=0))
body.append(box("skid", (0.46, 1.0, 0.03), (0, 0.15, 0.27), "alloy", bev=0.01))
# Exhaust: out of the head, under the seat, up behind the rider into a silencer.
body.append(hose("pipe", [(0.06, 0.2, 0.68), (0.14, 0.24, 0.62), (0.19, 0.12, 0.55), (0.2, -0.15, 0.58), (0.22, -0.42, 0.68), (0.24, -0.62, 0.8)], 0.026, "gunmetal", res=3))
q0, q1 = Vector((0.24, -0.6, 0.79)), Vector((0.24, -0.97, 1.0))
body.append(loft("silencer", [q0, q0.lerp(q1, 0.15), q0.lerp(q1, 0.25), q0.lerp(q1, 0.86), q1], [(0.028, 0.028), (0.05, 0.05), (0.06, 0.062), (0.06, 0.062), (0.05, 0.052)], "alloy", rows=20, segs=28, square=2.6))
body.append(loft("silencer_cap", [q0.lerp(q1, 0.88), q1, q0.lerp(q1, 1.05)], [(0.062, 0.064), (0.058, 0.06), (0.036, 0.038)], "black", rows=6, segs=28, square=2.6))

# Bodywork. Front: a nose between two arched fenders, with the number plate and lamps.
nose = skin("nose", [oval(y, zb, zt, wb, wt, e) for y, wb, wt, zb, zt, e in ((0.2, 0.2, 0.15, 0.62, 0.86, 3.2), (0.42, 0.23, 0.17, 0.56, 0.84, 3.4), (0.7, 0.22, 0.16, 0.54, 0.79, 3.4), (0.92, 0.17, 0.12, 0.55, 0.72, 3), (1.06, 0.1, 0.07, 0.58, 0.66, 2.6))], "paint")
part("nose", nose)
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    for (cy, r, name, x) in ((FY, FR, "front", FX - 0.02), (RY, RR, "rear", RX - 0.02)):
        rf = r + 0.17   # room for the wheel to come up
        a0, a1 = (-72, 66) if name == "front" else (-62, 74)
        fender = arch_fender(f"fender_{name}{s}", s, 0.2, x + 0.165, cy, r, rf, a0, a1, "paint", drop=0.045, t=0.006, crown=0.03, sweep=0.07)
        part(f"fender_{name}_{side}", fender)
        part(f"fender_{name}_{side}", bolts(f"fender_bolts_{name}{s}", [(s * (x - 0.1), cy + (rf + 0.028) * math.sin(math.radians(a)), r + (rf + 0.028) * math.cos(math.radians(a))) for a in (-25, 25)], (0, 0, 1), r=0.011, role="black"))
part("nose", plate("front_plate", 0.32, 0.2, (0, 1.07, 0.66), (0, 1, 0.45), role="white", r=0.04, t=0.012))
part("nose", text("front_num", NUM, (0, 1.08, 0.665), 0.17, (0, 1, 0.45), role="black", bold=0.06))
for s in (-1, 1):
    body += lamp(f"lamp{s}", (s * 0.13, 0.93, 0.73), (0, 1, 0.1), square=(0.1, 0.055), depth=0.12, bezel="black")
# Tank, saddle, side plates with the number, footwells and nerf bars.
tank = skin("tank", [oval(y, zb, zt, wb, wt) for y, zb, zt, wb, wt in ((0.02, 0.84, 0.93, 0.1, 0.08), (0.12, 0.8, 0.97, 0.16, 0.12), (0.3, 0.77, 0.985, 0.18, 0.13), (0.44, 0.79, 0.95, 0.16, 0.11), (0.52, 0.81, 0.89, 0.1, 0.07))], "paint")
body.append(tank)
body.append(on_surface(plate("tank_stripe", 0.06, 0.4, (0, 0.28, 1.2), (0, 0, 1), (0, 1, 0), "white", r=0.004, t=0.001), tank, 0.002))
body.append(cyl("tank_cap", 0.04, 0.03, (0, 0.34, 0.985), "black", verts=10))
body.append(skin("seat", [oval(y, zb, zt, wb, wt, 3) for y, zb, zt, wb, wt in ((-0.76, 0.82, 0.88, 0.09, 0.07), (-0.68, 0.8, 0.915, 0.14, 0.12), (-0.3, 0.79, 0.93, 0.16, 0.13), (0.02, 0.82, 0.95, 0.13, 0.1), (0.14, 0.87, 0.97, 0.08, 0.06))], "black"))
tail_o = skin("tail", [oval(y, zb, zt, wb, wt, 3) for y, zb, zt, wb, wt in ((-0.99, 0.75, 0.82, 0.08, 0.06), (-0.92, 0.72, 0.84, 0.15, 0.12), (-0.7, 0.67, 0.83, 0.2, 0.17), (-0.4, 0.64, 0.8, 0.2, 0.17), (-0.3, 0.66, 0.78, 0.15, 0.13))], "paint")
part("tail", tail_o)
for o in lamp("taillamp", (0, -0.99, 0.78), (0, -1, 0), square=(0.14, 0.05), depth=0.03, lens="taillamp", bezel="black"):
    part("tail", o)
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    px = s * 0.22
    sp = sheet(f"sideplate{s}", [[(x + (0 if k else -0.03), y, z) for k, x, z in ((0, 0.2, z1), (1, 0.215, z1 - 0.06), (1, 0.215, z0 + 0.05), (0, 0.205, z0))] for y, z0, z1 in ((-0.1, 0.56, 0.8), (-0.32, 0.58, 0.82), (-0.54, 0.64, 0.82))], "white", t=0.005, mirror=s)
    body.append(sp)
    body.append(on_surface(text(f"side_num{s}", NUM, (s * 0.4, -0.3, 0.7), 0.16, (s, 0, 0), role="black"), sp, 0.002))
    body.append(box(f"footboard{s}", (0.2, 0.32, 0.03), (s * 0.34, 0.03, 0.37), "alloy", bev=0.006))
    for k in range(4):
        body.append(box(f"tread{s}{k}", (0.18, 0.02, 0.02), (s * 0.34, -0.18 + k * 0.1, 0.39), "dark", bev=0))
    part(f"nerf_{side}", bent_tube(f"nerf{s}", [(s * 0.22, 0.3, 0.36), (s * 0.46, 0.22, 0.38), (s * 0.47, -0.12, 0.38), (s * 0.24, -0.22, 0.36)], 0.02, "alloy"))
    part(f"nerf_{side}", tube(f"nerf_mid{s}", (s * 0.47, 0.0, 0.38), (s * 0.24, 0.0, 0.34), 0.016, "alloy"))
    body.append(on_surface(text(f"tail_brand{s}", "RATTLER", (s * 0.4, -0.72, 0.765), 0.06, (s, 0, 0), role="white", width=0.22), tail_o, 0.002))

# Front bumper and rear grab bar, a whip flag.
part("front_rack", bent_tube("bumper", [(-0.2, 0.88, 0.42), (-0.24, 1.18, 0.46), (0.24, 1.18, 0.46), (0.2, 0.88, 0.42)], 0.024, "alloy"))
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
steer.append(hose("bars", [bar_c + Vector(p) for p in ((-0.42, -0.063, 0.052), (-0.28, -0.03, 0.035), (-0.14, 0, 0.0), (0.14, 0, 0.0), (0.28, -0.03, 0.035), (0.42, -0.063, 0.052))], 0.0125, "alloy", res=2))
for s in (-1, 1):
    steer.append(cyl(f"grip{s}", 0.022, 0.13, bar_c + Vector((s * 0.36, -0.05, 0.045)), "rubber", rot=(0, math.pi / 2, math.radians(s * 10)), verts=10))
    g = bar_c + Vector((s * 0.36, -0.05, 0.045))
    steer.append(sheet(f"guard{s}", [[g + Vector((s * u, y + d, z)) for d, z in ((-0.02, h), (0, h * 0.5), (0, -h * 0.5), (-0.016, -h))] for u, y, h in ((-0.1, 0.035, 0.028), (-0.03, 0.075, 0.044), (0.05, 0.07, 0.044), (0.1, 0.03, 0.03))], "accent", t=0.004))
    steer.append(hose(f"lever{s}", [g + Vector((-s * 0.09, 0.02, 0)), g + Vector((-s * 0.04, 0.045, -0.006)), g + Vector((s * 0.06, 0.03, -0.012))], 0.0055, "alloy"))
    steer.append(hose(f"cable{s}", [g + Vector((-s * 0.1, 0.02, 0)), g + Vector((-s * 0.18, 0.11, 0.02)), (s * 0.05, 0.5, 0.98), (s * 0.03, 0.46, 0.8)], 0.0045))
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
exhaust("fx_exhaust", (0.24, -0.995, 1.014), (0, -0.87, 0.494), 0.04)
export(os.path.abspath(out))
