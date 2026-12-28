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
from people import loft, on_surface

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/plugger.glb"
reset()

R = 0.82                 # tyre radius
FY, RY = 1.65, -1.55     # axles
TX = 1.22                # half track
FLOOR = 1.45             # underside of the body
BELT = FLOOR + 0.62      # belt line / bonnet height
NUM = "88"
body = []


def arch(axle, rf=1.05, angs=(-52, -26, 0, 26, 52)):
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
        body.append(box(f"portal{s}{sy}", (0.12, 0.2, 0.5), (s * (TX - 0.44), sy, R + 0.12), "gunmetal", bev=0.04))
        for dy in (0.2, -0.2):
            body += coilover(f"coil{s}{sy}{dy}", (s * 0.58, sy + dy, FLOOR + 0.05), (s * 0.6, sy + dy * 0.8, R + 0.18), r=0.11, turns=7)
        body.append(tube(f"link{s}{sy}", (s * 0.5, sy + (0.9 if sy > 0 else -0.9), FLOOR - 0.2), (s * 0.5, sy, R + 0.05), 0.05, "gunmetal"))
body.append(tube("driveshaft", (0.1, FY - 0.3, R + 0.1), (0.1, RY + 0.3, R + 0.15), 0.06, "alloy"))

# Cab and bonnet: one shell, its underside rising over the front tyres.
under = [(-0.26, FLOOR - 0.05), (0.62, FLOOR - 0.05)] + arch(FY) + [(2.5, FLOOR - 0.02), (2.78, FLOOR + 0.02)]


def top_at(y):
    return BELT if y < 1.3 else BELT - (y - 1.3) * 0.06


SEC = ((0.0, -0.05), (0.08, -0.01), (0.2, 0.0), (0.34, 0.0), (0.42, 0.016), (0.47, 0.014), (0.54, -0.02), (0.62, -0.06))


def side_at(y, z):
    """The flank: rolled under at the sill, a pressed ridge along the shoulder, tucked in at the glass."""
    return 1.0 - max(0.0, y - 2.3) * 0.12 + section(SEC, z - FLOOR)


sides = {}
for s in (-1, 1):
    sides[s] = flank(f"side{s}", s, under, top_at, side_at)
    body.append(sides[s])
body.append(sheet("bonnet", [[(x * side_at(y, 9), y, top_at(y) + 0.03 * (1 - x ** 4) + 0.03 * math.exp(-(x / 0.35) ** 6)) for x in (-1, -0.9, -0.6, -0.4, -0.28, 0, 0.28, 0.4, 0.6, 0.9, 1)] for y in (1.26, 1.7, 2.2, 2.6, 2.79)], "paint", t=0.012, nu=4, nv=3))
body.append(sheet("nose", [[(x * (side_at(2.78, z) - 0.01), 2.78 + d - 0.05 * abs(x) ** 6, z) for x in (-1, -0.8, 0, 0.8, 1)] for z, d in ((BELT - 0.07, 0.0), (BELT - 0.14, 0.02), (FLOOR + 0.2, 0.02), (FLOOR + 0.02, 0.0))], "paint", t=0.012))
for s in (-1, 1):
    body.append(seam(f"bonnet_line{s}", [(s * (side_at(y, 9) - 0.03), y, top_at(y) + 0.008) for y in (1.3, 1.8, 2.3, 2.76)], 0.007))
# The wells, the cab's floor and lining, seat bench and dash.
body.append(Shell("core_f", [(1.12, 0.66, 0.66, FLOOR - 0.03, BELT - 0.08, 0.04, 0.04), (2.7, 0.66, 0.66, FLOOR - 0.02, BELT - 0.14, 0.04, 0.04)], "plastic").obj)
body.append(Shell("tub", [(-0.24, 0.85, 0.85, FLOOR - 0.04, FLOOR + 0.06, 0.02, 0.02), (0.96, 0.85, 0.85, FLOOR - 0.04, FLOOR + 0.06, 0.02, 0.02)], "plastic").obj)
for s in (-1, 1):
    body.append(box(f"door_card{s}", (0.05, 1.12, 0.56), (s * 0.9, 0.31, FLOOR + 0.32), "black", bev=0.02))
