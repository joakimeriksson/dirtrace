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
from people import loft, on_surface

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
    body.append(tube(f"rail{s}", (s * 0.62, -1.5, 0.55), (s * 0.62, 1.7, 0.55), 0.034, CAGE, verts=16))

# Roll cage: main hoop, A-pillars, roof, rear braces, door bars. Bends at the corners.
hoop_y = -0.32
for s in (-1, 1):
    body.append(bent_tube(f"hoop{s}", [(s * 0.62, hoop_y, 0.55), (s * 0.6, hoop_y, 1.3), (s * 0.54, hoop_y - 0.04, 1.5), (s * 0.44, hoop_y - 0.06, 1.58), (0, hoop_y - 0.06, 1.6)], 0.034, CAGE, verts=16))
    body.append(bent_tube(f"apillar{s}", [(s * 0.6, 0.85, 0.75), (s * 0.55, 0.55, 1.15), (s * 0.48, 0.28, 1.5), (s * 0.46, 0.18, 1.55)], 0.031, CAGE, verts=16))
    body.append(tube(f"roof{s}", (s * 0.46, 0.18, 1.55), (s * 0.46, hoop_y - 0.06, 1.58), 0.031, CAGE, verts=16))
    body.append(tube(f"brace_back{s}", (s * 0.5, hoop_y - 0.05, 1.5), (s * 0.55, -1.5, 0.95), 0.03, CAGE, verts=16))
    body.append(tube(f"brace_low{s}", (s * 0.6, hoop_y, 0.9), (s * 0.6, -1.5, 0.75), 0.026, CAGE, verts=16))
    body.append(tube(f"door_bar{s}", (s * 0.66, 0.75, 0.62), (s * 0.66, hoop_y, 0.95), 0.026, CAGE, verts=16))
    body.append(tube(f"door_bar2{s}", (s * 0.66, 0.75, 0.95), (s * 0.66, hoop_y, 0.62), 0.03, CAGE, verts=16))
    body.append(tube(f"fwd{s}", (s * 0.6, 0.85, 0.75), (s * 0.5, 1.9, 0.62), 0.026, CAGE, verts=16))
body.append(tube("roof_x", (-0.46, 0.18, 1.55), (0.46, 0.18, 1.55), 0.031, CAGE, verts=16))
body.append(tube("diag", (-0.46, hoop_y - 0.06, 1.58), (0.6, hoop_y, 0.6), 0.026, CAGE, verts=16))
body.append(tube("rear_x", (-0.55, -1.5, 0.95), (0.55, -1.5, 0.95), 0.031, CAGE, verts=16))
# Aluminium roof skin with the race number on top, for the chase camera.
body.append(box("roof_skin", (0.92, 0.52, 0.03), (0, -0.07, 1.6), "white", bev=0.01))
body.append(text("roof_num", NUM, (0, -0.07, 1.618), 0.42, (0, 0, 1), (0, 1, 0), "black", bold=0.06))

# Nose: a slim fibreglass shell sloping down to the push bar, with a scoop and a sponsor.
nose = skin("nose", [oval(y, zb, zt, wb, wt, e, n=18) for y, wb, wt, zb, zt, e in (
    (0.6, 0.6, 0.5, 0.5, 1.0, 5), (0.9, 0.61, 0.5, 0.48, 0.97, 4.5), (1.25, 0.6, 0.46, 0.46, 0.9, 4), (1.65, 0.54, 0.39, 0.46, 0.79, 3.6),
    (2.0, 0.44, 0.3, 0.48, 0.67, 3.2), (2.16, 0.34, 0.22, 0.51, 0.6, 2.8), (2.21, 0.2, 0.14, 0.54, 0.57, 2.6))], "paint")
body.append(nose)
for s in (-1, 1):   # wing-panel joint, quarter-turn fasteners
    body.append(on_surface(plate(f"nose_joint{s}", 0.008, 1.3, (s * 0.38, 1.28, 1.3), (0, 0, 1), (0, 1, 0), "black", r=0.002, t=0.001), nose, 0.001))
    for y in (0.75, 1.1, 1.45, 1.8):
        body.append(on_surface(disc(f"dzus{s}{y}", 0.016, (s * 0.33, y, 1.3), (0, 0, 1), "alloy", t=0.001, verts=12), nose, 0.003))
