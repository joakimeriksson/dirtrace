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

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/rally.glb"
reset()

R = 0.36                 # tyre radius
FY, RY = 1.3, -1.22      # axles
TX = 0.8                 # half track
NUM = "23"
body = []


def arch(axle, rf=0.47):
    """Stations round a wheel arch: the body's underside follows a circle over the tyre."""
    return [(axle + rf * math.sin(math.radians(a)), R + rf * math.cos(math.radians(a))) for a in (-78, -50, -22, 0, 22, 50, 78)]


# Body: one shell from tail to nose; its underside rises over the wheels (the arch cut-outs).
W = 0.86      # half-width at the sills
WAIST = 1.0   # belt line
under = [(-2.02, 0.42), (-1.8, 0.33)] + arch(RY) + [(-0.68, 0.3), (0.78, 0.3)] + arch(FY) + [(1.8, 0.34), (2.06, 0.42)]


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


stations = []
for y, zb in under:
    w = width_at(y)
    stations.append((y, w - 0.04, w - 0.03, zb, top_at(y), 0.06, 0.12))
shell = Shell("shell", stations, "paint")
body.append(shell.obj)
# Wheel-well liners and the floor: a narrower dark core so the arches don't show daylight.
body.append(Shell("core", [(-1.95, 0.6, 0.6, 0.26, 0.9, 0.05, 0.05), (2.0, 0.6, 0.6, 0.26, 0.86, 0.05, 0.05)], "plastic").obj)

# Glass house, a painted roof and pillars over it.
house = Shell("house", [
    (-1.66, 0.78, 0.66, WAIST - 0.06, WAIST + 0.02, 0.03, 0.04),
    (-1.32, 0.79, 0.6, WAIST - 0.06, 1.46, 0.03, 0.1),
    (-0.9, 0.8, 0.6, WAIST - 0.06, 1.56, 0.03, 0.12),
    (0.2, 0.8, 0.6, WAIST - 0.06, 1.57, 0.03, 0.12),
    (0.86, 0.8, 0.7, WAIST - 0.08, WAIST + 0.02, 0.03, 0.04),
], "glass")
body.append(house.obj)
roof = Shell("roof", [(-0.98, 0.6, 0.57, 1.5, 1.6, 0.03, 0.06), (0.22, 0.6, 0.57, 1.52, 1.6, 0.03, 0.06)], "paint")
body.append(roof.obj)
for s in (-1, 1):
    body.append(bent_tube(f"a_pillar{s}", [(s * 0.78, 0.84, WAIST), (s * 0.66, 0.4, 1.42), (s * 0.6, 0.2, 1.56)], 0.045, "paint", res=2))
    body.append(tube(f"b_pillar{s}", (s * 0.8, -0.38, WAIST - 0.02), (s * 0.61, -0.38, 1.56), 0.045, "black", verts=8))
    body.append(bent_tube(f"c_pillar{s}", [(s * 0.78, -1.6, WAIST), (s * 0.68, -1.3, 1.42), (s * 0.6, -0.98, 1.56)], 0.06, "paint", res=2))
    # Window frames and the door shut lines.
    body.append(seam(f"door_seam{s}", [(s * (W - 0.03), 0.74, 0.34), (s * (W - 0.03), 0.74, WAIST - 0.03)]))
    body.append(seam(f"door_seam_b{s}", [(s * (W - 0.03), -0.4, 0.34), (s * (W - 0.03), -0.4, WAIST - 0.03)]))
    body.append(seam(f"door_seam_c{s}", [(s * (W - 0.03), -0.6, 0.34), (s * (W - 0.03), -0.6, WAIST - 0.03)]))
    body.append(box(f"handle{s}", (0.02, 0.12, 0.03), (s * (W - 0.02), -0.25, 0.88), "black", bev=0.008))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror{s}", (0.08, 0.1, 0.09), (s * 0.95, 0.68, 1.08), "paint", bev=0.025))
    part(f"mirror_{'l' if s < 0 else 'r'}", box(f"mirror_glass{s}", (0.06, 0.012, 0.06), (s * 0.95, 0.625, 1.08), "glass", bev=0))
body.append(box("screen_banner", (1.18, 0.02, 0.1), (0, 0.33, 1.47), "black", rot=(math.radians(-62), 0, 0), bev=0.004))
body.append(text("screen_text", "BRUSVERK", (0, 0.344, 1.478), 0.075, (0, 0.88, 0.47), role="white", width=0.7, spacing=1.15))
part("roof_scoop", box("roof_scoop", (0.36, 0.5, 0.1), (0, 0.0, 1.64), "black", taper=(0.8, 0.7), bev=0.02))
part("roof_scoop", box("scoop_mouth", (0.28, 0.02, 0.05), (0, 0.25, 1.65), "dark", bev=0))
body.append(text("roof_num", NUM, (0, -0.45, 1.603), 0.36, (0, 0, 1), (0, 1, 0), "black", bold=0.05))

