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
from people import loft, on_surface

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
        body += coilover(f"damper{s}{sy}", (s * 0.67, sy + 0.25, 1.05), (s * 0.7, sy + 0.18, R + 0.05), r=0.07, turns=6)
        body += coilover(f"damper_b{s}{sy}", (s * 0.67, sy - 0.25, 1.05), (s * 0.7, sy - 0.18, R + 0.05), r=0.07, turns=6)

# Cab: the lower body in the racer's colour, a glass house with a big raked windscreen, a white
# roof and pillars, a white back wall.
SEC = ((1.02, -0.05), (1.1, -0.01), (1.3, 0.0), (1.62, 0.0), (1.7, 0.018), (1.78, 0.016), (1.84, -0.02), (1.9, -0.05))


def side_at(y, z):
    """The cab's side: rolled under at the sill, a pressed ridge under the windows."""
    return 1.04 + section(SEC, z)


cab_side = {}
for s in (-1, 1):
    cab_side[s] = flank(f"cab{s}", s, [(CAB_B, 1.05), (0.2, 1.05), (0.8, 1.05), (CAB_F - 0.34, 1.06), (CAB_F - 0.17, 1.2), (CAB_F, 1.44)], lambda y: BELT, side_at)
    body.append(cab_side[s])
    body.append(box(f"door_card{s}", (0.05, CAB_F - CAB_B - 0.36, 0.76), (s * 0.95, (CAB_F + CAB_B) / 2 - 0.18, 1.47), "black", bev=0.02))
    body.append(seam(f"belt{s}", [(s * 1.0, y, BELT) for y in (CAB_F, 0.8, 0.2, CAB_B)], 0.015))
body.append(box("cab_floor", (1.9, CAB_F - CAB_B - 0.36, 0.08), (0, (CAB_F + CAB_B) / 2 - 0.18, 1.1), "plastic", bev=0.01))
body.append(box("cab_back", (2.0, 0.06, 0.8), (0, CAB_B + 0.02, 1.47), "paint", bev=0.02))
body.append(skin("dash", [oval(y, zb, zt, 0.92, 0.9, 5) for y, zb, zt in ((1.3, 1.5, 1.86), (1.12, 1.52, 1.93), (1.0, 1.6, 1.88))], "black"))
for x in (-0.5, 0.5):
    body.append(bucket_seat(f"seat{x}", x, 0.52, 1.48))