part("hoodscoop", skin("hood_scoop", [oval(y, zb, zt, w, w * 0.85, 4) for y, zb, zt, w in ((1.26, 0.86, 1.02, 0.15), (1.2, 0.87, 1.04, 0.165), (1.0, 0.9, 1.04, 0.16), (0.74, 0.93, 0.99, 0.12))], "black"))
part("hoodscoop", plate("scoop_mouth", 0.24, 0.07, (0, 1.263, 0.955), (0, 1, 0), role="dark", r=0.02, t=0.004))
# Twin accent stripes laid along the top of the nose.
for s in (-1, 1):
    body.append(on_surface(plate(f"nose_stripe{s}", 0.07, 1.36, (s * 0.22, 1.32, 1.4), (0, 0, 1), (0, 1, 0), "accent", r=0.004, t=0.001), nose, 0.002))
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
    pod = skin(f"pod{s}", [oval(y, zb, zt, w, w * 0.8, 3.6, x=s * 0.72) for y, zb, zt, w in ((-0.98, 0.42, 0.66, 0.07), (-0.86, 0.38, 0.79, 0.125), (-0.55, 0.36, 0.86, 0.15), (0.1, 0.36, 0.87, 0.155), (0.55, 0.37, 0.83, 0.14), (0.8, 0.41, 0.72, 0.1), (0.88, 0.46, 0.62, 0.05))], "paint")
    part(f"pod_{side}", pod)
    far = s * 1.1
    part(f"pod_{side}", on_surface(plate(f"pod_stripe{s}", 1.4, 0.05, (far, -0.05, 0.47), (s, 0, 0), role="accent", r=0.004, t=0.001), pod, 0.002))
    part(f"pod_{side}", on_surface(plate(f"pod_board{s}", 0.36, 0.26, (far, -0.36, 0.66), (s, 0, 0), role="white", r=0.05, t=0.001), pod, 0.003))
    part(f"pod_{side}", on_surface(text(f"pod_num{s}", NUM, (far, -0.36, 0.665), 0.23, (s, 0, 0), role="black"), pod, 0.005))
    part(f"pod_{side}", on_surface(text(f"pod_brand{s}", "DUSTLINE", (far, 0.2, 0.66), 0.11, (s, 0, 0), role="white", width=0.42), pod, 0.002))
    body.append(box(f"mirror{s}", (0.04, 0.1, 0.07), (s * 0.66, 0.6, 1.18), "black", bev=0.012))

# Cockpit: bucket seats, dash, wheel, the driver.
for s in (-1, 1):
    body.append(bucket_seat(f"seat{s}", s * 0.27, 0.2, 0.66))
body.append(box("dash", (1.1, 0.24, 0.2), (0, 0.66, 0.95), "black", bev=0.03))
body.append(box("dash_screen", (0.22, 0.02, 0.12), (0, 0.55, 1.04), "glass", rot=(math.radians(-20), 0, 0), bev=0.005))
body.append(orient(cyl("steering", 0.16, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.27, 0.45, 1.0), (0, 1, 0.55)))
body.append(tube("column", (-0.27, 0.66, 0.9), (-0.27, 0.45, 1.0), 0.02, "dark"))
body += driver("driver", (-0.27, -0.1, 0.72), (-0.27, 0.43, 1.0), suit="white", helmet="accent")

# The engine: a blown V8 out in the open behind the cage.
eng_y = -1.05
body.append(skin("block", [oval(y, zb, zt, w, w, 4) for y, zb, zt, w in ((eng_y - 0.38, 0.66, 0.98, 0.2), (eng_y - 0.34, 0.62, 1.02, 0.27), (eng_y + 0.3, 0.62, 1.02, 0.27), (eng_y + 0.36, 0.66, 0.98, 0.22))], "gunmetal"))
body.append(box("sump", (0.34, 0.6, 0.12), (0, eng_y, 0.6), "alloy", bev=0.03))
body.append(box("manifold", (0.26, 0.56, 0.1), (0, eng_y, 1.07), "alloy", bev=0.03))
for (x, z, q) in ((0.0, 0.76, 0.09), (0.16, 0.96, 0.05), (-0.16, 0.92, 0.055), (0, 1.2, 0.07)):   # pulleys on the front of it
    body.append(orient(cyl(f"pulley{x}{z}", q, 0.04, (0, 0, 0), "alloy", verts=28, bev=0.008), (x, eng_y - 0.4, z), (0, -1, 0)))
