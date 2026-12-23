"""DUNE HAULER: a big diesel desert-race truck. A long bonnet and a tall cab with a big raked
windscreen, a white roof with an air scoop and an LED light bar, twin chrome exhaust stacks,
a spare stood up behind the cab, and a flatbed of strapped-down fuel drums. Race livery with
the number 505 on the doors and roof, blue steel wheels on chunky mud tyres.

    blender -b -P tools/blender/build_rig.py -- models/vehicles/rig.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/rig.glb"
reset()

R = 0.62
FY, RY = 1.85, -1.75
NUM = "505"
CAB_B, CAB_F = -0.28, 1.32     # back wall and windscreen base
BELT = 1.88                    # door tops
ROOF = 2.6
body = []


def arch(axle, rf, angs=(-60, -30, 0, 30, 60)):
    return [(axle + rf * math.sin(math.radians(a)), R + rf * math.cos(math.radians(a))) for a in angs]


# Ladder frame, axles on leaf springs, a pair of coil-over dampers at each wheel.
for s in (-1, 1):
    body.append(box(f"rail{s}", (0.16, 5.6, 0.26), (s * 0.55, 0.05, 0.92), "dark", bev=0.015))
for y in (-2.4, -1.0, 0.4, 1.7, 2.8):
    body.append(box(f"xmember{y}", (1.1, 0.14, 0.14), (0, y, 0.92), "dark", bev=0.01))
for sy in (FY, RY):
    body.append(tube(f"axle{sy}", (-1.0, sy, R), (1.0, sy, R), 0.08, "gunmetal"))
    body.append(ball(f"diff{sy}", 0.22, (0.1, sy, R), "gunmetal", scale=(1.0, 0.9, 0.9)))
    for s in (-1, 1):
        body.append(box(f"leaf{s}{sy}", (0.1, 1.2, 0.1), (s * 0.55, sy, R + 0.16), "black", bev=0.015))
        body += coilover(f"damper{s}{sy}", (s * 0.72, sy + 0.25, 1.05), (s * 0.78, sy + 0.18, R + 0.05), r=0.07, turns=6)
        body += coilover(f"damper_b{s}{sy}", (s * 0.72, sy - 0.25, 1.05), (s * 0.78, sy - 0.18, R + 0.05), r=0.07, turns=6)

# Cab: the lower body in the racer's colour, a glass house with a big raked windscreen, a white
# roof and pillars, a white back wall.
cab = Shell("cab", [(CAB_B, 1.04, 1.02, 1.08, BELT, 0.05, 0.08), (CAB_F, 1.04, 1.02, 1.08, BELT, 0.05, 0.08)], "paint")
body.append(cab.obj)
house = Shell("house", [
    (CAB_B + 0.02, 1.0, 0.93, BELT - 0.04, ROOF - 0.02, 0.03, 0.08),
    (0.9, 1.0, 0.95, BELT - 0.04, ROOF - 0.02, 0.03, 0.08),
    (CAB_F + 0.02, 1.0, 0.97, BELT - 0.06, BELT + 0.04, 0.03, 0.03),
], "glass")
body.append(house.obj)
part("roof", Shell("roof", [(CAB_B - 0.03, 0.98, 0.95, ROOF - 0.08, ROOF + 0.05, 0.04, 0.1), (0.98, 0.98, 0.95, ROOF - 0.08, ROOF + 0.05, 0.04, 0.1)], "white").obj)
part("roof", text("roof_num", NUM, (0, 0.2, ROOF + 0.052), 0.6, (0, 0, 1), (0, 1, 0), "black", bold=0.06))
body.append(box("back_wall", (2.0, 0.06, ROOF - BELT), (0, CAB_B - 0.02, (ROOF + BELT) / 2), "white", bev=0.02))
body.append(box("back_glass", (0.9, 0.02, 0.32), (0, CAB_B - 0.055, BELT + 0.36), "glass", bev=0.01))
body.append(box("sun_visor", (1.9, 0.3, 0.04), (0, 1.1, ROOF + 0.0), "black", rot=(math.radians(-12), 0, 0), bev=0.015))
body.append(text("visor_text", "BRUSVERK", (0, 1.12, ROOF - 0.02), 0.12, (0, 0.98, -0.2), role="white", width=1.0, spacing=1.2))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    body.append(bent_tube(f"a_pillar{s}", [(s * 1.01, CAB_F + 0.03, BELT), (s * 0.97, 1.1, 2.3), (s * 0.95, 0.92, ROOF - 0.02)], 0.06, "white", res=2))
    body.append(tube(f"b_pillar{s}", (s * 1.0, 0.42, BELT), (s * 0.94, 0.42, ROOF - 0.03), 0.06, "white", verts=8))
    body.append(tube(f"c_pillar{s}", (s * 1.0, CAB_B + 0.02, BELT), (s * 0.94, CAB_B + 0.02, ROOF - 0.03), 0.08, "white", verts=8))
    xs = s * 1.04
    # Door: shut lines, handle, a white number board, the name, an accent band below.
    part(f"door_{side}", box(f"door{s}", (0.03, 1.1, 0.72), (s * 1.045, 0.55, 1.47), "paint", bev=0.01))
    part(f"door_{side}", plate(f"door_board{s}", 0.8, 0.42, (s * 1.065, 0.55, 1.52), (s, 0, 0), role="white", r=0.06))
    part(f"door_{side}", text(f"door_num{s}", NUM, (s * 1.072, 0.55, 1.52), 0.34, (s, 0, 0), role="black", bold=0.06))
    part(f"door_{side}", box(f"handle{s}", (0.03, 0.16, 0.04), (s * 1.07, 0.12, 1.78), "chrome", bev=0.01))
    body.append(seam(f"door_line_f{s}", [(xs + s * 0.005, 1.12, 1.1), (xs + s * 0.005, 1.12, BELT - 0.02)]))
    body.append(seam(f"door_line_b{s}", [(xs + s * 0.005, -0.02, 1.1), (xs + s * 0.005, -0.02, BELT - 0.02)]))
    body.append(box(f"cab_band{s}", (0.012, CAB_F - CAB_B, 0.1), (xs, (CAB_F + CAB_B) / 2, 1.17), "accent", bev=0.004))
    body.append(text(f"door_name{s}", "DUNE HAULER", (xs + s * 0.002, 0.55, 1.2), 0.09, (s, 0, 0), role="white", width=0.8))
    # Mirrors on long arms, a step, a fuel tank under the door.
    part(f"mirror_{side}", box(f"mirror{s}", (0.07, 0.22, 0.34), (s * 1.38, 1.05, 2.05), "black", bev=0.025))
    part(f"mirror_{side}", box(f"mirror_glass{s}", (0.05, 0.012, 0.28), (s * 1.38, 1.165, 2.05), "glass", bev=0))
    part(f"mirror_{side}", bent_tube(f"mirror_arm{s}", [(s * 1.03, 1.2, 1.85), (s * 1.3, 1.1, 1.92), (s * 1.38, 1.05, 1.88)], 0.02, "chrome"))
    part(f"step_{side}", box(f"step{s}", (0.3, 0.6, 0.06), (s * 0.98, 0.7, 0.88), "alloy", bev=0.01))
    part(f"tank_{side}", orient(cyl(f"tank{s}", 0.25, 1.1, (0, 0, 0), "chrome", verts=24, bev=0.03), (s * 0.85, -0.3, 0.78), (0, 1, 0)))
    for k in (-0.35, 0.35):
        part(f"tank_{side}", orient(cyl(f"tank_strap{s}{k}", 0.255, 0.05, (0, 0, 0), "black", verts=24, bev=0), (s * 0.85, -0.3 + k, 0.78), (0, 1, 0)))
    # Amber markers on the roof corners.
    for o in lamp(f"marker{s}", (s * 0.85, 0.98, ROOF + 0.02), (0, 1, 0.2), square=(0.1, 0.05), depth=0.04, lens="amber", bezel="black"):
        body.append(o)
body += driver("driver", (-0.5, 0.3, 1.45), (-0.5, 0.95, 1.95), suit="accent", helmet="white", arm_role="accent")
body.append(orient(cyl("steering", 0.21, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.5, 0.97, 1.95), (0, 1, 0.5)))

# Roof: an air scoop, the LED bar across the front edge.
part("scoop", box("roof_scoop", (0.7, 0.9, 0.2), (0, 0.15, ROOF + 0.14), "black", taper=(0.85, 0.75), bev=0.05))
part("scoop", box("scoop_mouth", (0.56, 0.02, 0.12), (0, 0.55, ROOF + 0.15), "dark", bev=0))
for o in lightbar("lightbar", (-0.86, 0.94, ROOF + 0.2), (0.86, 0.94, ROOF + 0.2), 10, (0, 1, 0), h=0.13, depth=0.12):
    part("lightbar", o)
for s in (-1, 1):
    part("lightbar", tube(f"bar_mount{s}", (s * 0.8, 0.82, ROOF + 0.04), (s * 0.8, 0.88, ROOF + 0.18), 0.025, "black"))

# Bonnet: long and square, sloping a little to the grille, with a bulge, stripes and vents.
HOOD_F = 3.05


def hood_top(y):
    return BELT - 0.02 - (y - CAB_F) * 0.1


hood = Shell("hood", [(y, 0.92, 0.88, 1.02, hood_top(y), 0.05, 0.09) for y in (CAB_F - 0.02, 2.2, HOOD_F)], "paint")
body.append(hood.obj)
body.append(Shell("hood_bulge", [(y, 0.36, 0.3, hood_top(y) - 0.1, hood_top(y) + 0.07, 0.03, 0.06) for y in (CAB_F + 0.05, 2.0, HOOD_F - 0.15)], "paint").obj)
for s in (-1, 1):
    body.append(Shell(f"hood_stripe{s}", [(y, 0.06, 0.06, hood_top(y) - 0.02, hood_top(y) + 0.008, 0.005, 0.005) for y in (CAB_F + 0.02, 2.2, HOOD_F - 0.01)], "white", x=s * 0.55, n=1).obj)
    for k in range(3):
        body.append(box(f"vent{s}{k}", (0.02, 0.4, 0.04), (s * 0.925, 1.75, 1.42 + k * 0.09), "black", bev=0.005))
    body.append(text(f"hood_brand{s}", "BRUSVERK", (s * 0.923, 2.45, 1.48), 0.2, (s, 0, 0), role="white", bold=0.05, width=1.0))
    body.append(box(f"hood_band{s}", (0.012, HOOD_F - CAB_F, 0.1), (s * 0.922, (HOOD_F + CAB_F) / 2, 1.17), "accent", bev=0.004))

# Front: a tall grille with chrome bars, big round lamps, a heavy bumper with tow hooks, fogs
# and a skid plate.
part("grille", box("grille", (1.04, 0.08, 0.64), (0, HOOD_F + 0.02, 1.36), "black", bev=0.02))
part("grille", box("grille_frame", (1.14, 0.06, 0.74), (0, HOOD_F, 1.36), "chrome", bev=0.03))
for k in range(6):
    part("grille", box(f"grille_bar{k}", (0.04, 0.04, 0.58), (-0.4 + k * 0.16, HOOD_F + 0.07, 1.36), "chrome", bev=0))
part("grille", text("grille_badge", "DUNE HAULER", (0, HOOD_F + 0.075, 1.78), 0.09, (0, 1, 0), role="white", width=0.8))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    for o in lamp(f"headlamp{s}", (s * 0.74, HOOD_F + 0.04, 1.56), (0, 1, 0), r=0.13, depth=0.1):
        part(f"lamp_{side}", o)
    for o in lamp(f"turn{s}", (s * 0.74, HOOD_F + 0.04, 1.3), (0, 1, 0), square=(0.16, 0.07), depth=0.05, lens="amber", bezel="black"):
        part(f"lamp_{side}", o)
BY = HOOD_F + 0.3
part("bumper", box("bumper_f", (2.3, 0.34, 0.34), (0, BY, 0.98), "black", bev=0.05))
part("bumper", box("bumper_strip", (2.32, 0.02, 0.08), (0, BY + 0.18, 1.04), "accent", bev=0.005))
part("bumper", box("skid", (1.5, 0.7, 0.04), (0, BY - 0.2, 0.68), "alloy", rot=(math.radians(22), 0, 0), bev=0.01))
for s in (-1, 1):
    part("bumper", bent_tube(f"tow{s}", [(s * 0.55, BY + 0.12, 0.88), (s * 0.55, BY + 0.3, 0.88), (s * 0.55, BY + 0.3, 1.04)], 0.04, "accent"))
    for o in lamp(f"fog{s}", (s * 0.95, BY + 0.18, 0.98), (0, 1, 0), r=0.08, depth=0.05):
        part("bumper", o)
part("bumper", plate("front_plate", 0.6, 0.16, (0, BY + 0.175, 0.92), (0, 1, 0), role="white", r=0.02))
part("bumper", text("front_plate_num", NUM, (0, BY + 0.182, 0.92), 0.12, (0, 1, 0), role="black", bold=0.05))

# Fenders: black arches over the front tyres, flat-topped boxes over the rear, mud flaps.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    tag = f"{sx}{sy}"
    x = sx * (1.2 if sy > 0 else 1.25)
    st = [(y, 0.26, 0.25, z - 0.04, z + 0.03, 0.02, 0.04) for (y, z) in arch(sy, R + 0.15)]
    part(f"fender{tag}", Shell(f"fender{tag}", st, "plastic", x=x, n=2).obj)
    part(f"fender{tag}", Shell(f"fender_lip{tag}", [(y, 0.012, 0.012, zb - 0.02, zt, 0.004, 0.004) for (y, _, _, zb, zt, _, _) in st], "accent", x=x + sx * 0.26, n=1).obj)
    flap_y = sy - R - 0.24
    part(f"fender{tag}", box(f"flap{tag}", (0.46, 0.03, 0.36), (x, flap_y, 0.6), "black", bev=0))
    part(f"fender{tag}", text(f"flap_text{tag}", "BRUSVERK", (x, flap_y - (0.017 if sy < 0 else -0.017), 0.68), 0.07, (0, -1 if sy < 0 else 1, 0), role="white", width=0.4))

# Twin chrome stacks behind the cab, with heat shields and black rain caps.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    sx = s * 0.95
    sy = CAB_B - 0.24
    part(f"stack_{side}", bent_tube(f"stack{s}", [(s * 0.7, sy, 1.0), (sx, sy, 1.3), (sx, sy, 2.92), (sx, sy - 0.12, 3.06)], 0.09, "chrome", res=2))
    part(f"stack_{side}", orient(cyl(f"stack_cap{s}", 0.105, 0.08, (0, 0, 0), "black", verts=16, bev=0.01), (sx, sy - 0.16, 3.09), (0, -0.7, 0.7)))
    part(f"stack_{side}", box(f"heatshield{s}", (0.04, 0.26, 0.9), (s * 1.06, sy, 2.1), "alloy", bev=0.01))
    for k in range(4):
        part(f"stack_{side}", box(f"shield_slot{s}{k}", (0.045, 0.16, 0.025), (s * 1.06, sy, 1.78 + k * 0.2), "black", bev=0))
    part(f"stack_{side}", tube(f"stack_bracket{s}", (sx, sy, 2.4), (s * 0.94, CAB_B - 0.03, 2.4), 0.02, "black"))

# The spare stood up behind the cab, on a frame.
spare = tyre_wheel("spare1", (0, 0, 0), 0.52, 0.4, tread="mt", lugs=18, rim="steel", rim_role="accent", spokes=8, beadlock="black", outward=0, rim_ratio=0.55)
spare.rotation_euler = (0, 0, math.pi / 2)   # face to the back, where the chase camera is
spare.location = (0, CAB_B - 0.45, 1.36 + 0.56)
part("spare", spare)
for s in (-1, 1):
    part("spare", tube(f"spare_post{s}", (s * 0.28, CAB_B - 0.45, 1.36), (s * 0.28, CAB_B - 0.45, 2.3), 0.035, "black"))
part("spare", tube("spare_top", (-0.28, CAB_B - 0.45, 2.3), (0.28, CAB_B - 0.45, 2.3), 0.035, "black"))

# Flatbed: a deck with low sides and a rail, drums and a toolbox strapped down.
bed_y = -1.95
body.append(box("bed", (2.24, 2.1, 0.12), (0, bed_y, 1.36), "gunmetal", bev=0.02))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    part(f"bedwall_{side}", box(f"bedwall{s}", (0.05, 2.06, 0.3), (s * 1.1, bed_y, 1.55), "paint", bev=0.01))
    part(f"bedwall_{side}", box(f"bedwall_band{s}", (0.055, 2.06, 0.06), (s * 1.102, bed_y, 1.5), "accent", bev=0.004))
    part(f"bedwall_{side}", text(f"bed_brand{s}", "KESTREL OIL", (s * 1.128, bed_y, 1.6), 0.11, (s, 0, 0), role="white", width=1.0))
    part(f"bedwall_{side}", tube(f"bed_rail{s}", (s * 1.08, bed_y + 1.0, 1.85), (s * 1.08, bed_y - 1.0, 1.85), 0.03, "black"))
    for k in range(3):
        part(f"bedwall_{side}", tube(f"bed_post{s}{k}", (s * 1.08, bed_y + 0.95 - k * 0.95, 1.6), (s * 1.08, bed_y + 0.95 - k * 0.95, 1.85), 0.025, "black"))
for k, (x, y, role) in enumerate(((-0.55, bed_y + 0.6, "accent"), (0.05, bed_y + 0.6, "white"), (-0.55, bed_y + 0.0, "accent"), (0.62, bed_y + 0.55, "accent"))):
    part(f"drum{k}", cyl(f"drum{k}", 0.28, 0.86, (x, y, 1.85), role, verts=20, bev=0.02))
    for dz in (-0.2, 0.2):
        part(f"drum{k}", cyl(f"drum_hoop{k}{dz}", 0.288, 0.03, (x, y, 1.85 + dz), "black", verts=20, bev=0))
    part(f"drum{k}", cyl(f"drum_cap{k}", 0.05, 0.02, (x + 0.12, y, 2.29), "chrome", verts=10, bev=0))
part("toolbox", box("toolbox", (0.9, 0.5, 0.45), (0.3, bed_y - 0.65, 1.65), "black", bev=0.04))
part("toolbox", box("toolbox_lid", (0.92, 0.52, 0.04), (0.3, bed_y - 0.65, 1.88), "alloy", bev=0.01))
for y in (bed_y + 0.6, bed_y + 0.0):
    body.append(box(f"strap{y}", (1.6, 0.05, 0.02), (0, y, 2.3), "black", bev=0))

# Rear: a bumper bar with lamps, a plate, the stop-light bar.
part("tailgate", box("tailgate", (2.2, 0.05, 0.4), (0, bed_y - 1.06, 1.58), "paint", bev=0.01))
part("tailgate", text("tailgate_name", "DUNE HAULER", (0, bed_y - 1.088, 1.6), 0.18, (0, -1, 0), role="white", width=1.6))
part("rear_bumper", box("rear_bumper", (2.2, 0.16, 0.2), (0, bed_y - 1.12, 1.05), "black", bev=0.03))
for s in (-1, 1):
    for o in lamp(f"tail{s}", (s * 0.8, bed_y - 1.21, 1.06), (0, -1, 0), square=(0.24, 0.1), depth=0.04, lens="taillamp", bezel="black"):
        body.append(o)
body.append(plate("rear_plate", 0.5, 0.14, (0, bed_y - 1.205, 1.06), (0, -1, 0), role="white", r=0.02))
body.append(text("rear_plate_num", NUM, (0, bed_y - 1.212, 1.06), 0.1, (0, -1, 0), role="black", bold=0.05))

join("body", body)
join_parts()
tyre_wheel("wheel_fl", (-1.2, FY, R), R, 0.46, tread="mt", lugs=20, rim="steel", rim_role="accent", spokes=8, beadlock="black", rim_ratio=0.55, bolt_count=20)
tyre_wheel("wheel_fr", (1.2, FY, R), R, 0.46, tread="mt", lugs=20, rim="steel", rim_role="accent", spokes=8, beadlock="black", rim_ratio=0.55, bolt_count=20)
tyre_wheel("wheel_rl", (-1.25, RY, R), R, 0.52, tread="mt", lugs=20, rim="steel", rim_role="accent", spokes=8, beadlock="black", rim_ratio=0.55, bolt_count=20)
tyre_wheel("wheel_rr", (1.25, RY, R), R, 0.52, tread="mt", lugs=20, rim="steel", rim_role="accent", spokes=8, beadlock="black", rim_ratio=0.55, bolt_count=20)
for s, tag in ((1, ""), (-1, "_l")):
    exhaust("fx_exhaust" + tag, (s * 0.95, CAB_B - 0.43, 3.12), (0, -0.7, 0.7), 0.09)
export(os.path.abspath(out))