body.append(box("bench", (1.5, 0.5, 0.2), (0, 0.22, FLOOR + 0.24), "leather", bev=0.06))
body.append(box("bench_back", (1.5, 0.16, 0.56), (0, -0.06, FLOOR + 0.56), "leather", rot=(math.radians(-12), 0, 0), bev=0.06))
body.append(skin("dash", [oval(y, zb, zt, 0.88, 0.86, 5) for y, zb, zt in ((1.24, BELT - 0.25, BELT - 0.01), (1.08, BELT - 0.27, BELT + 0.02), (0.98, BELT - 0.22, BELT - 0.02))], "black"))
house = Shell("house", [
    (-0.24, 0.98, 0.86, BELT - 0.04, FLOOR + 1.16, 0.03, 0.08),
    (0.8, 0.98, 0.88, BELT - 0.04, FLOOR + 1.16, 0.03, 0.08),
    (1.3, 0.98, 0.92, BELT - 0.06, BELT + 0.03, 0.03, 0.03),
], "glass")
body.append(house.obj)
roof = sheet("roof", [[(x * w, y, z + 0.035 * (1 - x * x) - (0.06 if abs(x) == 1 else 0)) for x in (-1, -0.94, -0.5, 0, 0.5, 0.94, 1)] for y, w, z in ((-0.3, 0.88, FLOOR + 1.15), (-0.22, 0.905, FLOOR + 1.18), (0.3, 0.91, FLOOR + 1.19), (0.82, 0.905, FLOOR + 1.175), (0.93, 0.88, FLOOR + 1.13))], "white", t=0.03)
body.append(roof)
body.append(box("back_wall", (1.9, 0.06, 0.58), (0, -0.27, BELT + 0.28), "white", bev=0.02))
body.append(box("back_glass", (1.0, 0.02, 0.3), (0, -0.305, BELT + 0.34), "glass", bev=0.01))
for s in (-1, 1):
    body.append(pillar(f"a_pillar{s}", [(s * 0.955, 1.3, BELT - 0.02), (s * 0.925, 1.08, FLOOR + 0.92), (s * 0.88, 0.84, FLOOR + 1.16)], 0.09, 0.05, "white"))
    body.append(pillar(f"b_pillar{s}", [(s * 0.965, 0.86, BELT - 0.01), (s * 0.93, 0.84, FLOOR + 0.9), (s * 0.885, 0.78, FLOOR + 1.14)], 0.035, 0.03, "black"))
    body.append(pillar(f"c_pillar{s}", [(s * 0.955, -0.16, BELT - 0.02), (s * 0.93, -0.16, FLOOR + 0.9), (s * 0.885, -0.16, FLOOR + 1.15)], 0.22, 0.05, "white"))
    xs = s * 1.0
    sk = sides[s]
    for k, y in enumerate((0.92, 0.0)):
        body.append(seam(f"door_line{s}{k}", [(s * (side_at(y, z) + 0.001), y, z) for z in (FLOOR + d for d in (0.02, 0.08, 0.2, 0.34, 0.42, 0.47, 0.54, 0.61))], 0.006))
        if k == 0:
            body += [box(f"hinge{s}{z}", (0.02, 0.05, 0.07), (s * 1.0, y + 0.02, FLOOR + z), "gunmetal", bev=0.006) for z in (0.14, 0.4)]
    body.append(seam(f"belt{s}", [(s * (side_at(y, 9) + 0.004), y, BELT) for y in (1.28, 0.8, 0.3, -0.25)], 0.013))
    body.append(plate(f"handle_cup{s}", 0.18, 0.06, (s * 1.012, 0.14, BELT - 0.26), (s, 0, 0), role="dark", r=0.02, t=0.004))
    body.append(box(f"handle{s}", (0.02, 0.15, 0.025), (s * 1.024, 0.14, BELT - 0.255), "chrome", bev=0.008))
    # Livery: twin stripes along the shoulder, the door number, a sponsor on the wing.
    for k, (z0, z1) in enumerate(((0.43, 0.485), (0.4, 0.417))):
        body.append(band(f"band{s}{k}", s, (-0.24, 2.76), lambda y: FLOOR + z0, lambda y: FLOOR + z1, side_at, "accent" if k == 0 else "white", target=sk))
    far = s * 1.3
    body.append(on_surface(disc(f"door_disc{s}", 0.2, (far, 0.56, FLOOR + 0.27), (s, 0, 0), "white", t=0.001, verts=40), sk, 0.004))
    body.append(on_surface(text(f"door_num{s}", NUM, (far, 0.56, FLOOR + 0.27), 0.25, (s, 0, 0), role="black"), sk, 0.006))
    body.append(text(f"wing_brand{s}", "BRUSVERK", (s * 1.004, 2.63, BELT - 0.42), 0.07, (s, 0, 0), role="white", width=0.22))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror{s}", (0.06, 0.16, 0.24), (s * 1.2, 1.15, BELT + 0.28), "chrome", bev=0.02))
    part(f"mirror_{'l' if s < 0 else 'r'}", tube(f"mirror_arm{s}", (s * 1.0, 1.15, BELT + 0.15), (s * 1.18, 1.15, BELT + 0.25), 0.02, "chrome"))
