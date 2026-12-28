"""SANDSTORM: a gravel-rally hatchback. A low, wide body on black flared arches and white
five-spoke wheels, a four-lamp pod on the bonnet, a tall rear wing, mud flaps, a caged cabin
with the driver in view, a side-exit exhaust and a roof scoop. Rally livery with an accent
sweep, door roundels and a screen banner. Number 23.

    blender -b -P tools/blender/build_rally.py -- models/vehicles/rally.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa
from people import loft, on_surface

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/rally.glb"
reset()

R = 0.36                 # tyre radius
FY, RY = 1.3, -1.22      # axles
TX = 0.8                 # half track
NUM = "23"
body = []


def arch(axle, rf=0.535):
    """Stations round a wheel arch: the body's underside follows a circle over the tyre."""
    return [(axle + rf * math.sin(math.radians(a)), R + rf * math.cos(math.radians(a))) for a in (-78, -50, -22, 0, 22, 50, 78)]


# Body: one shell from tail to nose; its underside rises over the wheels (the arch cut-outs).
W = 0.86      # half-width at the sills
WAIST = 1.0   # belt line
under = [(-2.02, 0.42), (-1.81, 0.33)] + arch(RY) + [(-0.66, 0.3), (0.75, 0.3)] + arch(FY) + [(1.85, 0.34), (2.06, 0.42)]


def top_at(y):
    if y > 0.8:   # bonnet, falling to the nose
        return WAIST - (y - 0.8) * 0.13 - max(0.0, y - 1.85) * 0.5
    if y < -1.75:
        return WAIST - 0.04
    return WAIST


def width_at(y):
    w = W
    if y > 1.75:
        w -= (y - 1.75) * 0.35
    if y < -1.8:
        w -= (-1.8 - y) * 0.3
    return w


def side_at(y, z):
    """The flank: tucked in at the sill, fullest at the bumper line, a crease under the windows,
    and boxed out over the wheels."""
    sec = ((0.28, -0.055), (0.42, -0.02), (0.58, 0.0), (0.74, -0.004), (0.88, -0.02), (0.93, -0.045), (1.02, -0.085))
    d = sec[-1][1]
    for (z0, d0), (z1, d1) in zip(sec, sec[1:]):
        if z <= z1:
            d = d0 + (d1 - d0) * max(0.0, (z - z0) / (z1 - z0))
            break
    box_out = max(math.exp(-((y - a) / 0.4) ** 4) for a in (FY, RY)) * 0.055 * min(1.0, max(0.0, (0.98 - z) / 0.12))
    return width_at(y) + d + box_out


sides = {}
for s in (-1, 1):
    sides[s] = flank(f"side{s}", s, under, top_at, side_at)
    body.append(sides[s])
# Bonnet with a raised middle, the panel under the screen, the rear deck, nose and tail.
def lid(name, ys, zf, role="paint", bulge=0.0, hw=None):
    return sheet(name, [[(x * (side_at(y, top_at(y)) if hw is None else hw), y, zf(y) + bulge * math.exp(-(x / 0.42) ** 4) + 0.02 * (1 - x * x)) for x in (-1, -0.75, -0.5, -0.36, 0, 0.36, 0.5, 0.75, 1)] for y in ys], role, t=0.01, nu=4, nv=3)
body.append(lid("bonnet", (0.78, 1.1, 1.5, 1.85, 2.04), lambda y: top_at(y), bulge=0.028))
body.append(lid("tail_deck", (-2.0, -1.85, -1.62), top_at))
for name, y0, k in (("nose", 2.05, 1), ("tail", -2.01, -1)):
    zt = top_at(y0) + 0.012
    body.append(sheet(name, [[(x * (width_at(y0) - 0.04), y0 + k * (d - 0.09 * abs(x) ** 5), z) for x in (-1, -0.85, -0.5, 0, 0.5, 0.85, 1)] for z, d in ((zt, -0.02), (zt - 0.05, 0.02), (0.72, 0.035), (0.52, 0.02))], "paint", t=0.012, nu=4, nv=3))
body.append(seam("bonnet_line_f", [(x * 0.74, 2.02 - 0.03 * abs(x) ** 3, top_at(2.0) + 0.022 * (1 - x * x) + 0.004) for x in (-1, -0.5, 0, 0.5, 1)], 0.005))
for s in (-1, 1):
    body.append(seam(f"bonnet_line{s}", [(s * 0.76, y, top_at(y) + 0.008) for y in (0.84, 1.2, 1.6, 2.0)], 0.005))