house = Shell("house", [
    (CAB_B + 0.02, 0.97, 0.92, BELT - 0.03, ROOF - 0.02, 0.03, 0.08),
    (0.9, 0.97, 0.93, BELT - 0.03, ROOF - 0.02, 0.03, 0.08),
    (CAB_F + 0.02, 0.97, 0.95, BELT - 0.05, BELT + 0.02, 0.03, 0.03),
], "glass")
body.append(house.obj)
roof_o = sheet("roof", [[(x * w, y, z + 0.045 * (1 - x * x) - (0.08 if abs(x) == 1 else 0)) for x in (-1, -0.94, -0.5, 0, 0.5, 0.94, 1)] for y, w, z in ((CAB_B - 0.06, 0.95, ROOF - 0.02), (CAB_B + 0.04, 0.985, ROOF + 0.02), (0.35, 0.99, ROOF + 0.035), (0.95, 0.985, ROOF + 0.015), (1.05, 0.95, ROOF - 0.04))], "white", t=0.035)
part("roof", roof_o)
part("roof", on_surface(text("roof_num", NUM, (0, -0.02, ROOF + 0.4), 0.42, (0, 0, 1), (0, 1, 0), "black"), roof_o, 0.003))
body.append(box("back_wall", (2.0, 0.06, ROOF - BELT), (0, CAB_B - 0.02, (ROOF + BELT) / 2), "white", bev=0.02))
body.append(box("back_glass", (0.9, 0.02, 0.32), (0, CAB_B - 0.055, BELT + 0.36), "glass", bev=0.01))
body.append(sheet("sun_visor", [[(x, y - 0.12 * (x / 0.95) ** 4, z) for x in (-0.95, -0.7, 0, 0.7, 0.95)] for y, z in ((1.0, ROOF + 0.0), (1.17, ROOF - 0.035), (1.27, ROOF - 0.1))], "black", t=0.012))
body.append(text("visor_text", "BRUSVERK", (0, 1.236, ROOF - 0.062), 0.1, (0, 0.55, 0.83), role="white", width=1.0, spacing=1.2))
for x in (-0.6, 0.1):
    body.append(bent_tube(f"wiper{x}", [(x, 1.36, BELT + 0.01), (x + 0.04, 1.32, BELT + 0.12), (x + 0.5, 1.25, BELT + 0.22)], 0.009, "black"))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    body.append(pillar(f"a_pillar{s}", [(s * 0.98, CAB_F + 0.03, BELT - 0.01), (s * 0.965, 1.13, 2.24), (s * 0.94, 0.92, ROOF - 0.02)], 0.1, 0.06, "white"))
    body.append(pillar(f"b_pillar{s}", [(s * 0.985, 0.86, BELT - 0.01), (s * 0.965, 0.86, 2.2), (s * 0.94, 0.84, ROOF - 0.03)], 0.04, 0.035, "black"))
    body.append(pillar(f"c_pillar{s}", [(s * 0.98, CAB_B + 0.12, BELT - 0.01), (s * 0.965, CAB_B + 0.12, 2.2), (s * 0.94, CAB_B + 0.12, ROOF - 0.03)], 0.28, 0.06, "white"))
    xs = s * 1.04
    # Door: shut lines, handle, a white number board, the name, an accent band below.
    door = flank(f"door{s}", s, [(y, 1.1) for y in (0.0, 0.4, 0.8, 1.12)], lambda y: BELT - 0.01, lambda y, z: side_at(y, z) + 0.014, t=0.012)
    part(f"door_{side}", door)
    far = s * 1.4
    part(f"door_{side}", on_surface(plate(f"door_board{s}", 0.68, 0.34, (far, 0.56, 1.45), (s, 0, 0), role="white", r=0.05, t=0.001), door, 0.003))
    part(f"door_{side}", on_surface(text(f"door_num{s}", NUM, (far, 0.56, 1.45), 0.3, (s, 0, 0), role="black"), door, 0.005))
    part(f"door_{side}", plate(f"handle_cup{s}", 0.17, 0.06, (s * 1.075, 0.13, 1.74), (s, 0, 0), role="dark", r=0.02, t=0.004))
    part(f"door_{side}", box(f"handle{s}", (0.02, 0.14, 0.022), (s * 1.086, 0.13, 1.745), "chrome", bev=0.008))
    part(f"door_{side}", tube(f"grab{s}", (s * 1.1, -0.1, 1.3), (s * 1.1, -0.1, 1.8), 0.014, "chrome"))
    body += [box(f"hinge{s}{z}", (0.03, 0.05, 0.09), (s * 1.045, 1.14, z), "gunmetal", bev=0.008) for z in (1.25, 1.65)]
    body.append(text(f"door_name{s}", "DUNE HAULER", (s * 1.064, 0.56, 1.2), 0.075, (s, 0, 0), role="white", width=0.7))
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
part("scoop", skin("roof_scoop", [oval(y, ROOF + 0.03, zt, w, w * 0.86, 4) for y, zt, w in ((0.58, ROOF + 0.24, 0.34), (0.5, ROOF + 0.255, 0.36), (0.2, ROOF + 0.24, 0.35), (-0.25, ROOF + 0.1, 0.27))], "black"))
part("scoop", plate("scoop_mouth", 0.56, 0.12, (0, 0.583, ROOF + 0.15), (0, 1, 0), role="dark", r=0.03, t=0.004))
for o in lightbar("lightbar", (-0.86, 0.94, ROOF + 0.2), (0.86, 0.94, ROOF + 0.2), 10, (0, 1, 0), h=0.13, depth=0.12):
    part("lightbar", o)
