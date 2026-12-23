"""SANDCAT: a long-travel desert buggy. A gunmetal tube cage over a slim fibreglass nose and
side pods in the racer's colour, a blown V8 out in the open at the back, coil-overs you can
see at every corner, a roof light bar, a spare on the deck and a whip flag. Number 7.

    blender -b -P tools/blender/build_buggy.py -- models/vehicles/buggy.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/buggy.glb"
reset()

FR = 0.42   # front tyre radius
RR = 0.48   # rear tyre radius
FY, RY = 1.35, -1.25
CAGE = "gunmetal"
NUM = "7"
body = []

# Floor pan, skid plate and side rails.
body.append(box("pan", (1.2, 2.9, 0.06), (0, 0.05, 0.5), "dark", bev=0.01))
body.append(box("skid", (1.0, 0.9, 0.04), (0, 1.55, 0.47), "alloy", rot=(math.radians(-12), 0, 0), bev=0.01))
for s in (-1, 1):
    body.append(tube(f"rail{s}", (s * 0.62, -1.5, 0.55), (s * 0.62, 1.7, 0.55), 0.045, CAGE))

# Roll cage: main hoop, A-pillars, roof, rear braces, door bars. Bends at the corners.
hoop_y = -0.32
for s in (-1, 1):
    body.append(bent_tube(f"hoop{s}", [(s * 0.62, hoop_y, 0.55), (s * 0.6, hoop_y, 1.3), (s * 0.54, hoop_y - 0.04, 1.5), (s * 0.44, hoop_y - 0.06, 1.58), (0, hoop_y - 0.06, 1.6)], 0.045, CAGE))
    body.append(bent_tube(f"apillar{s}", [(s * 0.6, 0.85, 0.75), (s * 0.55, 0.55, 1.15), (s * 0.48, 0.28, 1.5), (s * 0.46, 0.18, 1.55)], 0.04, CAGE))
    body.append(tube(f"roof{s}", (s * 0.46, 0.18, 1.55), (s * 0.46, hoop_y - 0.06, 1.58), 0.04, CAGE))
    body.append(tube(f"brace_back{s}", (s * 0.5, hoop_y - 0.05, 1.5), (s * 0.55, -1.5, 0.95), 0.038, CAGE))
    body.append(tube(f"brace_low{s}", (s * 0.6, hoop_y, 0.9), (s * 0.6, -1.5, 0.75), 0.035, CAGE))
    body.append(tube(f"door_bar{s}", (s * 0.66, 0.75, 0.62), (s * 0.66, hoop_y, 0.95), 0.035, CAGE))
    body.append(tube(f"door_bar2{s}", (s * 0.66, 0.75, 0.95), (s * 0.66, hoop_y, 0.62), 0.03, CAGE))
    body.append(tube(f"fwd{s}", (s * 0.6, 0.85, 0.75), (s * 0.5, 1.9, 0.62), 0.035, CAGE))
body.append(tube("roof_x", (-0.46, 0.18, 1.55), (0.46, 0.18, 1.55), 0.04, CAGE))
body.append(tube("diag", (-0.46, hoop_y - 0.06, 1.58), (0.6, hoop_y, 0.6), 0.035, CAGE))
body.append(tube("rear_x", (-0.55, -1.5, 0.95), (0.55, -1.5, 0.95), 0.04, CAGE))
# Aluminium roof skin with the race number on top, for the chase camera.
body.append(box("roof_skin", (0.92, 0.52, 0.03), (0, -0.07, 1.6), "white", bev=0.01))
body.append(text("roof_num", NUM, (0, -0.07, 1.618), 0.42, (0, 0, 1), (0, 1, 0), "black", bold=0.06))

# Nose: a slim fibreglass shell sloping down to the push bar, with a scoop and a sponsor.
nose = Shell("nose", [
    (0.6, 0.6, 0.5, 0.5, 1.0, 0.06, 0.14),
    (1.1, 0.6, 0.5, 0.48, 0.94, 0.06, 0.14),
    (1.65, 0.56, 0.44, 0.46, 0.82, 0.06, 0.12),
    (2.05, 0.48, 0.36, 0.47, 0.68, 0.05, 0.09),
    (2.2, 0.38, 0.26, 0.5, 0.6, 0.03, 0.04),
], "paint")
body.append(nose.obj)
part("hoodscoop", box("hood_scoop", (0.34, 0.5, 0.1), (0, 1.05, 0.98), "black", bev=0.03, taper=(0.8, 0.85)))
part("hoodscoop", box("scoop_mouth", (0.26, 0.02, 0.05), (0, 1.3, 0.99), "dark", bev=0))
# Twin accent stripes laid along the top of the nose.
for s in (-1, 1):
    body.append(Shell(f"nose_stripe{s}", [(y, 0.045, 0.045, nose.top_z(y) - 0.02, nose.top_z(y) + 0.008, 0.005, 0.005) for y in (0.62, 1.1, 1.65, 2.04)], "accent", x=s * 0.24, n=1).obj)
body.append(plate("nose_board", 0.36, 0.16, (0, 2.11, 0.66), (0, 0.75, 0.66), role="white", r=0.03))
body.append(text("nose_brand", "BRUSVERK", (0, 2.118, 0.668), 0.075, (0, 0.75, 0.66), role="black", width=0.3))

# Push bar and lights: a bumper loop, two spots, a tow hook.
part("bullbar", bent_tube("bullbar", [(-0.62, 1.95, 0.45), (-0.55, 2.38, 0.5), (0.55, 2.38, 0.5), (0.62, 1.95, 0.45)], 0.045, "black"))
part("bullbar", bent_tube("bull_hoop", [(-0.35, 2.36, 0.5), (-0.3, 2.3, 0.82), (0.3, 2.3, 0.82), (0.35, 2.36, 0.5)], 0.035, "black"))
part("bullbar", tube("tow", (0, 2.38, 0.5), (0, 2.48, 0.48), 0.03, "accent"))
for s in (-1, 1):
    for o in lamp(f"spot{s}", (s * 0.2, 2.36, 0.9), (0, 1, 0.05), r=0.085, depth=0.1):
        part("bullbar", o)

# Side pods in the racer's colour: an accent stripe, the number, a sponsor.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    pod = Shell(f"pod{s}", [
        (-0.95, 0.12, 0.1, 0.38, 0.72, 0.05, 0.06),
        (-0.7, 0.15, 0.13, 0.36, 0.86, 0.06, 0.08),
        (0.5, 0.15, 0.13, 0.36, 0.86, 0.06, 0.08),
        (0.82, 0.12, 0.08, 0.4, 0.74, 0.05, 0.05),
    ], "paint", x=s * 0.72)
    part(f"pod_{side}", pod.obj)
    px = s * (0.72 + 0.152)
    part(f"pod_{side}", box(f"pod_stripe{s}", (0.012, 1.5, 0.07), (px, -0.1, 0.48), "accent", bev=0.004))
    part(f"pod_{side}", plate(f"pod_board{s}", 0.42, 0.3, (px + s * 0.004, -0.38, 0.66), (s, 0, 0), role="white", r=0.06))
    part(f"pod_{side}", text(f"pod_num{s}", NUM, (px + s * 0.009, -0.38, 0.665), 0.26, (s, 0, 0), role="black", bold=0.06))
    part(f"pod_{side}", text(f"pod_brand{s}", "DUSTLINE", (px + s * 0.003, 0.3, 0.68), 0.11, (s, 0, 0), role="white", width=0.42))
    body.append(box(f"mirror{s}", (0.04, 0.1, 0.07), (s * 0.66, 0.6, 1.18), "black", bev=0.012))

# Cockpit: bucket seats, dash, wheel, the driver.
for s in (-1, 1):
    body.append(box(f"seat{s}", (0.42, 0.45, 0.1), (s * 0.27, -0.05, 0.6), "black", bev=0.03))
    body.append(box(f"seatback{s}", (0.44, 0.1, 0.7), (s * 0.27, -0.27, 0.95), "black", rot=(math.radians(-12), 0, 0), bev=0.04))
    body.append(box(f"seat_side{s}", (0.44, 0.06, 0.12), (s * 0.27, -0.24, 1.32), "accent", rot=(math.radians(-12), 0, 0), bev=0.02))
body.append(box("dash", (1.1, 0.24, 0.2), (0, 0.66, 0.95), "black", bev=0.03))
body.append(box("dash_screen", (0.22, 0.02, 0.12), (0, 0.55, 1.04), "glass", rot=(math.radians(-20), 0, 0), bev=0.005))
body.append(orient(cyl("steering", 0.16, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.27, 0.45, 1.0), (0, 1, 0.55)))
body.append(tube("column", (-0.27, 0.66, 0.9), (-0.27, 0.45, 1.0), 0.02, "dark"))
body += driver("driver", (-0.27, -0.1, 0.72), (-0.27, 0.43, 1.0), suit="white", helmet="accent")

# The engine: a blown V8 out in the open behind the cage.
eng_y = -1.05
body.append(box("block", (0.6, 0.72, 0.4), (0, eng_y, 0.82), "dark", bev=0.03))
for s in (-1, 1):
    body.append(box(f"head{s}", (0.2, 0.7, 0.18), (s * 0.3, eng_y, 1.04), "alloy", rot=(0, math.radians(s * 30), 0), bev=0.02))
    body.append(box(f"cover{s}", (0.14, 0.62, 0.05), (s * 0.34, eng_y, 1.14), "accent", rot=(0, math.radians(s * 30), 0), bev=0.015))
    side = "l" if s < 0 else "r"
    for k in range(4):
        y = eng_y + 0.25 - k * 0.17
        part(f"exhaust_{side}", bent_tube(f"header{s}{k}", [(s * 0.4, y, 0.98), (s * 0.55, y - 0.05, 0.92), (s * 0.62, eng_y - 0.45, 0.9), (s * 0.6, -1.7, 1.05)], 0.025, "chrome", res=2))
    part(f"exhaust_{side}", cyl(f"pipe_tip{s}", 0.06, 0.25, (s * 0.6, -1.8, 1.1), "gunmetal", rot=(math.radians(70), 0, 0), verts=14))
    part(f"exhaust_{side}", cyl(f"pipe_lip{s}", 0.065, 0.03, (s * 0.6, -1.92, 1.14), "chrome", rot=(math.radians(70), 0, 0), verts=14))
part("blower", box("blower", (0.34, 0.5, 0.2), (0, eng_y, 1.2), "chrome", bev=0.03))
for k in range(6):
    part("blower", box(f"blower_rib{k}", (0.36, 0.02, 0.21), (0, eng_y - 0.2 + k * 0.08, 1.2), "alloy", bev=0))
part("blower", box("scoop", (0.42, 0.46, 0.16), (0, eng_y + 0.02, 1.42), "accent", taper=(0.9, 0.75), bev=0.03))
part("blower", box("scoop_mouth", (0.36, 0.02, 0.1), (0, eng_y + 0.25, 1.42), "black", bev=0))
part("fan", orient(cyl("radiator", 0.24, 0.08, (0, 0, 0), "black", verts=24, bev=0.01), (0, -1.6, 0.82), (0, -1, 0)))
part("fan", orient(cyl("radiator_shroud", 0.27, 0.06, (0, 0, 0), "accent", verts=24, bev=0.01), (0, -1.6, 0.82), (0, -1, 0)))
# A number board on the rear bar, for whoever is behind.
part("rear_board", plate("rear_board", 0.5, 0.26, (0, -1.56, 1.12), (0, -1, 0.15), role="white", r=0.04, t=0.012))
part("rear_board", text("rear_num", NUM, (0, -1.568, 1.122), 0.22, (0, -1, 0.15), role="black", bold=0.06))
part("fan", orient(cyl("radiator_fan", 0.2, 0.03, (0, 0, 0), "alloy", verts=6, bev=0), (0, -1.65, 0.82), (0, -1, 0)))

# Rear: fenders over the big tyres, tail lights on the rear bar, the spare on the deck.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    # Arched fender over the tyre, with an accent edge.
    arc = [math.radians(a) for a in (-62, -40, -15, 15, 40, 62)]
    rf = RR + 0.1
    fender = Shell(f"fender{s}", [(RY + rf * math.sin(a), 0.2, 0.19, RR + rf * math.cos(a) - 0.02, RR + rf * math.cos(a) + 0.02, 0.01, 0.015) for a in arc], "plastic", x=s * 0.98, n=2)
    part(f"fender_{side}", fender.obj)
    edge = Shell(f"fender_edge{s}", [(RY + rf * math.sin(a), 0.02, 0.02, RR + rf * math.cos(a) - 0.035, RR + rf * math.cos(a) + 0.03, 0.005, 0.005) for a in arc], "accent", x=s * 1.17, n=1)
    part(f"fender_{side}", edge.obj)
    for o in lamp(f"tail{s}", (s * 0.42, -1.55, 0.95), (0, -1, 0), square=(0.2, 0.1), depth=0.05, lens="taillamp", bezel="black"):
        body.append(o)
spare = tyre_wheel("spare", (0, 0, 0), 0.38, 0.26, tread="block", lugs=18, outward=0, spokes=5)
spare.rotation_euler = (math.radians(75), 0, math.pi / 2)
spare.location = (0, -0.5, 1.2)
part("spare", spare)
part("aerial", bent_tube("aerial", [(0.45, hoop_y - 0.06, 1.58), (0.47, hoop_y - 0.1, 2.3), (0.5, hoop_y - 0.2, 2.6)], 0.008, "black"))
part("aerial", box("flag", (0.01, 0.28, 0.18), (0.5, hoop_y - 0.3, 2.5), "accent", bev=0))
part("aerial", box("flag_band", (0.012, 0.28, 0.05), (0.5, hoop_y - 0.3, 2.5), "white", bev=0))
for o in lightbar("roofbar", (-0.42, 0.24, 1.66), (0.42, 0.24, 1.66), 8, (0, 1, 0), h=0.09, depth=0.08):
    part("lightbar", o)
for s in (-1, 1):
    part("lightbar", tube(f"roofbar_mount{s}", (s * 0.36, 0.18, 1.57), (s * 0.36, 0.2, 1.64), 0.015, "black"))

# Suspension: A-arms at each corner and a coil-over with a coloured spring.
for sy, r in ((FY, FR), (RY, RR)):
    for sx in (-1, 1):
        hub = Vector((sx * 0.8, sy, r))
        body.append(tube(f"arm_lo{sx}{sy}", (sx * 0.58, sy + 0.22, 0.5), hub, 0.03, CAGE))
        body.append(tube(f"arm_lo2{sx}{sy}", (sx * 0.58, sy - 0.22, 0.5), hub, 0.03, CAGE))
        body.append(tube(f"arm_hi{sx}{sy}", (sx * 0.58, sy, 0.75), hub + Vector((0, 0, 0.12)), 0.025, CAGE))
        body += coilover(f"coil{sx}{sy}", (sx * 0.55, sy + (0.05 if sy > 0 else -0.05), 1.12), hub + Vector((-sx * 0.12, 0, 0.08)), r=0.065, turns=7)

join("body", body)
join_parts()
tyre_wheel("wheel_fl", (-0.95, FY, FR), FR, 0.3, tread="block", lugs=22, spokes=6)
tyre_wheel("wheel_fr", (0.95, FY, FR), FR, 0.3, tread="block", lugs=22, spokes=6)
tyre_wheel("wheel_rl", (-1.0, RY, RR), RR, 0.42, tread="block", lugs=24, spokes=6, dish=0.3)
tyre_wheel("wheel_rr", (1.0, RY, RR), RR, 0.42, tread="block", lugs=24, spokes=6, dish=0.3)
for s, tag in ((1, ""), (-1, "_l")):
    exhaust("fx_exhaust" + tag, (s * 0.6, -1.935, 1.147), (0, -0.94, 0.342), 0.055)
export(os.path.abspath(out))