body.append(hose("belt", [(0.09, eng_y - 0.4, 0.76), (0.21, eng_y - 0.4, 0.96), (0.07, eng_y - 0.4, 1.22), (-0.07, eng_y - 0.4, 1.22), (-0.215, eng_y - 0.4, 0.92), (-0.09, eng_y - 0.4, 0.74), (0, eng_y - 0.4, 0.67), (0.09, eng_y - 0.4, 0.76)], 0.011, "rubber"))
for s in (-1, 1):
    tilt = math.radians(s * 40)
    n = V3 = Vector((s * math.sin(math.radians(40)), 0, math.cos(math.radians(40))))
    c = Vector((s * 0.29, eng_y, 1.03))
    body.append(box(f"head{s}", (0.17, 0.66, 0.14), c, "alloy", rot=(0, tilt, 0), bev=0.015))
    body.append(loft(f"cover{s}", [c + n * 0.1 + Vector((0, y, 0)) for y in (-0.31, -0.29, 0, 0.29, 0.31)], [(0.05, 0.03), (0.068, 0.045), (0.07, 0.047), (0.068, 0.045), (0.05, 0.03)], "accent", rows=20, segs=20, square=3.5))
    body.append(bolts(f"cover_bolts{s}", [c + n * 0.147 + Vector((0, y, 0)) for y in (-0.22, 0, 0.22)], n, r=0.012))
    for k in range(4):   # plug leads
        y = eng_y + 0.25 - k * 0.17
        body.append(hose(f"lead{s}{k}", [(s * 0.41, y, 1.0), (s * 0.46, y + 0.02, 1.08), (s * 0.36, y * 0.6 + eng_y * 0.4, 1.17), (s * 0.12, eng_y + 0.3, 1.14)], 0.006, "accent"))
    side = "l" if s < 0 else "r"
    for k in range(4):
        y = eng_y + 0.25 - k * 0.17
        part(f"exhaust_{side}", hose(f"header{s}{k}", [(s * 0.37, y, 0.95), (s * 0.5, y, 0.9), (s * (0.57 + 0.02 * (k % 2)), y - 0.08, 0.84 + 0.035 * (k % 2)), (s * 0.6, eng_y - 0.42, 0.88 + 0.02 * k), (s * 0.6, -1.7, 1.055)], 0.023, "gunmetal", res=2))
    part(f"exhaust_{side}", cyl(f"pipe_tip{s}", 0.06, 0.25, (s * 0.6, -1.8, 1.1), "gunmetal", rot=(math.radians(70), 0, 0), verts=14))
    part(f"exhaust_{side}", cyl(f"pipe_lip{s}", 0.065, 0.03, (s * 0.6, -1.92, 1.14), "chrome", rot=(math.radians(70), 0, 0), verts=14))
part("blower", skin("blower", [oval(y, 1.11, zt, w, w * 0.92, 4) for y, zt, w in ((eng_y - 0.28, 1.27, 0.12), (eng_y - 0.25, 1.3, 0.16), (eng_y + 0.22, 1.3, 0.16), (eng_y + 0.25, 1.27, 0.12))], "gunmetal"))
for k in range(9):
    part("blower", box(f"blower_rib{k}", (0.335, 0.012, 0.17), (0, eng_y - 0.22 + k * 0.05, 1.215), "alloy", bev=0.004))
part("blower", skin("scoop", [oval(y, 1.31, zt, w, w * 0.86, 4) for y, zt, w in ((eng_y + 0.27, 1.49, 0.2), (eng_y + 0.2, 1.51, 0.215), (eng_y - 0.05, 1.47, 0.19), (eng_y - 0.22, 1.36, 0.13))], "accent"))
part("blower", plate("scoop_mouth", 0.33, 0.1, (0, eng_y + 0.273, 1.4), (0, 1, 0), role="dark", r=0.03, t=0.004))
part("blower", bolts("butterflies", [(x, eng_y + 0.277, 1.4) for x in (-0.1, 0, 0.1)], (0, 1, 0), r=0.035, role="alloy", depth=0.006))
part("fan", box("radiator", (0.56, 0.06, 0.36), (0, -1.6, 0.8), "gunmetal", bev=0.01))
for z in range(13):
    part("fan", box(f"rad_fin{z}", (0.5, 0.008, 0.007), (0, -1.633, 0.65 + z * 0.025), "alloy", bev=0))