for s in (-1, 1):
    part("lightbar", tube(f"bar_mount{s}", (s * 0.8, 0.82, ROOF + 0.04), (s * 0.8, 0.88, ROOF + 0.18), 0.025, "black"))

# Bonnet: long and square, sloping a little to the grille, with a bulge, stripes and vents.
HOOD_F = 3.05


def hood_top(y):
    return BELT - 0.02 - (y - CAB_F) * 0.1


def hood_side(y, z):
    return 0.95 - (y - CAB_F) * 0.012 + section(((1.0, -0.05), (1.08, 0.0), (1.5, 0.0), (1.62, 0.012), (1.7, -0.005), (1.8, -0.05), (1.9, -0.1)), z + (y - CAB_F) * 0.1)


for s in (-1, 1):
    hs = flank(f"hood_side{s}", s, [(CAB_F - 0.02, 1.38), (1.43, 1.4)] + [(y, z) for (y, z) in arch(FY, R + 0.26, (-20, 0, 20, 40, 60))] + [(2.66, 1.02), (HOOD_F, 1.02)], hood_top, hood_side)
    body.append(hs)
    for k in range(5):   # louvres
        body.append(sheet(f"louvre{s}{k}", [[(s * (hood_side(1.7, 1.5) + d), y, 1.5 + k * 0.045 + dz) for d, dz in ((0.0, 0.018), (0.018, 0.0), (0.0, -0.012))] for y in (1.5, 1.52, 1.9, 1.92)], "black", t=0.003, nu=2, nv=2))
    body.append(on_surface(text(f"hood_brand{s}", "BRUSVERK", (s * 1.3, 2.5, 1.5), 0.14, (s, 0, 0), role="white", width=0.75), hs, 0.003))
    body.append(seam(f"hood_edge{s}", [(s * (hood_side(y, 9) + 0.002), y, hood_top(y) + 0.002) for y in (CAB_F, 1.9, 2.5, HOOD_F)], 0.007))
    for y in (1.75, 2.75):   # rubber bonnet latches
        body.append(box(f"latch{s}{y}", (0.02, 0.04, 0.14), (s * (hood_side(y, 1.62) + 0.01), y, hood_top(y) - 0.12), "rubber", bev=0.008))
hood = sheet("hood", [[(x * hood_side(y, 9), y, hood_top(y) + 0.035 * (1 - x ** 4) + 0.05 * math.exp(-(x / 0.4) ** 6)) for x in (-1, -0.92, -0.65, -0.46, -0.33, 0, 0.33, 0.46, 0.65, 0.92, 1)] for y in (CAB_F - 0.04, 1.8, 2.4, 2.9, HOOD_F + 0.02)], "paint", t=0.015, nu=4)
body.append(hood)
for s in (-1, 1):
    body.append(on_surface(plate(f"hood_stripe{s}", 0.1, 1.68, (s * 0.62, (CAB_F + HOOD_F) / 2, 2.2), (0, 0, 1), (0, 1, 0), "white", r=0.004, t=0.001), hood, 0.002))
body.append(box("engine_bay", (1.3, HOOD_F - CAB_F - 0.1, 0.66), (0, (HOOD_F + CAB_F) / 2, 1.38), "plastic", bev=0.02))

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
part("bumper", bumper("bumper_f", [(-1.16, BY - 0.38, 0.96), (-1.12, BY - 0.08, 0.96), (-0.85, BY + 0.03, 0.96), (0, BY + 0.05, 0.96), (0.85, BY + 0.03, 0.96), (1.12, BY - 0.08, 0.96), (1.16, BY - 0.38, 0.96)], 0.32, 0.24))
for s in (-1, 1):
    part("bumper", bent_tube(f"bull{s}", [(s * 0.3, BY + 0.08, 1.05), (s * 0.3, BY + 0.1, 1.6), (s * 0.3, BY - 0.12, 1.76)], 0.03, "black"))