# Wheel wells, the cabin floor and tub, boxes under the bonnet and boot.
for name, y0, y1, zt, hw in (("core_f", 0.76, 1.98, 0.86, 0.48), ("core_r", -1.95, -1.34, 0.9, 0.62)):
    body.append(Shell(name, [(y0, hw, hw, 0.26, zt, 0.05, 0.05), (y1, hw, hw, 0.26, zt, 0.05, 0.05)], "plastic").obj)
body.append(Shell("tub", [(-1.36, 0.62, 0.62, 0.26, 0.5, 0.05, 0.05), (0.8, 0.62, 0.62, 0.26, 0.5, 0.05, 0.05)], "plastic").obj)
for s in (-1, 1):
    body.append(box(f"door_card{s}", (0.05, 1.4, 0.62), (s * 0.76, 0.08, 0.64), "black", bev=0.02))
body.append(skin("dash", [oval(y, zb, zt, 0.74, 0.7, 5) for y, zb, zt in ((0.8, 0.8, 0.98), (0.6, 0.76, 1.03), (0.48, 0.78, 1.0), (0.44, 0.84, 0.96))], "black"))
body.append(box("binnacle", (0.3, 0.1, 0.1), (-0.36, 0.44, 1.02), "black", bev=0.025))
body.append(box("gear_tower", (0.1, 0.12, 0.5), (-0.02, 0.1, 0.62), "black", bev=0.02))
body.append(tube("shifter", (-0.02, 0.1, 0.86), (-0.04, 0.08, 1.04), 0.01, "alloy"))
body.append(ball("shift_knob", 0.024, (-0.04, 0.08, 1.05), "black"))
body.append(orient(cyl("bottle", 0.07, 0.4, (0, 0, 0), "accent", verts=20, bev=0.02), (0.3, -0.75, 0.6), (1, 0, 0)))

# Glass house, a painted roof and pillars over it.
house = Shell("house", [
    (-1.7, 0.72, 0.64, WAIST - 0.03, WAIST + 0.02, 0.03, 0.03),
    (-1.34, 0.74, 0.58, WAIST - 0.03, 1.46, 0.03, 0.08),
    (-0.9, 0.75, 0.58, WAIST - 0.03, 1.555, 0.03, 0.1),
    (0.2, 0.75, 0.58, WAIST - 0.03, 1.565, 0.03, 0.1),
    (0.86, 0.75, 0.67, WAIST - 0.05, WAIST + 0.02, 0.03, 0.03),
], "glass", smooth=28)
body.append(house.obj)
roof = sheet("roof", [[(x * w, y, z + 0.022 * (1 - x * x) - (0.035 if abs(x) == 1 else 0)) for x in (-1, -0.93, -0.5, 0, 0.5, 0.93, 1)] for y, w, z in ((-1.12, 0.61, 1.53), (-1.0, 0.625, 1.565), (-0.4, 0.635, 1.585), (0.14, 0.625, 1.575), (0.26, 0.605, 1.545))], "paint", t=0.03)
body.append(roof)
for s in (-1, 1):
    body.append(pillar(f"a_pillar{s}", [(s * 0.755, 0.86, WAIST - 0.01), (s * 0.69, 0.55, 1.28), (s * 0.6, 0.2, 1.565)], 0.075, 0.035, "paint"))
    body.append(pillar(f"b_pillar{s}", [(s * 0.765, -0.42, WAIST - 0.03), (s * 0.7, -0.42, 1.28), (s * 0.605, -0.42, 1.56)], 0.1, 0.03, "black"))
    body.append(pillar(f"c_pillar{s}", [(s * 0.74, -1.56, WAIST - 0.02), (s * 0.69, -1.32, 1.28), (s * 0.59, -1.06, 1.55)], 0.17, 0.035, "paint"))
    body.append(seam(f"belt{s}", [(s * (side_at(y, 1.0) + 0.001), y, 1.0) for y in (0.8, 0.3, -0.3, -0.9, -1.55)], 0.011))
    # Door and rear-quarter shut lines follow the flank; hinges and a pull handle.
    for k, y in enumerate((0.76, -0.44)):
        body.append(seam(f"door_seam{s}{k}", [(s * (side_at(y, z) + 0.001), y, z) for z in (0.34, 0.45, 0.58, 0.74, 0.88, 0.93, 0.99)], 0.0045))
    body.append(seam(f"door_sill{s}", [(s * (side_at(y, 0.36) + 0.001), y, 0.36) for y in (0.76, 0.2, -0.44)], 0.0045))
    body.append(plate(f"handle_cup{s}", 0.13, 0.045, (s * (side_at(-0.3, 0.85) + 0.001), -0.3, 0.85), (s, 0, 0), role="dark", r=0.015, t=0.004))
    body.append(box(f"handle{s}", (0.014, 0.1, 0.016), (s * (side_at(-0.3, 0.86) + 0.006), -0.3, 0.86), "black", bev=0.005))
    side = "l" if s < 0 else "r"
    part(f"mirror_{side}", skin(f"mirror{s}", [oval(y, 1.08 - h, 1.08 + h, w, w, 3, x=s * 0.93) for y, h, w in ((0.6, 0.05, 0.075), (0.68, 0.052, 0.078), (0.74, 0.035, 0.05), (0.76, 0.015, 0.02))], "paint"))
    part(f"mirror_{side}", plate(f"mirror_glass{s}", 0.13, 0.085, (s * 0.93, 0.598, 1.08), (0, -1, 0), role="chrome", r=0.02, t=0.004))
    part(f"mirror_{side}", tube(f"mirror_arm{s}", (s * 0.76, 0.72, 1.02), (s * 0.88, 0.69, 1.07), 0.014, "black"))