for x in (-0.27, 0.27):
    part("fan", box(f"rad_tank{x}", (0.06, 0.075, 0.38), (x, -1.602, 0.8), "alloy", bev=0.015))
part("fan", hose("rad_hose", [(0.27, -1.57, 0.94), (0.25, -1.45, 1.0), (0.1, -1.4, 0.98)], 0.022, "rubber", res=2))

# A number board on the rear bar, for whoever is behind.
part("rear_board", plate("rear_board", 0.5, 0.26, (0, -1.56, 1.12), (0, -1, 0.15), role="white", r=0.04, t=0.012))
part("rear_board", text("rear_num", NUM, (0, -1.568, 1.122), 0.22, (0, -1, 0.15), role="black", bold=0.06))


# Rear: fenders over the big tyres, tail lights on the rear bar, the spare on the deck.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    # Arched fender over the tyre, with an accent edge.
    part(f"fender_{side}", arch_fender(f"fender{s}", s, 0.78, 1.22, RY, RR, RR + 0.1, -66, 60, "plastic", drop=0.05, t=0.01, crown=0.025, sweep=0.05))
    for a in (-30, 30):
        part(f"fender_{side}", tube(f"fender_stay{s}{a}", (s * 0.6, RY + 0.25 * math.sin(math.radians(a)), 0.85), (s * 1.0, RY + (RR + 0.1) * math.sin(math.radians(a)), RR + (RR + 0.1) * math.cos(math.radians(a))), 0.014, "black"))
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

# The front shock tower: a hoop over the nose, braced back to the cage.
body.append(hose("shock_hoop", [(-0.57, FY + 0.05, 0.56), (-0.57, FY + 0.05, 0.96), (-0.52, FY + 0.05, 1.05), (0, FY + 0.05, 1.07), (0.52, FY + 0.05, 1.05), (0.57, FY + 0.05, 0.96), (0.57, FY + 0.05, 0.56)], 0.026, CAGE, res=3))
for s in (-1, 1):
    body.append(tube(f"tower_brace{s}", (s * 0.55, FY + 0.05, 1.0), (s * 0.58, 0.72, 0.96), 0.022, CAGE, verts=14))
# Suspension: A-arms at each corner and a coil-over with a coloured spring.
for sy, r in ((FY, FR), (RY, RR)):
    for sx in (-1, 1):
        hub = Vector((sx * 0.8, sy, r))
        body.append(tube(f"arm_lo{sx}{sy}", (sx * 0.58, sy + 0.22, 0.5), hub, 0.03, CAGE, verts=16))
        body.append(tube(f"arm_lo2{sx}{sy}", (sx * 0.58, sy - 0.22, 0.5), hub, 0.03, CAGE, verts=16))
        body.append(tube(f"arm_hi{sx}{sy}", (sx * 0.58, sy, 0.75), hub + Vector((0, 0, 0.12)), 0.025, CAGE, verts=16))
        body += coilover(f"coil{sx}{sy}", (sx * 0.55, sy + (0.05 if sy > 0 else -0.05), 1.02 if sy > 0 else 1.12), hub + Vector((-sx * 0.12, 0, 0.08)), r=0.065, turns=7)

join("body", body)
join_parts()
tyre_wheel("wheel_fl", (-0.95, FY, FR), FR, 0.3, tread="block", lugs=22, spokes=6)
tyre_wheel("wheel_fr", (0.95, FY, FR), FR, 0.3, tread="block", lugs=22, spokes=6)
tyre_wheel("wheel_rl", (-1.0, RY, RR), RR, 0.42, tread="block", lugs=24, spokes=6, dish=0.3)
tyre_wheel("wheel_rr", (1.0, RY, RR), RR, 0.42, tread="block", lugs=24, spokes=6, dish=0.3)
for s, tag in ((1, ""), (-1, "_l")):
    exhaust("fx_exhaust" + tag, (s * 0.6, -1.935, 1.147), (0, -0.94, 0.342), 0.055)
export(os.path.abspath(out))