body.append(on_surface(text("roof_num", NUM, (0, 0.28, FLOOR + 1.5), 0.46, (0, 0, 1), (0, 1, 0), "black"), roof, 0.003))
body.append(sheet("screen_banner", [[(x, y, z) for x in (-0.86, 0, 0.86)] for y, z in ((0.84, FLOOR + 1.155), (0.95, FLOOR + 1.04))], "black", t=0.002, nu=2))
body.append(text("screen_text", "MUDHOG", (0, 0.902, FLOOR + 1.105), 0.08, (0, 0.72, 0.69), role="white", width=0.8, spacing=1.2))
body.append(orient(cyl("steering", 0.19, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.45, 0.95, BELT + 0.12), (0, 1, 0.6)))
body += driver("driver", (-0.45, 0.35, FLOOR + 0.3), (-0.45, 0.93, BELT + 0.12), suit="accent", helmet="white", arm_role="accent")
for x in (-0.55, 0.15):   # wipers
    body.append(bent_tube(f"wiper{x}", [(x, 1.33, BELT + 0.02), (x + 0.04, 1.26, BELT + 0.1), (x + 0.5, 1.18, BELT + 0.17)], 0.008, "black"))
part("hoodscoop", skin("hood_scoop", [oval(y, zb, zt, w, w * 0.88, 4) for y, zb, zt, w in ((2.3, top_at(2.3), top_at(2.0) + 0.17, 0.25), (2.22, top_at(2.2), top_at(2.0) + 0.185, 0.27), (1.9, top_at(1.9), top_at(2.0) + 0.17, 0.26), (1.55, top_at(1.6), top_at(1.6) + 0.07, 0.2))], "black"))
part("hoodscoop", plate("scoop_mouth", 0.4, 0.09, (0, 2.303, top_at(2.0) + 0.105), (0, 1, 0), role="dark", r=0.02, t=0.004))
part("hoodscoop", bolts("bonnet_pins", [(s * 0.6, 2.62, top_at(2.62) + 0.035) for s in (-1, 1)], (0, 0, 1), r=0.022, depth=0.03))

# Front: chrome-framed grille, round lamps, the winch bumper.
gy = 2.79
body.append(box("grille_frame", (1.7, 0.07, 0.4), (0, gy, FLOOR + 0.3), "chrome", bev=0.03))
body.append(box("grille", (1.58, 0.06, 0.3), (0, gy + 0.02, FLOOR + 0.3), "black", bev=0.01))
for k in range(5):
    body.append(box(f"grille_bar{k}", (1.56, 0.02, 0.012), (0, gy + 0.05, FLOOR + 0.19 + k * 0.055), "chrome", bev=0))
body.append(text("grille_badge", "MUDHOG", (0, gy + 0.075, FLOOR + 0.3), 0.1, (0, 1, 0), role="accent", width=0.5))
for s in (-1, 1):
    body += lamp(f"headlamp{s}", (s * 0.62, gy + 0.06, FLOOR + 0.3), (0, 1, 0), r=0.12, depth=0.06)
    body += lamp(f"turn{s}", (s * 0.88, gy + 0.03, FLOOR + 0.3), (0, 1, 0), square=(0.08, 0.12), depth=0.04, lens="amber", bezel="chrome")