part("bumper", tube("bull_x", (-0.62, BY + 0.1, 1.5), (0.62, BY + 0.1, 1.5), 0.028, "black"))
part("bumper", bolts("bumper_bolts", [(x, BY + 0.175, 0.96 + z) for x in (-0.42, 0.42) for z in (-0.09, 0.09)], (0, 1, 0), r=0.022))

part("bumper", box("skid", (1.5, 0.7, 0.04), (0, BY - 0.2, 0.68), "alloy", rot=(math.radians(22), 0, 0), bev=0.01))
for s in (-1, 1):
    part("bumper", bent_tube(f"tow{s}", [(s * 0.55, BY + 0.12, 0.88), (s * 0.55, BY + 0.3, 0.88), (s * 0.55, BY + 0.3, 1.04)], 0.04, "accent"))
    for o in lamp(f"fog{s}", (s * 0.95, BY + 0.15, 0.96), (0, 1, 0), r=0.075, depth=0.05):
        part("bumper", o)
part("bumper", plate("front_plate", 0.6, 0.16, (0, BY + 0.175, 0.92), (0, 1, 0), role="white", r=0.02))
part("bumper", text("front_plate_num", NUM, (0, BY + 0.182, 0.92), 0.12, (0, 1, 0), role="black", bold=0.05))

# Fenders: black arches over the front tyres, flat-topped boxes over the rear, mud flaps.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    tag = f"{sx}{sy}"
    x = sx * (1.2 if sy > 0 else 1.25)
    part(f"fender{tag}", arch_fender(f"fender{tag}", sx, abs(x) - 0.27, abs(x) + 0.27, sy, R, R + 0.26, -60, 56, "plastic", drop=0.07, t=0.014, crown=0.025, sweep=0.05))
    for a in (-35, 35):
        part(f"fender{tag}", tube(f"fender_stay{tag}{a}", (sx * 0.6, sy + 0.4 * math.sin(math.radians(a)), 1.3), (x, sy + (R + 0.25) * math.sin(math.radians(a)), R + (R + 0.25) * math.cos(math.radians(a))), 0.022, "black"))
    flap_y = sy - R - 0.24
    part(f"fender{tag}", box(f"flap{tag}", (0.46, 0.03, 0.36), (x, flap_y, 0.6), "black", bev=0))
    part(f"fender{tag}", text(f"flap_text{tag}", "BRUSVERK", (x, flap_y - (0.017 if sy < 0 else -0.017), 0.68), 0.07, (0, -1 if sy < 0 else 1, 0), role="white", width=0.4))

# Twin chrome stacks behind the cab, with heat shields and black rain caps.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    sx = s * 0.95
    sy = CAB_B - 0.24
    part(f"stack_{side}", bent_tube(f"stack{s}", [(s * 0.7, sy, 1.0), (s * 0.82, sy, 1.1), (sx * 0.985, sy, 1.24), (sx, sy, 1.4), (sx, sy, 2.86), (sx, sy - 0.03, 2.97), (sx, sy - 0.12, 3.07)], 0.078, "chrome", res=4, smooth=True))
    part(f"stack_{side}", orient(cyl(f"stack_cap{s}", 0.105, 0.08, (0, 0, 0), "black", verts=16, bev=0.01), (sx, sy - 0.16, 3.09), (0, -0.7, 0.7)))
    part(f"stack_{side}", sheet(f"heatshield{s}", [[(sx + s * 0.105 * math.cos(a), sy + 0.105 * math.sin(a), z) for a in (-1.2, -0.6, 0, 0.6, 1.2)] for z in (1.65, 1.95, 2.25, 2.55)], "alloy", t=0.004))
    for k in range(9):
        part(f"stack_{side}", box(f"shield_slot{s}{k}", (0.012, 0.09, 0.02), (sx + s * 0.103, sy, 1.75 + k * 0.088), "dark", bev=0.004))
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
body.append(box("bed", (1.92, 2.1, 0.12), (0, bed_y, 1.36), "gunmetal", bev=0.02))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    part(f"bedwall_{side}", box(f"bedwall{s}", (0.05, 2.06, 0.3), (s * 0.94, bed_y, 1.55), "paint", bev=0.01))
    part(f"bedwall_{side}", box(f"bedwall_band{s}", (0.055, 2.06, 0.06), (s * 0.942, bed_y, 1.5), "accent", bev=0.004))
    part(f"bedwall_{side}", text(f"bed_brand{s}", "KESTREL OIL", (s * 0.968, bed_y, 1.6), 0.11, (s, 0, 0), role="white", width=1.0))
    part(f"bedwall_{side}", tube(f"bed_rail{s}", (s * 0.92, bed_y + 1.0, 1.85), (s * 0.92, bed_y - 1.0, 1.85), 0.03, "black"))
    for k in range(3):
        part(f"bedwall_{side}", tube(f"bed_post{s}{k}", (s * 0.92, bed_y + 0.95 - k * 0.95, 1.6), (s * 0.92, bed_y + 0.95 - k * 0.95, 1.85), 0.025, "black"))