body.append(sheet("screen_banner", [[(x, y, z) for x in (-0.6, 0, 0.6)] for y, z in ((0.235, 1.565), (0.34, 1.475))], "black", t=0.002, nu=2))
body.append(text("screen_text", "BRUSVERK", (0, 0.29, 1.524), 0.075, (0, 0.65, 0.76), role="white", width=0.7, spacing=1.15))
for x in (-0.42, 0.18):   # wipers
    body.append(bent_tube(f"wiper{x}", [(x, 0.9, 1.0), (x + 0.03, 0.78, 1.075), (x + 0.42, 0.68, 1.165)], 0.006, "black"))
part("roof_scoop", skin("roof_scoop", [oval(y, 1.58, zt, w, w * 0.85, 4) for y, zt, w in ((0.17, 1.68, 0.17), (0.12, 1.69, 0.18), (-0.1, 1.67, 0.17), (-0.3, 1.6, 0.13))], "black"))
part("roof_scoop", plate("scoop_mouth", 0.27, 0.065, (0, 0.172, 1.635), (0, 1, 0), role="dark", r=0.02, t=0.004))
part("aerial", hose("aerial", [(0.3, -0.85, 1.58), (0.32, -0.95, 1.8), (0.34, -1.1, 2.02)], 0.004))
body.append(on_surface(text("roof_num", NUM, (0, -0.6, 1.8), 0.34, (0, 0, 1), (0, 1, 0), "black"), roof, 0.003))

# Inside: cage, bucket seat, the driver in view.
for s in (-1, 1):
    body.append(bent_tube(f"cage{s}", [(s * 0.62, 0.6, 0.95), (s * 0.55, 0.15, 1.48), (s * 0.55, -0.75, 1.5), (s * 0.62, -1.1, 0.95)], 0.03, "gunmetal"))
body.append(tube("cage_x", (-0.55, -0.75, 1.5), (0.55, -0.75, 1.5), 0.03, "gunmetal"))
for x in (-0.36, 0.36):
    body.append(sheet(f"seat{x}", [[(x + sx * w, y + 0.1 * abs(sx) ** 2, z) for sx in (-1, -0.7, 0, 0.7, 1)] for y, z, w in ((-0.68, 1.4, 0.13), (-0.66, 1.26, 0.17), (-0.61, 1.1, 0.23), (-0.55, 0.85, 0.21), (-0.45, 0.68, 0.23), (-0.1, 0.72, 0.21))], "black", t=0.03, nu=4))
body.append(orient(cyl("steering", 0.15, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.36, 0.18, 1.08), (0, 1, 0.6)))
body += driver("driver", (-0.36, -0.4, 0.72), (-0.36, 0.16, 1.08), suit="accent", helmet="white", arm_role="accent")