# Inside: cage, bucket seat, the driver in view.
for s in (-1, 1):
    body.append(bent_tube(f"cage{s}", [(s * 0.62, 0.6, 0.95), (s * 0.55, 0.15, 1.48), (s * 0.55, -0.75, 1.5), (s * 0.62, -1.1, 0.95)], 0.03, "gunmetal"))
body.append(tube("cage_x", (-0.55, -0.75, 1.5), (0.55, -0.75, 1.5), 0.03, "gunmetal"))
body.append(box("seat", (0.42, 0.1, 0.62), (-0.36, -0.6, 1.0), "black", rot=(math.radians(-10), 0, 0), bev=0.04))
body.append(orient(cyl("steering", 0.15, 0.03, (0, 0, 0), "black", verts=20, bev=0.01), (-0.36, 0.18, 1.08), (0, 1, 0.6)))
body += driver("driver", (-0.36, -0.4, 0.72), (-0.36, 0.16, 1.08), suit="accent", helmet="white", arm_role="accent")

# Livery: an accent sweep along the sills rising over the rear arch, door roundels, sponsors.
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    xs = s * (W - 0.035)
    body.append(Shell(f"sweep{s}", [(y, 0.012, 0.012, zb, zt, 0.004, 0.004) for (y, zb, zt) in
                                    ((-1.95, 0.88, 0.97), (-1.6, 0.86, 0.97), (-0.9, 0.5, 0.66), (0.6, 0.34, 0.46), (0.82, 0.36, 0.46))], "accent", x=xs, n=1).obj)
    body.append(disc(f"roundel_ring{s}", 0.215, (xs + s * 0.002, -0.06, 0.7), (s, 0, 0), "black", verts=28))
    body.append(disc(f"roundel{s}", 0.19, (xs + s * 0.006, -0.06, 0.7), (s, 0, 0), "white", verts=28))
    body.append(text(f"door_num{s}", NUM, (xs + s * 0.01, -0.06, 0.7), 0.22, (s, 0, 0), role="black", bold=0.05))
    body.append(text(f"door_brand{s}", "SANDSTORM", (xs + s * 0.006, -0.06, 0.43), 0.09, (s, 0, 0), role="black", width=0.6))
    body.append(text(f"rear_brand{s}", "MESA FUEL", (s * (W - 0.03), -1.25, 0.9), 0.08, (s, 0, 0), role="black", width=0.4))
    body.append(text(f"front_brand{s}", "RIDGEBACK", (s * (W - 0.035), 1.3, 0.92), 0.07, (s, 0, 0), role="black", width=0.38))

# Black flared arches with an accent lip, and mud flaps.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    tag = f"{'l' if sx < 0 else 'r'}{'f' if sy > 0 else 'r'}"
    flare = [(y, 0.06, 0.05, z - 0.01, z + 0.07, 0.01, 0.02) for (y, z) in arch(sy, 0.48)[1:-1]]
    part(f"flare_{tag}", Shell(f"flare{tag}", flare, "plastic", x=sx * (W - 0.0), n=2).obj)
    flap_y = sy - R - 0.14
    part(f"mudflap_{tag}", box(f"flap{tag}", (0.26, 0.02, 0.3), (sx * TX, flap_y, 0.3), "black", bev=0))
    part(f"mudflap_{tag}", text(f"flap_text{tag}", "BRUSVERK", (sx * TX, flap_y - 0.012, 0.36), 0.05, (0, -1, 0), role="white", width=0.22))

# Front: bumper with a skid plate and tow hook, grille, headlamps, the bonnet light pod.
part("front_bumper", Shell("bumper_f", [(1.95, 0.84, 0.8, 0.3, 0.6, 0.06, 0.06), (2.18, 0.78, 0.74, 0.32, 0.56, 0.06, 0.06)], "black").obj)
part("front_bumper", box("skid_f", (1.2, 0.5, 0.03), (0, 1.9, 0.27), "alloy", rot=(math.radians(14), 0, 0), bev=0.01))
part("front_bumper", tube("tow_f", (0.45, 2.14, 0.42), (0.45, 2.24, 0.42), 0.03, "accent"))
body.append(box("grille", (0.8, 0.04, 0.14), (0, 2.08, 0.7), "black", bev=0.02))
body.append(text("grille_badge", "SANDSTORM", (0, 2.105, 0.7), 0.06, (0, 1, 0), role="alloy", width=0.36))
for s in (-1, 1):
    body += lamp(f"headlamp{s}", (s * 0.58, 2.04, 0.72), (0, 1, 0.1), square=(0.26, 0.11), depth=0.06, bezel="black")
    body += lamp(f"fog{s}", (s * 0.55, 2.19, 0.44), (0, 1, 0), r=0.05, depth=0.05)