for k, (x, y, role) in enumerate(((-0.55, bed_y + 0.6, "accent"), (0.05, bed_y + 0.6, "white"), (-0.55, bed_y + 0.0, "accent"), (0.62, bed_y + 0.55, "accent"))):
    drum = [(0.0, 0.272), (0.02, 0.284), (0.05, 0.28), (0.26, 0.28), (0.285, 0.293), (0.31, 0.28), (0.55, 0.28), (0.575, 0.293), (0.6, 0.28), (0.81, 0.28), (0.84, 0.284), (0.86, 0.272), (0.855, 0.262), (0.845, 0.26), (0.845, 0.0)]
    import bmesh as _bm
    import common as C
    bm = _bm.new()
    C._lathe(bm, drum, 40)
    _bm.ops.recalc_face_normals(bm, faces=bm.faces)
    d = mesh_obj(f"drum{k}", bm, role, smooth_angle=40)
    d.location, d.rotation_euler = (x, y, 1.42), (0, -math.pi / 2, k * 1.3)
    part(f"drum{k}", d)
    part(f"drum{k}", cyl(f"drum_cap{k}", 0.05, 0.02, (x + 0.12, y, 2.275), "chrome", verts=10, bev=0))
part("toolbox", box("toolbox", (0.9, 0.5, 0.45), (0.3, bed_y - 0.65, 1.65), "black", bev=0.04))
part("toolbox", box("toolbox_lid", (0.92, 0.52, 0.04), (0.3, bed_y - 0.65, 1.88), "alloy", bev=0.01))
for y in (bed_y + 0.6, bed_y + 0.0):
    body.append(box(f"strap{y}", (1.6, 0.05, 0.02), (0, y, 2.3), "black", bev=0))

# Rear: a bumper bar with lamps, a plate, the stop-light bar.
part("tailgate", box("tailgate", (1.88, 0.05, 0.4), (0, bed_y - 1.06, 1.58), "paint", bev=0.01))
for x in (-1.0, -0.6, 0.0, 0.6, 1.0):
    part("tailgate", box(f"gate_rib{x}", (0.06, 0.03, 0.36), (x, bed_y - 1.03, 1.58), "paint", bev=0.008))
part("tailgate", text("tailgate_name", "DUNE HAULER", (0, bed_y - 1.088, 1.6), 0.18, (0, -1, 0), role="white", width=1.6))
part("rear_bumper", bumper("rear_bumper", [(-1.12, bed_y - 1.0, 1.05), (-1.05, bed_y - 1.14, 1.05), (0, bed_y - 1.16, 1.05), (1.05, bed_y - 1.14, 1.05), (1.12, bed_y - 1.0, 1.05)], 0.2, 0.1))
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