# Livery: an accent sweep along the sills rising over the rear arch, door roundels, sponsors.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    sk = sides[s]
    lo = lambda y: 0.36 + 0.42 * (1 / (1 + math.exp((y + 0.15) * 7)))
    body.append(band(f"sweep{s}", s, (-0.72, 0.74), lo, lambda y: lo(y) + 0.11 + 0.03 * (0.74 - y), side_at, target=sk))
    body.append(band(f"sweep_r{s}", s, (-1.98, -0.72), lambda y: 0.865 - 0.01 * (y + 1.3), lambda y: 0.915, side_at, target=sk))
    body.append(band(f"sweep_pin{s}", s, (-0.72, 0.74), lambda y: lo(y) + 0.13 + 0.03 * (0.74 - y), lambda y: lo(y) + 0.145 + 0.03 * (0.74 - y), side_at, "black", target=sk))
    far = s * 1.1
    body.append(on_surface(disc(f"roundel_ring{s}", 0.205, (far, 0.2, 0.68), (s, 0, 0), "black", t=0.001, verts=40), sk, 0.003))
    body.append(on_surface(disc(f"roundel{s}", 0.19, (far, 0.2, 0.68), (s, 0, 0), "white", t=0.001, verts=40), sk, 0.0045))
    body.append(on_surface(text(f"door_num{s}", NUM, (far, 0.2, 0.68), 0.25, (s, 0, 0), role="black"), sk, 0.0065))
    body.append(on_surface(text(f"rear_brand{s}", "MESA FUEL", (far, -0.6, 0.62), 0.075, (s, 0, 0), role="black", width=0.3), sk, 0.003))
    body.append(on_surface(text(f"front_brand{s}", "RIDGEBACK", (far, 1.3, 0.9), 0.07, (s, 0, 0), role="black", width=0.38), sk, 0.003))

# Black flared arches with an accent lip, and mud flaps.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    tag = f"{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}"
    part(f"flare_{tag}", arch_fender(f"flare{tag}", sx, 0.86, 0.965, sy, R, 0.533, -80, 80, "plastic", drop=0.02, t=0.012, crown=0.012, sweep=0.0))
    part(f"flare_{tag}", bolts(f"flare_bolts{tag}", [(sx * 0.93, sy + 0.555 * math.sin(math.radians(a)), R + 0.555 * math.cos(math.radians(a))) for a in (-60, -36, -12, 12, 36, 60)], (sx, 0, 0.3), r=0.009, role="alloy"))
    flap_y = sy - R - 0.14
    part(f"mudflap_{tag}", box(f"flap{tag}", (0.26, 0.02, 0.3), (sx * TX, flap_y, 0.3), "black", bev=0))
    part(f"mudflap_{tag}", text(f"flap_text{tag}", "BRUSVERK", (sx * TX, flap_y - 0.012, 0.36), 0.05, (0, -1, 0), role="white", width=0.22))

# Front: bumper with a skid plate and tow hook, grille, headlamps, the bonnet light pod.
part("front_bumper", bumper("bumper_f", [(-0.86, 1.8, 0.45), (-0.84, 2.04, 0.45), (-0.6, 2.15, 0.45), (0, 2.18, 0.45), (0.6, 2.15, 0.45), (0.84, 2.04, 0.45), (0.86, 1.8, 0.45)], 0.24, 0.12))
part("front_bumper", box("air_dam", (0.72, 0.03, 0.09), (0, 2.235, 0.43), "dark", bev=0.012))
for k in range(4):
    part("front_bumper", box(f"dam_slat{k}", (0.72, 0.012, 0.006), (0, 2.25, 0.4 + k * 0.02), "black", bev=0))
part("front_bumper", box("skid_f", (1.2, 0.5, 0.03), (0, 1.9, 0.27), "alloy", rot=(math.radians(14), 0, 0), bev=0.01))
part("front_bumper", tube("tow_f", (0.45, 2.16, 0.36), (0.45, 2.3, 0.36), 0.018, "accent"))
body.append(box("grille", (0.8, 0.04, 0.14), (0, 2.085, 0.72), "black", bev=0.012))
body.append(text("grille_badge", "SANDSTORM", (0, 2.108, 0.72), 0.06, (0, 1, 0), role="alloy", width=0.36))
for s in (-1, 1):
    body += lamp(f"headlamp{s}", (s * 0.58, 2.1, 0.73), (0, 1, 0.1), square=(0.26, 0.11), depth=0.06, bezel="black")
    body += lamp(f"fog{s}", (s * 0.55, 2.225, 0.45), (0, 1, 0), r=0.05, depth=0.05)
part("light_pod", skin("pod", [oval(y, 1.13 - h, 1.13 + h, w, w, 6) for y, h, w in ((1.62, 0.05, 0.5), (1.68, 0.09, 0.57), (1.78, 0.11, 0.6), (1.825, 0.1, 0.59))], "black"))
for k in range(4):
    for o in lamp(f"pod_lamp{k}", (-0.45 + k * 0.3, 1.83, 1.13), (0, 1, 0), r=0.08, depth=0.05, housing="black"):
        part("light_pod", o)