by = gy + 0.22
part("winch_bumper", bumper("bumper_f", [(-1.14, by - 0.3, FLOOR - 0.05), (-1.1, by - 0.04, FLOOR - 0.05), (-0.8, by + 0.05, FLOOR - 0.05), (0, by + 0.05, FLOOR - 0.05), (0.8, by + 0.05, FLOOR - 0.05), (1.1, by - 0.04, FLOOR - 0.05), (1.14, by - 0.3, FLOOR - 0.05)], 0.26, 0.2))
part("winch_bumper", bent_tube("bull_hoop", [(-0.5, by + 0.05, FLOOR + 0.05), (-0.44, by + 0.1, FLOOR + 0.42), (0.44, by + 0.1, FLOOR + 0.42), (0.5, by + 0.05, FLOOR + 0.05)], 0.032, "black"))
part("winch_bumper", bolts("bumper_bolts", [(x, by + 0.155, FLOOR - 0.05 + z) for x in (-0.62, 0.62) for z in (-0.07, 0.07)], (0, 1, 0), r=0.02))
part("winch_bumper", box("fairlead", (0.5, 0.03, 0.09), (0, by + 0.16, FLOOR - 0.04), "alloy", bev=0.015))
part("winch_bumper", orient(cyl("winch", 0.13, 0.7, (0, 0, 0), "gunmetal", verts=16, bev=0.02), (0, by + 0.16, FLOOR + 0.18), (1, 0, 0)))
part("winch_bumper", orient(cyl("winch_rope", 0.1, 0.5, (0, 0, 0), "accent", verts=16, bev=0.01), (0, by + 0.16, FLOOR + 0.18), (1, 0, 0)))
part("winch_bumper", bent_tube("hook", [(0, by + 0.27, FLOOR + 0.1), (0, by + 0.38, FLOOR + 0.02), (0, by + 0.36, FLOOR - 0.08)], 0.03, "chrome"))
for s in (-1, 1):
    part("winch_bumper", bent_tube(f"tow{s}", [(s * 0.75, by + 0.12, FLOOR - 0.12), (s * 0.75, by + 0.26, FLOOR - 0.12), (s * 0.75, by + 0.26, FLOOR + 0.02)], 0.035, "accent"))
    for o in lamp(f"fog{s}", (s * 0.95, by + 0.16, FLOOR - 0.04), (0, 1, 0), r=0.07, depth=0.05):
        part("winch_bumper", o)

# Snorkel up the right A-pillar, the roof light bar and spots.
part("snorkel", hose("snorkel", [(0.94, 1.62, BELT - 0.14), (1.03, 1.5, BELT - 0.08), (1.05, 1.36, BELT + 0.06), (1.01, 1.14, FLOOR + 0.98), (0.985, 1.04, FLOOR + 1.36)], 0.05, "black", res=3))
part("snorkel", skin("snorkel_head", [oval(y, FLOOR + 1.33, FLOOR + zt, 0.075, 0.065, 3, x=0.985) for y, zt in ((0.94, 1.44), (0.99, 1.5), (1.12, 1.5), (1.16, 1.47))], "black"))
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
body.append(box("bed_floor", (1.74, 2.0, 0.08), (0, bed_y - 0.05, FLOOR + 0.12), "dark", bev=0.01))
body.append(box("bed_front", (2.0, 0.05, 0.56), (0, -0.32, FLOOR + 0.38), "paint", bev=0.01))
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    wall = flank(f"bedwall{s}", s, bed_under, lambda y: BELT - 0.01, side_at, t=0.03)
    part(f"bedwall_{side}", wall)
    for k, (z0, z1) in enumerate(((0.43, 0.485), (0.4, 0.417))):
        part(f"bedwall_{side}", band(f"bed_band{s}{k}", s, (-2.34, -0.34), lambda y: FLOOR + z0, lambda y: FLOOR + z1, side_at, "accent" if k == 0 else "white", target=wall))
    part(f"bedwall_{side}", box(f"bed_rail{s}", (0.1, 2.06, 0.03), (s * 0.95, bed_y - 0.03, BELT), "chrome", bev=0.01))
    part(f"stack_{side}", bent_tube(f"stack{s}", [(s * 0.6, bed_y + 0.8, FLOOR - 0.1), (s * 0.75, bed_y + 0.85, FLOOR + 0.3), (s * 0.75, bed_y + 0.85, FLOOR + 2.0), (s * 0.75, bed_y + 0.7, FLOOR + 2.12)], 0.07, "chrome", verts=20, res=4, smooth=True))
    part(f"stack_{side}", orient(cyl(f"stack_band{s}", 0.095, 0.08, (0, 0, 0), "black", verts=16, bev=0.01), (s * 0.75, bed_y + 0.85, FLOOR + 1.0), (0, 0, 1)))
    part(f"stack_{side}", box(f"heatshield{s}", (0.04, 0.2, 0.7), (s * 0.84, bed_y + 0.85, FLOOR + 1.35), "alloy", bev=0.01))
    body += lamp(f"taillamp{s}", (s * 0.8, -2.39, FLOOR + 0.38), (0, -1, 0), square=(0.14, 0.24), depth=0.04, lens="taillamp", bezel="chrome")
