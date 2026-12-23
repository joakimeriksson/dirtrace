"""MUDHOG: a mud plugger. A seventies pickup jacked up on portal axles and tractor-lug tyres,
two-tone with a white roof, a chrome grille and winch bumper, a snorkel, a roof light bar,
quad coil-overs at each axle, twin chrome stacks through the bed and a roll bar holding a spare
as big as a small car. Number 88.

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
BELT = FLOOR + 0.62      # belt line / bonnet height
NUM = "88"
body = []


def arch(axle, rf=0.98, angs=(-52, -26, 0, 26, 52)):
    return [(axle + rf * math.sin(math.radians(a)), R + rf * math.cos(math.radians(a))) for a in angs]


# Chassis: deep rails, axles with portal boxes and differentials, links and four coil-overs
# per axle (coloured springs: they're the first thing you see under this truck).
for s in (-1, 1):
    body.append(box(f"rail{s}", (0.18, 4.6, 0.28), (s * 0.5, 0.05, FLOOR - 0.12), "dark", bev=0.015))
for sy in (FY, RY):
    body.append(tube(f"axle{sy}", (-TX + 0.25, sy, R), (TX - 0.25, sy, R), 0.09, "gunmetal"))
    body.append(ball(f"diff{sy}", 0.24, (0.15, sy, R), "gunmetal", scale=(1.0, 0.9, 0.9)))
    body.append(orient(cyl(f"diff_cover{sy}", 0.17, 0.04, (0, 0, 0), "alloy", verts=16, bev=0.01), (0.15, sy - (0.21 if sy > 0 else -0.21), R), (0, -1 if sy > 0 else 1, 0)))
    for s in (-1, 1):
        body.append(box(f"portal{s}{sy}", (0.16, 0.36, 0.5), (s * (TX - 0.32), sy, R + 0.12), "gunmetal", bev=0.04))
        for dy in (0.2, -0.2):
            body += coilover(f"coil{s}{sy}{dy}", (s * 0.66, sy + dy, FLOOR + 0.05), (s * 0.7, sy + dy * 0.8, R + 0.18), r=0.11, turns=7)
        body.append(tube(f"link{s}{sy}", (s * 0.5, sy + (0.9 if sy > 0 else -0.9), FLOOR - 0.2), (s * 0.5, sy, R + 0.05), 0.05, "gunmetal"))
body.append(tube("driveshaft", (0.1, FY - 0.3, R + 0.1), (0.1, RY + 0.3, R + 0.15), 0.06, "alloy"))

# Cab and bonnet: one shell, its underside rising over the front tyres.
under = [(-0.26, FLOOR - 0.05), (0.62, FLOOR - 0.05)] + arch(FY) + [(2.5, FLOOR - 0.02), (2.78, FLOOR + 0.02)]


def top_at(y):
    return BELT if y < 1.3 else BELT - (y - 1.3) * 0.06


main = Shell("cab_body", [(y, 1.0 - max(0.0, y - 2.3) * 0.12, 0.98 - max(0.0, y - 2.3) * 0.12, zb, top_at(y), 0.06, 0.1) for (y, zb) in under], "paint")
body.append(main.obj)
body.append(Shell("core", [(-0.24, 0.8, 0.8, FLOOR - 0.04, BELT - 0.1, 0.04, 0.04), (2.7, 0.8, 0.8, FLOOR - 0.02, BELT - 0.1, 0.04, 0.04)], "plastic").obj)
house = Shell("house", [
    (-0.24, 0.98, 0.86, BELT - 0.04, FLOOR + 1.16, 0.03, 0.08),
    (0.8, 0.98, 0.88, BELT - 0.04, FLOOR + 1.16, 0.03, 0.08),
    (1.3, 0.98, 0.92, BELT - 0.06, BELT + 0.03, 0.03, 0.03),
], "glass")
body.append(house.obj)
body.append(Shell("roof", [(-0.27, 0.9, 0.86, FLOOR + 1.1, FLOOR + 1.22, 0.04, 0.08), (0.84, 0.9, 0.86, FLOOR + 1.1, FLOOR + 1.22, 0.04, 0.08)], "white").obj)
body.append(box("back_wall", (1.9, 0.06, 0.58), (0, -0.27, BELT + 0.28), "white", bev=0.02))
body.append(box("back_glass", (1.0, 0.02, 0.3), (0, -0.305, BELT + 0.34), "glass", bev=0.01))
for s in (-1, 1):
    body.append(bent_tube(f"a_pillar{s}", [(s * 0.98, 1.3, BELT), (s * 0.92, 0.95, FLOOR + 1.08), (s * 0.88, 0.82, FLOOR + 1.16)], 0.06, "white", res=2))
    body.append(tube(f"b_pillar{s}", (s * 0.99, 0.18, BELT), (s * 0.89, 0.18, FLOOR + 1.15), 0.05, "white", verts=8))
    body.append(tube(f"c_pillar{s}", (s * 0.99, -0.24, BELT), (s * 0.88, -0.24, FLOOR + 1.15), 0.07, "white", verts=8))
    xs = s * 1.0
    body.append(seam(f"door_front{s}", [(xs, 1.08, FLOOR + 0.05), (xs, 1.08, BELT - 0.02)]))
    body.append(seam(f"door_back{s}", [(xs, 0.0, FLOOR + 0.05), (xs, 0.0, BELT - 0.02)]))
    body.append(box(f"handle{s}", (0.03, 0.16, 0.04), (s * 1.01, 0.12, BELT - 0.12), "chrome", bev=0.01))
    # Livery: an accent band along the belt, the door number, a sponsor on the wing.
    body.append(Shell(f"band{s}", [(y, 0.012, 0.012, BELT - 0.2, BELT - 0.08, 0.004, 0.004) for y in (-0.25, 2.3, 2.76)], "accent", x=s * 1.0, n=1).obj)
    body.append(disc(f"door_disc{s}", 0.26, (s * 1.012, 0.55, FLOOR + 0.3), (s, 0, 0), "white", verts=28))
    body.append(text(f"door_num{s}", NUM, (s * 1.02, 0.55, FLOOR + 0.3), 0.3, (s, 0, 0), role="black", bold=0.06))
    body.append(text(f"wing_brand{s}", "BRUSVERK", (s * 1.012, 2.45, BELT - 0.32), 0.1, (s, 0, 0), role="white", width=0.5))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror{s}", (0.06, 0.16, 0.24), (s * 1.2, 1.15, BELT + 0.28), "chrome", bev=0.02))
    part(f"mirror_{'l' if s < 0 else 'r'}", tube(f"mirror_arm{s}", (s * 1.0, 1.15, BELT + 0.15), (s * 1.18, 1.15, BELT + 0.25), 0.02, "chrome"))
body.append(text("roof_num", NUM, (0, 0.28, FLOOR + 1.225), 0.5, (0, 0, 1), (0, 1, 0), "black", bold=0.06))
body.append(box("screen_banner", (1.7, 0.02, 0.1), (0, 0.9, FLOOR + 1.1), "black", rot=(math.radians(-50), 0, 0), bev=0.004))
body.append(text("screen_text", "MUDHOG", (0, 0.915, FLOOR + 1.112), 0.08, (0, 0.77, 0.64), role="white", width=0.8, spacing=1.2))
body.append(orient(cyl("steering", 0.19, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.45, 0.95, BELT + 0.12), (0, 1, 0.6)))
body += driver("driver", (-0.45, 0.35, FLOOR + 0.3), (-0.45, 0.93, BELT + 0.12), suit="accent", helmet="white", arm_role="accent")
# Bonnet stripes and a scoop.
for s in (-1, 1):
    body.append(Shell(f"hood_stripe{s}", [(y, 0.07, 0.07, top_at(y) - 0.02, top_at(y) + 0.008, 0.005, 0.005) for y in (1.32, 2.0, 2.74)], "black", x=s * 0.3, n=1).obj)
part("hoodscoop", box("hood_scoop", (0.5, 0.7, 0.14), (0, 2.0, top_at(2.0) + 0.06), "black", taper=(0.85, 0.8), bev=0.04))
part("hoodscoop", box("scoop_mouth", (0.42, 0.02, 0.08), (0, 2.35, top_at(2.0) + 0.07), "dark", bev=0))

# Front: chrome-framed grille, round lamps, the winch bumper.
gy = 2.79
body.append(box("grille_frame", (1.66, 0.06, 0.5), (0, gy, FLOOR + 0.3), "chrome", bev=0.03))
body.append(box("grille", (1.5, 0.06, 0.38), (0, gy + 0.02, FLOOR + 0.3), "black", bev=0.01))
for k in range(5):
    body.append(box(f"grille_bar{k}", (1.46, 0.03, 0.025), (0, gy + 0.05, FLOOR + 0.16 + k * 0.07), "chrome", bev=0))
body.append(text("grille_badge", "MUDHOG", (0, gy + 0.075, FLOOR + 0.3), 0.1, (0, 1, 0), role="accent", width=0.5))
for s in (-1, 1):
    body += lamp(f"headlamp{s}", (s * 0.62, gy + 0.06, FLOOR + 0.3), (0, 1, 0), r=0.12, depth=0.06)
    body += lamp(f"turn{s}", (s * 0.88, gy + 0.03, FLOOR + 0.3), (0, 1, 0), square=(0.08, 0.12), depth=0.04, lens="amber", bezel="chrome")
by = gy + 0.22
part("winch_bumper", box("bumper_f", (2.3, 0.3, 0.3), (0, by, FLOOR - 0.05), "black", bev=0.05))
part("winch_bumper", box("bumper_plate", (2.32, 0.02, 0.1), (0, by + 0.16, FLOOR - 0.0), "chrome", bev=0.01))
part("winch_bumper", orient(cyl("winch", 0.13, 0.7, (0, 0, 0), "gunmetal", verts=16, bev=0.02), (0, by + 0.16, FLOOR + 0.18), (1, 0, 0)))
part("winch_bumper", orient(cyl("winch_rope", 0.1, 0.5, (0, 0, 0), "accent", verts=16, bev=0.01), (0, by + 0.16, FLOOR + 0.18), (1, 0, 0)))
part("winch_bumper", bent_tube("hook", [(0, by + 0.27, FLOOR + 0.1), (0, by + 0.38, FLOOR + 0.02), (0, by + 0.36, FLOOR - 0.08)], 0.03, "chrome"))
for s in (-1, 1):
    part("winch_bumper", bent_tube(f"tow{s}", [(s * 0.75, by + 0.12, FLOOR - 0.12), (s * 0.75, by + 0.26, FLOOR - 0.12), (s * 0.75, by + 0.26, FLOOR + 0.02)], 0.035, "accent"))
    for o in lamp(f"fog{s}", (s * 0.95, by + 0.16, FLOOR - 0.04), (0, 1, 0), r=0.07, depth=0.05):
        part("winch_bumper", o)

# Snorkel up the right A-pillar, the roof light bar and spots.
part("snorkel", bent_tube("snorkel", [(0.94, 1.6, BELT - 0.1), (1.06, 1.35, BELT - 0.05), (1.04, 1.2, FLOOR + 1.0), (1.0, 1.08, FLOOR + 1.36)], 0.07, "black", res=2))
part("snorkel", box("snorkel_head", (0.18, 0.26, 0.16), (1.0, 1.16, FLOOR + 1.42), "black", bev=0.04))
for o in lightbar("roofbar", (-0.8, 0.86, FLOOR + 1.3), (0.8, 0.86, FLOOR + 1.3), 10, (0, 1, 0), h=0.12, depth=0.1):
    part("lightbar", o)
for s in (-1, 1):
    part("lightbar", tube(f"bar_mount{s}", (s * 0.75, 0.76, FLOOR + 1.21), (s * 0.75, 0.8, FLOOR + 1.29), 0.02, "black"))
    for o in lamp(f"spot{s}", (s * 0.35, 0.95, FLOOR + 1.47), (0, 1, 0), r=0.1, depth=0.08):
        part("lightbar", o)

# Bed: walls cut over the rear tyres, the tailgate with the name, stacks, a roll bar holding
# the spare.
bed_y = -1.25
bed_under = [(-2.36, FLOOR - 0.04)] + arch(RY, angs=(-50, -25, 0, 25, 50)) + [(-0.32, FLOOR - 0.04)]
body.append(box("bed_floor", (1.9, 2.0, 0.08), (0, bed_y - 0.05, FLOOR + 0.12), "dark", bev=0.01))
body.append(box("bed_front", (2.0, 0.05, 0.56), (0, -0.32, FLOOR + 0.38), "paint", bev=0.01))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    wall = Shell(f"bedwall{s}", [(y, 0.05, 0.05, zb, BELT - 0.02, 0.02, 0.02) for (y, zb) in bed_under], "paint", x=s * 0.97)
    part(f"bedwall_{side}", wall.obj)
    part(f"bedwall_{side}", Shell(f"bed_band{s}", [(y, 0.012, 0.012, BELT - 0.2, BELT - 0.08, 0.004, 0.004) for y in (-2.36, -0.32)], "accent", x=s * 1.02, n=1).obj)
    part(f"bedwall_{side}", box(f"bed_rail{s}", (0.12, 2.06, 0.04), (s * 0.97, bed_y - 0.03, BELT), "chrome", bev=0.01))
    part(f"stack_{side}", bent_tube(f"stack{s}", [(s * 0.6, bed_y + 0.8, FLOOR - 0.1), (s * 0.75, bed_y + 0.85, FLOOR + 0.3), (s * 0.75, bed_y + 0.85, FLOOR + 2.0), (s * 0.75, bed_y + 0.7, FLOOR + 2.12)], 0.08, "chrome", res=2))
    part(f"stack_{side}", orient(cyl(f"stack_band{s}", 0.095, 0.08, (0, 0, 0), "black", verts=16, bev=0.01), (s * 0.75, bed_y + 0.85, FLOOR + 1.0), (0, 0, 1)))
    part(f"stack_{side}", box(f"heatshield{s}", (0.04, 0.2, 0.7), (s * 0.84, bed_y + 0.85, FLOOR + 1.35), "alloy", bev=0.01))
    body += lamp(f"taillamp{s}", (s * 0.8, -2.39, FLOOR + 0.38), (0, -1, 0), square=(0.14, 0.24), depth=0.04, lens="taillamp", bezel="chrome")
part("tailgate", box("tailgate", (1.88, 0.06, 0.56), (0, -2.35, FLOOR + 0.36), "paint", bev=0.015))
part("tailgate", text("tailgate_name", "MUDHOG", (0, -2.384, FLOOR + 0.38), 0.3, (0, -1, 0), role="white", bold=0.05, width=1.3))
part("tailgate", box("tailgate_band", (1.9, 0.02, 0.06), (0, -2.385, FLOOR + 0.16), "accent", bev=0.005))
part("rear_bumper", box("bumper_r", (2.1, 0.22, 0.22), (0, -2.42, FLOOR - 0.08), "black", bev=0.04))
for s in (-1, 1):
    body.append(bent_tube(f"bedcage{s}", [(s * 0.95, bed_y - 0.95, FLOOR + 0.6), (s * 0.85, bed_y - 0.7, FLOOR + 1.35), (s * 0.85, bed_y + 0.85, FLOOR + 1.35), (s * 0.95, bed_y + 1.0, FLOOR + 0.6)], 0.05, "black", res=2))
body.append(tube("cage_x", (-0.85, bed_y + 0.85, FLOOR + 1.35), (0.85, bed_y + 0.85, FLOOR + 1.35), 0.05, "black"))
body.append(tube("cage_x2", (-0.85, bed_y - 0.7, FLOOR + 1.35), (0.85, bed_y - 0.7, FLOOR + 1.35), 0.05, "black"))
spare = tyre_wheel("spare", (0, 0, 0), 0.7, 0.5, tread="ag", lugs=14, rim="steel", rim_role="white", spokes=8, beadlock="black", outward=0, rim_ratio=0.55)
spare.rotation_euler = (0, math.radians(90), 0)
spare.location = (0, bed_y - 0.25, FLOOR + 0.5)
part("spare", spare)

# Black flares over the tyres, mud flaps behind them.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    tag = f"{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}"
    flare = [(y, 0.18, 0.17, z - 0.04, z + 0.03, 0.02, 0.03) for (y, z) in arch(sy, 1.0, (-58, -30, 0, 30, 58))]
    part(f"flare_{tag}", Shell(f"flare{tag}", flare, "plastic", x=sx * (TX - 0.04), n=2).obj)
    if sy < 0:
        part(f"flare_{tag}", box(f"flap{tag}", (0.42, 0.03, 0.55), (sx * (TX - 0.06), sy - R - 0.12, FLOOR - 0.35), "black", bev=0))
        part(f"flare_{tag}", text(f"flap_text{tag}", "BRUSVERK", (sx * (TX - 0.06), sy - R - 0.137, FLOOR - 0.25), 0.07, (0, -1, 0), role="white", width=0.36))

join("body", body)
join_parts()
for (name, sx, sy) in (("wheel_fl", -1, FY), ("wheel_fr", 1, FY), ("wheel_rl", -1, RY), ("wheel_rr", 1, RY)):
    tyre_wheel(name, (sx * TX, sy, R), R, 0.62, tread="ag", lugs=16, rim="steel", rim_role="white", spokes=8, beadlock="black", rim_ratio=0.52, dish=0.18, bolt_count=20)
for s, tag in ((1, ""), (-1, "_l")):
    exhaust("fx_exhaust" + tag, (s * 0.75, bed_y + 0.7, FLOOR + 2.12), (0, -0.78, 0.62), 0.075)
export(os.path.abspath(out))