for s in (-1, 1):
    body.append(cyl(f"pin{s}", 0.025, 0.04, (s * 0.55, 1.62, 0.95), "chrome", verts=8))
    body.append(tube(f"pod_strut{s}", (s * 0.5, 1.66, 0.93), (s * 0.5, 1.72, 1.06), 0.02, "black"))
# Bonnet vents and a stripe.
stripe_at = lambda y, x: top_at(y) + 0.028 * math.exp(-(x / 0.55 / 0.42) ** 4) + 0.02
body.append(sheet("bonnet_stripe", [[(x, y, stripe_at(y, x) + 0.004) for x in (-0.13, 0, 0.13)] for y in (0.82, 1.1, 1.5, 1.85, 2.0)], "accent", t=0.001))
for s in (-1, 1):
    body.append(box(f"vent{s}", (0.22, 0.32, 0.02), (s * 0.42, 1.2, top_at(1.2) + 0.022), "black", rot=(math.radians(-7), 0, 0), bev=0.005))

# Rear: the wing on tall struts, bumper, lamps, an exhaust out the side.
part("wing", wing("wing", (-0.84, -0.4, 0.4, 0.84), -1.7, 1.52, 0.34, 0.045, "black", tilt=math.radians(-9)))
part("wing", wing("wing_flap", (-0.84, 0, 0.84), -1.9, 1.6, 0.12, 0.018, "accent", tilt=math.radians(-28)))
part("wing", text("wing_text", "BRUSVERK", (0, -1.7, 1.561), 0.15, (0, -0.14, 0.99), (0, 1, 0), role="white", width=1.1))
for s in (-1, 1):
    part("wing", sheet(f"endplate{s}", [[(s * 0.85, y0, 1.4), (s * 0.85, y1, 1.52), (s * 0.85, y2, 1.66)] for y0, y1, y2 in ((-1.55, -1.5, -1.62), (-1.7, -1.7, -1.75), (-1.86, -1.92, -1.96), (-1.93, -2.0, -2.0))], "black", t=0.008))
    part("wing", pillar(f"strut{s}", [(s * 0.44, -1.82, 1.0), (s * 0.45, -1.78, 1.25), (s * 0.46, -1.74, 1.52)], 0.13, 0.018, "black"))
    body += lamp(f"taillamp{s}", (s * 0.56, -2.055, 0.84), (0, -1, 0), square=(0.24, 0.09), depth=0.03, lens="taillamp", bezel="black")
part("rear_bumper", bumper("bumper_r", [(-0.87, -1.78, 0.45), (-0.85, -1.98, 0.45), (-0.6, -2.08, 0.45), (0, -2.1, 0.45), (0.6, -2.08, 0.45), (0.85, -1.98, 0.45), (0.87, -1.78, 0.45)], 0.24, 0.11))
part("rear_bumper", tube("tow_r", (-0.45, -2.1, 0.36), (-0.45, -2.2, 0.36), 0.018, "accent"))
body.append(plate("rear_plate", 0.42, 0.11, (0, -2.05, 0.72), (0, -1, 0), role="white", r=0.01))
body.append(text("rear_plate_text", "SNDSTRM", (0, -2.058, 0.72), 0.075, (0, -1, 0), role="black", width=0.36))
body.append(bent_tube("exhaust", [(0.2, 0.9, 0.3), (0.6, 0.2, 0.27), (0.84, -0.27, 0.29)], 0.035, "gunmetal"))
body.append(orient(cyl("exhaust_tip", 0.07, 0.16, (0, 0, 0), "chrome", verts=14), (0.9, -0.33, 0.295), (0.8, -0.6, 0.05)))

# Struts behind the wheels, coloured springs showing through the arches.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    body += coilover(f"strut{sx}{sy}", (sx * 0.53, sy, 0.98), (sx * 0.545, sy, 0.42), r=0.055, turns=6)

join("body", body)
join_parts()
for name, sx, sy in (("wheel_fl", -1, FY), ("wheel_fr", 1, FY), ("wheel_rl", -1, RY), ("wheel_rr", 1, RY)):
    tyre_wheel(name, (sx * TX, sy, R), R, 0.26, tread="block", lugs=26, rim_role="white", spokes=5, beadlock=None, rim_ratio=0.62, hub_role="gunmetal")
exhaust("fx_exhaust", (0.965, -0.379, 0.299), (0.8, -0.6, 0.05), 0.062)
export(os.path.abspath(out))