part("tailgate", box("tailgate", (1.88, 0.06, 0.56), (0, -2.35, FLOOR + 0.36), "paint", bev=0.015))
part("tailgate", text("tailgate_name", "MUDHOG", (0, -2.384, FLOOR + 0.38), 0.3, (0, -1, 0), role="white", bold=0.05, width=1.3))
part("tailgate", box("tailgate_band", (1.9, 0.02, 0.06), (0, -2.385, FLOOR + 0.16), "accent", bev=0.005))
part("rear_bumper", bumper("bumper_r", [(-0.76, -2.25, FLOOR - 0.08), (-0.73, -2.42, FLOOR - 0.08), (0, -2.46, FLOOR - 0.08), (0.73, -2.42, FLOOR - 0.08), (0.76, -2.25, FLOOR - 0.08)], 0.2, 0.14))
part("rear_bumper", box("hitch", (0.12, 0.2, 0.1), (0, -2.52, FLOOR - 0.12), "gunmetal", bev=0.02))
for s in (-1, 1):
    body.append(bent_tube(f"bedcage{s}", [(s * 0.95, bed_y - 0.95, FLOOR + 0.6), (s * 0.85, bed_y - 0.7, FLOOR + 1.35), (s * 0.85, bed_y + 0.85, FLOOR + 1.35), (s * 0.95, bed_y + 1.0, FLOOR + 0.6)], 0.036, "black", res=3))
body.append(tube("cage_x", (-0.85, bed_y + 0.85, FLOOR + 1.35), (0.85, bed_y + 0.85, FLOOR + 1.35), 0.036, "black", verts=14))
body.append(tube("cage_x2", (-0.85, bed_y - 0.7, FLOOR + 1.35), (0.85, bed_y - 0.7, FLOOR + 1.35), 0.036, "black", verts=14))
spare = tyre_wheel("spare", (0, 0, 0), 0.7, 0.5, tread="ag", lugs=14, rim="steel", rim_role="white", spokes=8, beadlock="black", outward=0, rim_ratio=0.55)
spare.rotation_euler = (0, math.radians(90), 0)
spare.location = (0, bed_y - 0.25, FLOOR + 0.5)
part("spare", spare)

# Black flares over the tyres, mud flaps behind them.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    tag = f"{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}"
    part(f"flare_{tag}", arch_fender(f"flare{tag}", sx, 0.95, 1.36, sy, R, 1.055, -60, 60, "plastic", drop=0.06, t=0.016, crown=0.03))
    part(f"flare_{tag}", bolts(f"flare_bolts{tag}", [(sx * 1.05, sy + 1.082 * math.sin(math.radians(a)), R + 1.082 * math.cos(math.radians(a))) for a in (-48, -32, -16, 0, 16, 32, 48)], (sx * 0.3, 0, 1), r=0.016, role="alloy"))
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