part("light_pod", box("pod", (1.2, 0.16, 0.2), (0, 1.74, 1.13), "black", bev=0.04))
for k in range(4):
    for o in lamp(f"pod_lamp{k}", (-0.45 + k * 0.3, 1.83, 1.13), (0, 1, 0), r=0.08, depth=0.05, housing="black"):
        part("light_pod", o)
for s in (-1, 1):
    body.append(cyl(f"pin{s}", 0.025, 0.04, (s * 0.55, 1.62, 0.95), "chrome", verts=8))
    body.append(tube(f"pod_strut{s}", (s * 0.5, 1.66, 0.93), (s * 0.5, 1.72, 1.06), 0.02, "black"))
# Bonnet vents and a stripe.
body.append(Shell("bonnet_stripe", [(y, 0.13, 0.13, top_at(y) - 0.02, top_at(y) + 0.008, 0.005, 0.005) for y in (0.86, 1.4, 1.85, 2.02)], "accent", n=1).obj)
for s in (-1, 1):
    body.append(box(f"vent{s}", (0.22, 0.32, 0.02), (s * 0.42, 1.2, top_at(1.2) + 0.005), "black", rot=(math.radians(-7), 0, 0), bev=0.005))

# Rear: the wing on tall struts, bumper, lamps, an exhaust out the side.
part("wing", box("wing", (1.72, 0.38, 0.05), (0, -1.62, 1.68), "black", rot=(math.radians(-8), 0, 0), bev=0.015))
part("wing", text("wing_text", "BRUSVERK", (0, -1.6, 1.71), 0.16, (0, -0.14, 0.99), (0, 1, 0), role="white", width=1.1))
for s in (-1, 1):
    part("wing", box(f"endplate{s}", (0.03, 0.44, 0.24), (s * 0.86, -1.62, 1.62), "accent", bev=0.008))
    part("wing", tube(f"strut{s}", (s * 0.42, -1.6, 1.0), (s * 0.45, -1.62, 1.65), 0.025, "black"))
    body += lamp(f"taillamp{s}", (s * 0.56, -2.045, 0.84), (0, -1, 0), square=(0.24, 0.09), depth=0.03, lens="taillamp", bezel="black")
part("rear_bumper", Shell("bumper_r", [(-2.1, 0.8, 0.78, 0.3, 0.56, 0.06, 0.06), (-1.9, 0.84, 0.82, 0.3, 0.58, 0.06, 0.06)], "black").obj)
body.append(plate("rear_plate", 0.42, 0.11, (0, -2.03, 0.72), (0, -1, 0), role="white", r=0.01))
body.append(text("rear_plate_text", "SNDSTRM", (0, -2.037, 0.72), 0.075, (0, -1, 0), role="black", width=0.36))
body.append(bent_tube("exhaust", [(0.2, 0.9, 0.36), (0.6, 0.2, 0.34), (0.86, -0.3, 0.38)], 0.04, "gunmetal"))
body.append(orient(cyl("exhaust_tip", 0.07, 0.16, (0, 0, 0), "chrome", verts=14), (0.92, -0.345, 0.382), (0.8, -0.6, 0.05)))

# Struts behind the wheels, coloured springs showing through the arches.
for (sx, sy) in ((-1, FY), (1, FY), (-1, RY), (1, RY)):
    body += coilover(f"strut{sx}{sy}", (sx * 0.58, sy, 0.98), (sx * 0.66, sy, 0.42), r=0.055, turns=6)

join("body", body)
join_parts()
for name, sx, sy in (("wheel_fl", -1, FY), ("wheel_fr", 1, FY), ("wheel_rl", -1, RY), ("wheel_rr", 1, RY)):
    tyre_wheel(name, (sx * TX, sy, R), R, 0.26, tread="block", lugs=26, rim_role="white", spokes=5, beadlock=None, rim_ratio=0.62, hub_role="gunmetal")
exhaust("fx_exhaust", (0.985, -0.394, 0.386), (0.8, -0.6, 0.05), 0.062)
export(os.path.abspath(out))
