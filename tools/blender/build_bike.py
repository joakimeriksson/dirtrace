"""The three motorbikes. They share the running gear (wheels, fork, swingarm, joints the game
moves) and the rider, and differ in engine, bodywork and stance:

    bike            BONESHAKER  a motocross single: tall slim plastics, gold upside-down fork. #44
    bike_raid       DUNE WOLF   a rally-raid twin: fairing, screen, big tank, luggage roll. #70
    bike_scrambler  RUST SAINT  an old air-cooled twin: steel tank, brown saddle, high pipes. #9

    blender -b -P tools/blender/build_bike.py -- models/vehicles/bike_raid.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa
from people import loft, on_surface

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/bike.glb"
KIND = os.path.basename(out).split(".")[0]
MX, RAID, SCR = KIND == "bike", KIND == "bike_raid", KIND == "bike_scrambler"
reset()

R = 0.36
FY = 0.78    # front axle
RY = -0.72   # rear axle
HEAD = Vector((0, 0.5, 1.0))   # steering head
RAKE = math.atan2(FY - HEAD.y, HEAD.z - R)   # the fork legs run down the steering axis
PIVOT = Vector((0, 0.0, 0.42))               # swingarm bolt
SHOCK_TOP, SHOCK_FOOT = Vector((0, -0.17, 0.87)), Vector((0, -0.23, 0.47))
if SCR:   # a pair, one each side, out by the axle
    SHOCK_TOP, SHOCK_FOOT = Vector((0, -0.43, 0.88)), Vector((0, -0.6, 0.45))
NUM = "44" if MX else "70" if RAID else "9"
FRAME = "alloy" if MX else "gunmetal" if RAID else "black"
body = []
V = Vector


def lr(f):
    for s in (-1, 1):
        f(s, "l" if s < 0 else "r")


def cover(name, c, r, depth, s, role, n=6, boss=0.45):
    """An engine side cover: a stepped, domed casting with bolts round its rim."""
    c = V(c)
    prof = [(0.0, r), (depth * 0.45, r), (depth * 0.55, r * 0.95), (depth * 0.6, r * 0.8), (depth * 0.95, r * 0.7), (depth, r * boss), (depth * 0.92, r * boss * 0.9), (depth * 0.92, 0.0)]
    bm = bmesh.new()
    import common as C
    C._lathe(bm, [(s * x, q) for x, q in prof], 40)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mesh_obj(name, bm, role, smooth_angle=35)
    o.location = c
    pts = [c + V((s * depth * 0.5, r * 0.9 * math.cos(a), r * 0.9 * math.sin(a))) for a in (2 * math.pi * (k + 0.5) / n for k in range(n))]
    return [o, bolts(name + "_bolts", pts, (s, 0, 0), r=0.0065, depth=0.012)]


def barrel(name, base, top, w, d, fins, role="alloy", fin=0.026):
    """An engine cylinder with cooling fins, from base to top."""
    base, top = V(base), V(top)
    ax = (top - base).normalized()
    objs = [loft(name, [base, base.lerp(top, 0.5), top], [(w * 0.8, d * 0.8)] * 3, role, rows=2, segs=20, square=3.0)]
    for k in range(fins):
        c = base.lerp(top, (k + 0.6) / (fins + 0.2))
        g = fin * (1.0 - 0.25 * abs(k / max(fins - 1, 1) - 0.6))
        objs.append(loft(f"{name}_fin{k}", [c - ax * 0.0035, c, c + ax * 0.0035], [(w * 0.8 + g, d * 0.8 + g)] * 3, role, rows=2, segs=24, square=4.0))
    return objs


# --- Frame ------------------------------------------------------------------------------------
body.append(bent_tube("backbone", [HEAD, (0, 0.36, 0.985), (0, 0.2, 0.95), (0, -0.05, 0.9), (0, -0.2, 0.88)], 0.032, FRAME, smooth=True))
body.append(cyl("headstock", 0.036, 0.19, HEAD, FRAME, rot=(RAKE, 0, 0), verts=20))
for s in (-1, 1):
    pts = [HEAD - V((0, 0.02, 0.08)), (s * 0.055, 0.345, 0.7), (s * 0.08, 0.27, 0.48), (s * 0.088, 0.19, 0.34), (s * 0.09, 0.05, 0.3), (s * 0.09, -0.1, 0.33), (s * 0.09, -0.18, 0.44), (s * 0.085, -0.19, 0.66), (s * 0.08, -0.2, 0.88)]
    body.append(hose(f"downtube{s}", pts, 0.022, FRAME, res=2))
    body.append(tube(f"subframe{s}", (s * 0.08, -0.2, 0.86), (s * 0.085, -0.82, 0.985), 0.014, FRAME))
    body.append(tube(f"subframe_lo{s}", (s * 0.095, -0.16, 0.56), (s * 0.1, -0.62, 0.945), 0.013, FRAME))
    # Footpeg: a bracket, a toothed cleat, a return spring.
    body.append(box(f"peg_mount{s}", (0.05, 0.05, 0.05), (s * 0.12, -0.12, 0.42), "gunmetal", bev=0.01))
    body.append(box(f"peg{s}", (0.11, 0.045, 0.014), (s * 0.2, -0.12, 0.42), "gunmetal", bev=0.004))
    for k in range(5):
        body.append(box(f"cleat{s}{k}", (0.006, 0.047, 0.014), (s * (0.155 + k * 0.022), -0.12, 0.43), "alloy", bev=0))
body.append(bolts("frame_bolts", [(s * 0.115, y, z) for s in (-1, 1) for (y, z) in ((-0.18, 0.6), (0.2, 0.34), (-0.19, 0.84))], (1, 0, 0), r=0.011, depth=0.03))
body.append(bent_tube("shifter", [(-0.13, 0.02, 0.4), (-0.17, 0.05, 0.42), (-0.18, 0.13, 0.43), (-0.21, 0.13, 0.43)], 0.007, "alloy"))
body.append(bent_tube("brake_pedal", [(0.13, -0.08, 0.38), (0.17, 0.02, 0.39), (0.175, 0.12, 0.42), (0.2, 0.125, 0.42)], 0.008, "alloy"))
body.append(orient(cyl("sprocket_f", 0.05, 0.015, (0, 0, 0), "dark", verts=14, bev=0), (-0.13, 0.1, 0.4), (1, 0, 0)))

# --- Swingarm ---------------------------------------------------------------------------------
swing = []
axle = V((0, RY, R))
for s in (-1, 1):
    a, b = PIVOT + V((s * 0.1, 0, 0)), axle + V((s * 0.106, -0.02, 0))
    if SCR:
        swing.append(tube(f"arm{s}", a, b, 0.02, "black", verts=16))
    else:
        swing.append(loft(f"arm{s}", [a + V((0, 0.03, 0)), a.lerp(b, 0.3) + V((0, 0, 0.012)), a.lerp(b, 0.7) + V((0, 0, 0.004)), b], [(0.02, 0.042), (0.019, 0.047), (0.016, 0.036), (0.015, 0.028)], "alloy", rows=16, segs=20, square=4.0))
        swing.append(seam(f"arm_weld{s}", [a.lerp(b, 0.16) + V((s * 0.02, 0, -0.035)), a.lerp(b, 0.19) + V((s * 0.0205, 0, 0.05))], 0.0035, "gunmetal"))
    swing.append(box(f"axle_block{s}", (0.036, 0.085, 0.05), axle + V((s * 0.108, 0, 0)), "gunmetal", bev=0.01))
    swing.append(orient(cyl(f"axle_nut_r{s}", 0.019, 0.022, (0, 0, 0), "chrome", verts=6, bev=0.003), axle + V((s * 0.135, 0, 0)), (s, 0, 0)))
    swing.append(tube(f"adjuster{s}", axle + V((s * 0.108, -0.04, 0)), axle + V((s * 0.108, -0.075, 0)), 0.005, "chrome", verts=6))
swing.append(loft("brace", [PIVOT.lerp(axle, 0.31) + V((x, 0, 0.014)) for x in (-0.095, 0, 0.095)], [(0.034, 0.03)] * 3, "black" if SCR else "alloy", side=(0, 1, 0), rows=4, segs=18, square=3.5))
swing.append(orient(cyl("pivot_bolt", 0.022, 0.25, (0, 0, 0), "gunmetal", verts=16, bev=0.004), PIVOT, (1, 0, 0)))
# The chain: links, not a rubber band.
for name, a, b in (("top", V((-0.13, 0.09, 0.447)), V((-0.13, RY, R + 0.1))), ("bot", V((-0.13, 0.09, 0.355)), V((-0.13, RY, R - 0.1)))):
    n = 46
    tilt = math.atan2(b.z - a.z, a.y - b.y)
    bm = bmesh.new()
    for k in range(n):
        c = a.lerp(b, (k + 0.5) / n)
        w = 0.017 if k % 2 else 0.011
        m = Matrix.Translation(c) @ Matrix.Rotation(-tilt, 4, "X") @ Matrix.Diagonal((w, 0.0185, 0.0125, 1))
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    swing.append(mesh_obj("chain_" + name, bm, "gunmetal", smooth_angle=30))
swing.append(box("chain_guide", (0.03, 0.075, 0.055), (-0.13, RY + 0.17, R - 0.085), "black", bev=0.01))
swing.append(box("caliper_r", (0.036, 0.075, 0.055), (0.07, RY + 0.1, R + 0.05), "gunmetal" if SCR else "gold", bev=0.012))
swing.append(hose("brake_hose_r", [(0.09, RY + 0.12, R + 0.07), (0.1, RY + 0.3, R + 0.09), (0.12, -0.12, 0.47)], 0.0045))
if SCR:
    shock = []
    for s in (-1, 1):
        shock += coilover(f"shock_m{s}", SHOCK_TOP + V((s * 0.13, 0, 0)), SHOCK_FOOT + V((s * 0.13, 0, 0)), r=0.032, spring="chrome", body="black", turns=11)
else:
    shock = coilover("shock_m", SHOCK_TOP, SHOCK_FOOT, r=0.044, turns=8)
    shock.append(tube("reservoir", SHOCK_TOP + V((0.06, 0.02, -0.02)), SHOCK_TOP + V((0.06, 0.0, -0.13)), 0.02, "gold", verts=16))

# --- Engine -----------------------------------------------------------------------------------
case = "gunmetal" if MX else "dark" if RAID else "alloy"
body.append(skin("crankcase", [oval(-0.13, 0.34, 0.5, 0.07, 0.07, 3), oval(-0.06, 0.31, 0.53, 0.1, 0.1, 3.4), oval(0.12, 0.29, 0.52, 0.11, 0.105, 3.4), oval(0.26, 0.31, 0.5, 0.1, 0.095, 3.2), oval(0.32, 0.35, 0.46, 0.07, 0.07, 3)], case))
body.append(seam("case_joint", [(0.0, 0.325, 0.4), (0.0, 0.26, 0.302), (0.0, 0.1, 0.287), (0.0, -0.06, 0.306)], 0.004, "dark"))
body += cover("clutch", (0.105, 0.06, 0.415), 0.105, 0.045, 1, "gold" if MX else "gunmetal" if RAID else "alloy", 8)
body += cover("water_pump", (0.1, 0.21, 0.4), 0.045, 0.045, 1, case, 4)
body += cover("ignition", (-0.105, 0.17, 0.41), 0.085, 0.04, -1, case, 6)
body.append(cyl("filler", 0.016, 0.02, (0.1, -0.03, 0.525), "black", verts=10))
body.append(orient(cyl("oil_filter", 0.032, 0.03, (0, 0, 0), "chrome" if SCR else "gunmetal", verts=20, bev=0.006), (0.03, 0.305, 0.4), (0, 1, 0)))
if MX:
    body += barrel("cylinder", (0, 0.2, 0.5), (0, 0.25, 0.7), 0.1, 0.095, 6)
    body.append(loft("head", [(0, 0.25, 0.7), (0, 0.262, 0.75), (0, 0.27, 0.79), (0, 0.275, 0.81)], [(0.095, 0.09), (0.1, 0.092), (0.088, 0.075), (0.075, 0.06)], "gunmetal", rows=9, segs=24, square=4.0))
    body.append(bolts("head_bolts", [(x, 0.275 + y, 0.812) for x in (-0.05, 0.05) for y in (-0.04, 0.04)], (0, 0.25, 1), r=0.009))
    exits = [(0.0, 0.345, 0.735)]
elif RAID:
    # A liquid-cooled V-twin: one pot forward, one back.
    for k, (b0, t0) in enumerate((((0, 0.18, 0.48), (0, 0.255, 0.7)), ((0, 0.02, 0.5), (0, -0.07, 0.7)))):
        body += barrel(f"pot{k}", b0, t0, 0.1, 0.085, 3, "gunmetal", fin=0.016)
        d = (V(t0) - V(b0)).normalized()
        body.append(loft(f"cam{k}", [V(t0), V(t0) + d * 0.04, V(t0) + d * 0.075, V(t0) + d * 0.09], [(0.095, 0.08), (0.1, 0.085), (0.09, 0.07), (0.07, 0.05)], "dark", rows=9, segs=24, square=4.0))
    body.append(hose("water1", [(0.1, 0.23, 0.42), (0.14, 0.28, 0.5), (0.13, 0.36, 0.64)], 0.014))
    exits = [(0.05, 0.315, 0.66), (0.03, -0.14, 0.64)]
else:
    # An air-cooled parallel twin, deep-finned, with polished rocker covers.
    for s in (-1, 1):
        body += barrel(f"pot{s}", (s * 0.062, 0.17, 0.5), (s * 0.062, 0.215, 0.72), 0.07, 0.085, 8, "alloy", fin=0.024)
    body.append(loft("rocker", [(0, 0.217, 0.725), (0, 0.225, 0.76), (0, 0.23, 0.785), (0, 0.232, 0.8)], [(0.135, 0.075), (0.14, 0.078), (0.125, 0.062), (0.1, 0.04)], "chrome", rows=9, segs=26, square=4.0))
    exits = [(-0.062, 0.31, 0.7), (0.062, 0.31, 0.7)]
body.append(hose("spark_lead", [(0.03, 0.2, 0.8), (0.07, 0.12, 0.86), (0.05, 0.02, 0.9)], 0.005))
# Intake: airbox, carburettor or throttle body, clamps.
body.append(loft("intake", [(0, 0.17, 0.72), (0, 0.08, 0.725), (0, 0.0, 0.73)], [(0.034, 0.034), (0.038, 0.04), (0.03, 0.034)], "gunmetal", rows=6, segs=20))
body.append(cyl("carb_bowl", 0.026, 0.05, (0, 0.07, 0.675), "alloy", verts=16))
body.append(box("airbox", (0.15, 0.16, 0.24), (0, -0.09, 0.76), "plastic", bev=0.03) if not RAID else box("airbox", (0.15, 0.1, 0.14), (0, 0.14, 0.86), "plastic", bev=0.03))
body.append(hose("clutch_cable", [(0.12, 0.13, 0.5), (0.14, 0.26, 0.66), (0.09, 0.4, 0.88), (0.05, 0.46, 0.99)], 0.0045))
body.append(hose("loom", [(-0.04, 0.44, 0.94), (-0.06, 0.25, 0.9), (-0.07, 0.0, 0.88), (-0.06, -0.2, 0.92)], 0.008))

# --- Exhaust ----------------------------------------------------------------------------------
if MX:
    part("pipe", hose("header", [exits[0], (0.05, 0.35, 0.7), (0.105, 0.315, 0.6), (0.135, 0.25, 0.48), (0.148, 0.13, 0.475), (0.155, -0.02, 0.56), (0.155, -0.2, 0.68), (0.16, -0.36, 0.77)], 0.023, "gunmetal", res=3))
    p0, p1 = V((0.16, -0.34, 0.76)), V((0.185, -0.8, 0.965))
    part("pipe", loft("silencer", [p0, p0.lerp(p1, 0.12), p0.lerp(p1, 0.2), p0.lerp(p1, 0.85), p1], [(0.027, 0.027), (0.045, 0.05), (0.056, 0.066), (0.058, 0.07), (0.05, 0.06)], "alloy", rows=24, segs=30, square=2.7))
    part("pipe", loft("silencer_cap", [p0.lerp(p1, 0.9), p0.lerp(p1, 1.0), p0.lerp(p1, 1.06)], [(0.058, 0.069), (0.054, 0.064), (0.036, 0.042)], "black", rows=8, segs=30, square=2.7))
    part("pipe", loft("silencer_band", [p0.lerp(p1, 0.24), p0.lerp(p1, 0.27)], [(0.0585, 0.0695)] * 2, "black", rows=2, segs=30, square=2.7))
    part("pipe", tube("silencer_tip", p0.lerp(p1, 1.0), p0.lerp(p1, 1.09), 0.026, "gunmetal", verts=16))
elif RAID:
    part("pipe", hose("header1", [exits[0], (0.1, 0.32, 0.57), (0.14, 0.27, 0.42), (0.15, 0.18, 0.33), (0.15, 0.02, 0.32), (0.15, -0.14, 0.46), (0.15, -0.26, 0.64), (0.16, -0.38, 0.77)], 0.023, "gunmetal", res=3))
    part("pipe", hose("header2", [exits[1], (0.08, -0.2, 0.62), (0.13, -0.26, 0.66), (0.155, -0.36, 0.75)], 0.021, "gunmetal", res=3))
    p0, p1 = V((0.165, -0.36, 0.76)), V((0.2, -0.84, 0.95))
    part("pipe", loft("silencer", [p0, p0.lerp(p1, 0.1), p0.lerp(p1, 0.2), p0.lerp(p1, 0.88), p1], [(0.03, 0.03), (0.05, 0.058), (0.06, 0.074), (0.06, 0.074), (0.052, 0.062)], "gunmetal", rows=24, segs=30, square=3.6))
    part("pipe", loft("silencer_shield", [p0.lerp(p1, 0.3) + V((0.008, 0, 0)), p0.lerp(p1, 0.72) + V((0.008, 0, 0))], [(0.058, 0.066)] * 2, "black", rows=3, segs=30, square=4.0))
    part("pipe", tube("silencer_tip", p0.lerp(p1, 0.97), p0.lerp(p1, 1.07), 0.032, "chrome", verts=18))
else:
    # Twin high pipes down the right side, one over the other, behind a drilled heat shield.
    p1 = V((0.175, -0.84, 0.86))
    for k, e in enumerate(exits):
        dz = 0.075 * (1 - k)
        part("pipe", hose(f"header{k}", [e, (e[0] + 0.04, 0.345, 0.68), (0.125, 0.315, 0.59 + dz), (0.162, 0.2, 0.56 + dz), (0.168, 0.0, 0.6 + dz), (0.17, -0.25, 0.655 + dz)], 0.02, "chrome", res=3))
        q0, q1 = V((0.17, -0.24, 0.652 + dz)), V((0.18, -0.82, 0.775 + dz))
        part("pipe", loft(f"silencer{k}", [q0, q0.lerp(q1, 0.18), q0.lerp(q1, 0.9), q1], [(0.021, 0.021), (0.035, 0.035), (0.036, 0.036), (0.026, 0.026)], "chrome", rows=18, segs=22))
        part("pipe", tube(f"tip{k}", q0.lerp(q1, 0.98), q0.lerp(q1, 1.05), 0.02, "gunmetal", verts=16))
    p0 = V((0.18, -0.24, 0.69))
    part("pipe", sheet("heat_shield", [[(0.2, y, z + 0.115), (0.217, y, z + 0.075), (0.217, y, z + 0.02), (0.2, y, z - 0.015)] for y, z in ((0.12, 0.575), (-0.1, 0.62), (-0.32, 0.668), (-0.52, 0.71))], "gunmetal", t=0.003))
    part("pipe", bolts("shield_slots", [(0.218, y, 0.665 - (y + 0.1) * 0.21 + dz) for y in (0.05, -0.03, -0.11, -0.19, -0.27, -0.35, -0.43) for dz in (-0.02, 0.02)], (1, 0, 0), r=0.011, role="dark", depth=0.005))

# --- Bodywork ---------------------------------------------------------------------------------
if MX:
    part("tank", skin("tank", [oval(-0.04, 0.97, 1.06, 0.07, 0.06), oval(0.08, 0.93, 1.1, 0.12, 0.09), oval(0.26, 0.9, 1.11, 0.135, 0.1), oval(0.4, 0.92, 1.08, 0.12, 0.085), oval(0.47, 0.95, 1.03, 0.07, 0.05)], "paint"))
    part("tank", cyl("tank_cap", 0.032, 0.03, (0, 0.28, 1.115), "black", verts=14))
    part("tank", hose("tank_vent", [(0, 0.28, 1.13), (0.02, 0.36, 1.15), (0.02, 0.46, 1.1)], 0.004))
elif RAID:
    part("tank", skin("tank", [oval(-0.06, 0.96, 1.05, 0.08, 0.07), oval(0.06, 0.88, 1.09, 0.13, 0.1), oval(0.24, 0.78, 1.15, 0.17, 0.13, 3.0), oval(0.4, 0.8, 1.15, 0.2, 0.13, 3.0), oval(0.52, 0.91, 1.09, 0.17, 0.1, 3.0), oval(0.57, 0.95, 1.04, 0.12, 0.07)], "paint"))
    part("tank", cyl("tank_cap", 0.036, 0.022, (0, 0.24, 1.155), "gunmetal", verts=20))
else:
    part("tank", skin("tank", [oval(-0.1, 0.95, 1.03, 0.055, 0.045), oval(0.0, 0.91, 1.08, 0.1, 0.075), oval(0.16, 0.89, 1.13, 0.13, 0.095), oval(0.32, 0.9, 1.15, 0.135, 0.1), oval(0.43, 0.93, 1.12, 0.11, 0.075), oval(0.48, 0.97, 1.07, 0.06, 0.04)], "paint"))
    part("tank", cyl("tank_cap", 0.03, 0.022, (0, 0.27, 1.155), "chrome", verts=20))

for s in (-1, 1):
    side = "l" if s < 0 else "r"
    if MX:
        body.append(box(f"radiator{s}", (0.034, 0.11, 0.23), (s * 0.13, 0.405, 0.83), "gunmetal", bev=0.008))
        body.append(hose(f"rad_hose{s}", [(s * 0.11, 0.4, 0.93), (s * 0.08, 0.34, 0.86), (s * 0.03, 0.28, 0.82)], 0.011))
        sh = sheet(f"shroud{s}", [
            [(0.15, 0.61, 1.0), (0.2, 0.635, 0.86), (0.185, 0.6, 0.7), (0.15, 0.55, 0.6)],
            [(0.15, 0.47, 1.055), (0.205, 0.47, 0.88), (0.195, 0.44, 0.71), (0.155, 0.41, 0.58)],
            [(0.135, 0.26, 1.075), (0.178, 0.25, 0.93), (0.172, 0.24, 0.82), (0.145, 0.23, 0.74)],
            [(0.115, 0.06, 1.07), (0.145, 0.05, 0.99), (0.145, 0.05, 0.94), (0.13, 0.05, 0.9)],
            [(0.095, -0.12, 1.055), (0.12, -0.12, 1.02), (0.12, -0.12, 0.995), (0.11, -0.12, 0.97)],
        ], "paint", t=0.005, mirror=s)
        part(f"shroud_{side}", sh)
        part(f"shroud_{side}", on_surface(text(f"shroud_brand{s}", "BRUSVERK", (s * 0.26, 0.36, 0.9), 0.085, (s, 0, 0), (0, 0.28, 1), role="white", width=0.33), sh, 0.002))
        for k in range(3):
            part(f"shroud_{side}", on_surface(plate(f"flash{s}{k}", 0.028, 0.15 - k * 0.03, (s * 0.26, 0.5 - k * 0.055, 0.72), (s, 0, 0), (0, 0.5, 1), "accent", r=0.003, t=0.001), sh, 0.0015))
        part(f"shroud_{side}", bolts(f"shroud_bolts{s}", [(s * 0.176, 0.23, 0.79), (s * 0.12, -0.08, 1.02)], (s, 0, 0), r=0.009))
        sp = sheet(f"sideplate{s}", [
            [(0.105, -0.14, 1.03), (0.138, -0.15, 0.93), (0.142, -0.16, 0.82), (0.118, -0.17, 0.72)],
            [(0.108, -0.36, 1.025), (0.142, -0.37, 0.94), (0.142, -0.38, 0.85), (0.12, -0.39, 0.79)],
            [(0.105, -0.6, 1.035), (0.13, -0.6, 0.98), (0.13, -0.6, 0.92), (0.115, -0.6, 0.88)],
            [(0.085, -0.8, 1.05), (0.1, -0.8, 1.02), (0.1, -0.8, 0.99), (0.09, -0.8, 0.97)],
        ], "white", t=0.004, mirror=s)
        part(f"sideplate_{side}", sp)
        part(f"sideplate_{side}", on_surface(text(f"side_num{s}", NUM, (s * 0.19, -0.33, 0.915), 0.17, (s, 0, 0), role="black"), sp, 0.002))
    elif RAID:
        body.append(box(f"radiator{s}", (0.035, 0.11, 0.2), (s * 0.15, 0.43, 0.74), "gunmetal", bev=0.008))
        flank = sheet(f"shroud{s}", [
            [(0.17, 0.66, 1.1), (0.215, 0.68, 0.96), (0.205, 0.65, 0.82), (0.17, 0.6, 0.7)],
            [(0.17, 0.5, 1.14), (0.235, 0.5, 0.97), (0.225, 0.47, 0.78), (0.17, 0.43, 0.62)],
            [(0.16, 0.3, 1.13), (0.205, 0.29, 0.97), (0.2, 0.28, 0.82), (0.16, 0.26, 0.7)],
            [(0.125, 0.08, 1.075), (0.15, 0.08, 0.98), (0.15, 0.08, 0.9), (0.13, 0.08, 0.84)],
        ], "paint", t=0.006, mirror=s)
        part(f"shroud_{side}", flank)
        part(f"shroud_{side}", on_surface(text(f"brand{s}", "DUNE WOLF", (s * 0.3, 0.4, 0.83), 0.075, (s, 0, 0), (0, 0.15, 1), role="white", width=0.32), flank, 0.002))
        part(f"shroud_{side}", on_surface(disc(f"roundel{s}", 0.078, (s * 0.3, 0.42, 0.985), (s, 0, 0), "white", t=0.001, verts=32), flank, 0.0015))
        part(f"shroud_{side}", on_surface(text(f"tank_num{s}", NUM, (s * 0.3, 0.42, 0.985), 0.095, (s, 0, 0), role="black"), flank, 0.004))
        sp = sheet(f"sideplate{s}", [
            [(0.11, -0.12, 1.02), (0.14, -0.13, 0.92), (0.14, -0.14, 0.82), (0.12, -0.15, 0.74)],
            [(0.115, -0.38, 1.02), (0.145, -0.39, 0.94), (0.145, -0.4, 0.86), (0.125, -0.41, 0.8)],
            [(0.105, -0.72, 1.04), (0.125, -0.72, 1.0), (0.125, -0.72, 0.95), (0.11, -0.72, 0.91)],
        ], "plastic", t=0.004, mirror=s)
        part(f"sideplate_{side}", sp)
        body.append(hose(f"crash_bar{s}", [(s * 0.09, 0.31, 0.62), (s * 0.22, 0.36, 0.62), (s * 0.245, 0.31, 0.5), (s * 0.215, 0.26, 0.37), (s * 0.09, 0.2, 0.32)], 0.013, "black", res=2))
    else:
        part("tank", on_surface(plate(f"kneepad{s}", 0.15, 0.09, (s * 0.2, 0.05, 1.0), (s, 0, 0), role="rubber", r=0.03, t=0.001), bpy.data.objects["tank"], 0.004))
        part("tank", on_surface(text(f"tank_brand{s}", "Rust Saint", (s * 0.22, 0.27, 1.02), 0.075, (s, 0, 0), role="white", width=0.2), bpy.data.objects["tank"], 0.002))
        sp = skin(f"sideplate{s}", [[(s * x, -0.27 + 0.13 * k * math.cos(a), 0.83 + 0.085 * k * math.sin(a)) for a in (2 * math.pi * j / 14 for j in range(14))] for x, k in ((0.1, 0.92), (0.122, 1.0), (0.13, 0.97), (0.134, 0.85))], "white", smooth=40)
        part(f"sideplate_{side}", sp)
        part(f"sideplate_{side}", text(f"side_num{s}", NUM, (s * 0.139, -0.27, 0.83), 0.13, (s, 0, 0), role="black"))
if MX:
    seat = [oval(-0.9, 1.05, 1.085, 0.06, 0.05, 3), oval(-0.76, 1.01, 1.09, 0.1, 0.085, 3), oval(-0.45, 1.0, 1.085, 0.125, 0.095, 3), oval(-0.15, 1.0, 1.095, 0.115, 0.085, 3), oval(0.08, 1.04, 1.125, 0.09, 0.065, 3), oval(0.18, 1.08, 1.13, 0.06, 0.045, 3)]
elif RAID:
    seat = [oval(-0.7, 1.03, 1.11, 0.1, 0.085, 3), oval(-0.58, 1.0, 1.115, 0.135, 0.11, 3), oval(-0.35, 0.99, 1.08, 0.14, 0.12, 3), oval(-0.12, 1.0, 1.09, 0.115, 0.09, 3), oval(0.06, 1.04, 1.12, 0.08, 0.06, 3)]
else:
    seat = [oval(-0.82, 1.02, 1.09, 0.08, 0.06, 3), oval(-0.72, 0.99, 1.1, 0.115, 0.1, 3), oval(-0.4, 0.98, 1.085, 0.13, 0.11, 3), oval(-0.1, 0.99, 1.08, 0.115, 0.095, 3), oval(0.0, 1.02, 1.07, 0.085, 0.07, 3)]
seat_o = skin("seat", seat, "leather" if SCR else "black")
part("seat", seat_o)
if SCR:   # stitched ribs across the saddle
    for k in range(9):
        y = -0.7 + k * 0.072
        part("seat", on_surface(plate(f"rib{k}", 0.19, 0.007, (0, y, 1.2), (0, 0, 1), (0, 1, 0), "dark", r=0.002, t=0.001), seat_o, 0.001))

# Tail.
if SCR:
    part("rear_fender", sheet("rear_fender", [[(x, y, z - drop) for x, drop in ((-0.085, 0.035), (-0.06, 0.008), (0, 0), (0.06, 0.008), (0.085, 0.035))] for y, z in ((-0.44, 0.955), (-0.66, 0.985), (-0.86, 0.97), (-1.02, 0.9), (-1.1, 0.8))], "chrome", t=0.003))
    for o in lamp("taillamp", (0, -1.08, 0.93), (0, -1, 0.15), r=0.035, depth=0.07, lens="taillamp"):
        part("rear_fender", o)
    part("rear_fender", hose("grab", [(-0.1, -0.55, 0.99), (-0.105, -0.85, 1.05), (0, -0.93, 1.07), (0.105, -0.85, 1.05), (0.1, -0.55, 0.99)], 0.009, "chrome", res=2))
else:
    ends = ((-0.5, 0.965, 0.13), (-0.74, 0.995, 0.13), (-0.95, 1.05, 0.105), (-1.12, 1.105, 0.085), (-1.24, 1.135, 0.055))
    if RAID:
        ends = ((-0.5, 0.965, 0.14), (-0.74, 0.99, 0.14), (-0.95, 1.01, 0.12), (-1.08, 0.99, 0.1), (-1.18, 0.94, 0.08))
    part("rear_fender", sheet("rear_fender", [[(x * w, y, z - drop) for x, drop in ((-1, 0.045), (-0.8, 0.012), (0, 0), (0.8, 0.012), (1, 0.045))] for y, z, w in ends], "paint" if MX else "plastic", t=0.005))
    y, z = (-1.085, 1.075) if MX else (-1.1, 1.0)
    for o in lamp("taillamp", (0, y, z), (0, -1, 0.3), square=(0.09, 0.03), depth=0.03, lens="taillamp", bezel="black"):
        part("rear_fender", o)
if RAID:
    # A rolled swag strapped on a rack behind the saddle.
    part("rack", hose("rack", [(-0.11, -0.66, 1.04), (-0.12, -1.02, 1.09), (0.12, -1.02, 1.09), (0.11, -0.66, 1.04)], 0.01, "black", res=2))
    part("rack", loft("swag", [(x, -0.86, 1.17) for x in (-0.23, -0.2, 0, 0.2, 0.23)], [(0.03, 0.03), (0.072, 0.072), (0.08, 0.078), (0.072, 0.072), (0.03, 0.03)], "cloth", side=(0, 1, 0), rows=20, segs=24, push=lambda t, a, l: 0.004 * math.sin(t * 60 + 2 * math.sin(a * 2))))
    for x in (-0.11, 0.11):
        part("rack", loft(f"swag_strap{x}", [(x - 0.012, -0.86, 1.17), (x + 0.012, -0.86, 1.17)], [(0.083, 0.082)] * 2, "strap", side=(0, 1, 0), rows=2, segs=26))
    # Skid plate under the engine.
    body.append(sheet("skid", [[(x, y, z + (0.05 if abs(x) > 0.1 else 0)) for x in (-0.13, -0.08, 0, 0.08, 0.13)] for y, z in ((0.315, 0.42), (0.28, 0.32), (0.18, 0.262), (0.0, 0.262), (-0.14, 0.29))], "alloy", t=0.005))
elif MX:
    body.append(sheet("skid", [[(x, y, z + (0.04 if abs(x) > 0.09 else 0)) for x in (-0.12, -0.07, 0, 0.07, 0.12)] for y, z in ((0.3, 0.37), (0.23, 0.28), (0.1, 0.262), (-0.08, 0.275))], "plastic", t=0.005))

# --- Steering ---------------------------------------------------------------------------------
gaiter = []            # rubber sleeves the game stretches between the two
steer, fork = [], []   # what turns with the bars; what also slides up and down with the wheel
axis = V((0, -math.sin(RAKE), math.cos(RAKE)))
ahead = V((0, math.cos(RAKE), math.sin(RAKE)))
for s in (-1, 1):
    top = HEAD + V((s * 0.095, 0, 0)) + axis * 0.12
    bottom = V((s * 0.095, FY, R))
    if SCR:
        # Conventional fork: chrome stanchions above, rubber gaiters, alloy lower legs.
        steer.append(tube(f"stanchion{s}", top, top.lerp(bottom, 0.79), 0.02, "chrome", verts=20))   # runs on down inside the lower leg
        for k in range(9):
            c = top.lerp(bottom, 0.28 + k * 0.0285)
            gaiter.append(loft(f"gaiter{s}{k}", [c - axis * 0.011, c, c + axis * 0.011], [(0.025, 0.025), (0.033, 0.033), (0.025, 0.025)], "rubber", rows=4, segs=18))
        fork.append(loft(f"lower{s}", [top.lerp(bottom, t) for t in (0.52, 0.56, 0.9, 1.0)], [(0.029, 0.029), (0.028, 0.028), (0.026, 0.026), (0.024, 0.03)], "alloy", rows=16, segs=22))
    else:
        steer.append(loft(f"outer{s}", [top.lerp(bottom, t) for t in (-0.02, 0.1, 0.2, 0.34, 0.5, 0.56)], [(0.027, 0.027), (0.031, 0.031), (0.028, 0.028), (0.031, 0.031), (0.027, 0.027), (0.029, 0.029)], "gold" if MX else "black", rows=26, segs=22))
        steer.append(bolts(f"fork_cap{s}", [top + axis * 0.02], axis, r=0.016, role="accent", depth=0.012))
        fork.append(tube(f"stanchion{s}", top.lerp(bottom, 0.22), top.lerp(bottom, 0.96), 0.0225, "chrome", verts=20))
        fork.append(loft(f"foot{s}", [top.lerp(bottom, 0.9), top.lerp(bottom, 0.95), bottom, bottom - axis * 0.03], [(0.024, 0.024), (0.026, 0.032), (0.025, 0.034), (0.02, 0.024)], "gunmetal", rows=12, segs=20, square=2.8))
        # A slim moulded guard wrapped round the front of the leg.
        rows = []
        for t, r in ((0.6, 0.028), (0.66, 0.033), (0.8, 0.034), (0.92, 0.04), (0.985, 0.038)):
            c = top.lerp(bottom, t)
            rows.append([c + ahead * (math.cos(a) * r * 1.15) + V((s * math.sin(a) * r, 0, 0)) for a in (-0.7, 0.1, 0.9, 1.7, 2.3)])
        fork.append(sheet(f"guard{s}", rows, "plastic", t=0.003))
    fork.append(orient(cyl(f"axle_nut{s}", 0.02, 0.02, (0, 0, 0), "chrome", verts=6, bev=0.003), bottom + V((s * 0.032, 0, 0)), (s, 0, 0)))
fork.append(orient(cyl("axle", 0.012, 0.2, (0, 0, 0), "gunmetal", verts=12, bev=0), (0, FY, R), (1, 0, 0)))
fork.append(box("caliper", (0.036, 0.07, 0.1), (-0.075, FY - 0.08, R + 0.1), "gunmetal" if SCR else "gold", rot=(RAKE, 0, 0), bev=0.014))
fork.append(hose("brake_hose", [(-0.08, FY - 0.09, R + 0.15), (-0.125, FY - 0.13, R + 0.26), (-0.128, FY - 0.17, R + 0.4)], 0.0045))
for name, at in (("top", 0.11), ("bot", -0.07)):
    c = HEAD + axis * at
    for s in (-1, 1):
        steer.append(cyl(f"clamp_{name}{s}", 0.04, 0.032, c + V((s * 0.095, 0, 0)), "gunmetal", rot=(RAKE, 0, 0), verts=20, bev=0.005))
    steer.append(box(f"triple_{name}", (0.18, 0.06, 0.028), c, "gunmetal", rot=(RAKE, 0, 0), bev=0.01))
bar_c = HEAD + axis * 0.2 + V((0, -0.06, 0))
grip_at = {s: bar_c + V((s * 0.34, -0.07, 0.055)) for s in (-1, 1)}
steer.append(hose("bars", [grip_at[-1] + V((-0.07, -0.015, 0.003)), grip_at[-1] + V((0.09, 0.02, -0.003)), bar_c + V((-0.14, 0.0, 0.01)), bar_c, bar_c + V((0.14, 0.0, 0.01)), grip_at[1] + V((-0.09, 0.02, -0.003)), grip_at[1] + V((0.07, -0.015, 0.003))], 0.0125, "chrome" if SCR else "alloy", res=2))
for s in (-1, 1):
    steer.append(tube(f"riser{s}", HEAD + axis * 0.12 + V((s * 0.04, 0, 0)), bar_c + V((s * 0.04, 0, 0.0)), 0.014, "gunmetal", verts=14))
    g = grip_at[s]
    ax = V((s, -0.21, 0.02)).normalized()
    steer.append(loft(f"grip{s}", [g - ax * 0.07, g - ax * 0.06, g, g + ax * 0.06, g + ax * 0.068], [(0.024, 0.024), (0.018, 0.018), (0.0175, 0.0175), (0.018, 0.018), (0.021, 0.021)], "rubber", side=(0, 0, 1), rows=14, segs=16))
    # Lever, perch and its cable.
    p = g - ax * 0.1
    steer.append(box(f"perch{s}", (0.03, 0.035, 0.03), p + V((0, 0.012, 0)), "gunmetal", bev=0.006))
    steer.append(hose(f"lever{s}", [p + V((0, 0.03, 0)), p + V((s * 0.05, 0.05, -0.006)), p + V((s * 0.17, 0.028, -0.012))], 0.0055, "alloy"))
    steer.append(hose(f"cable{s}", [p + V((-s * 0.01, 0.03, 0)), p + V((-s * 0.1, 0.1, 0.02)), HEAD + V((s * 0.05, 0.1, 0.1)), HEAD + V((s * 0.03, 0.06, -0.02))], 0.0045))
    if not SCR:
        rows = []
        for u, y, h in ((-0.1, 0.035, 0.028), (-0.03, 0.075, 0.044), (0.05, 0.07, 0.044), (0.1, 0.03, 0.03)):
            c = g + ax * u + V((0, y, 0.005))
            rows.append([c + V((0, -0.022, h)), c + V((0, 0.0, h * 0.5)), c + V((0, 0.0, -h * 0.5)), c + V((0, -0.016, -h))])
        steer.append(sheet(f"handguard{s}", rows, "paint" if MX else "plastic", t=0.004))
if MX:
    steer.append(loft("bar_pad", [bar_c + V((x, 0.0, 0.035)) for x in (-0.1, -0.085, 0, 0.085, 0.1)], [(0.02, 0.018), (0.03, 0.026), (0.032, 0.028), (0.03, 0.026), (0.02, 0.018)], "accent", side=(0, 1, 0), rows=14, segs=18, square=3.0))
    pc = HEAD + axis * 0.07 + V((0, 0.115, 0))
    np = sheet("number_plate", [[pc + axis * z + V((x * w, 0, 0)) + ahead * (0.02 - 0.055 * x * x) for x in (-1, -0.5, 0, 0.5, 1)] for z, w in ((0.13, 0.1), (0.05, 0.135), (-0.05, 0.12), (-0.13, 0.075))], "white", t=0.004)
    steer.append(np)
    steer.append(on_surface(text("plate_num", NUM, pc + ahead * 0.06 + axis * 0.015, 0.15, ahead, axis, "black"), np, 0.002))
elif RAID:
    # The tower: a painted cowl round twin round lamps, a tall screen, a roadbook behind it.
    pc = HEAD + V((0, 0.2, 0.1))
    cowl = sheet("cowl", [
        [pc + V(p) for p in ((-0.075, 0.0, 0.17), (-0.04, 0.03, 0.18), (0.04, 0.03, 0.18), (0.075, 0.0, 0.17))],
        [pc + V(p) for p in ((-0.15, -0.03, 0.07), (-0.07, 0.055, 0.075), (0.07, 0.055, 0.075), (0.15, -0.03, 0.07))],
        [pc + V(p) for p in ((-0.17, -0.05, -0.05), (-0.08, 0.07, -0.05), (0.08, 0.07, -0.05), (0.17, -0.05, -0.05))],
        [pc + V(p) for p in ((-0.12, -0.04, -0.17), (-0.06, 0.04, -0.18), (0.06, 0.04, -0.18), (0.12, -0.04, -0.17))],
    ], "paint", t=0.005)
    steer.append(cowl)
    for s in (-1, 1):
        steer += lamp(f"headlamp{s}", pc + V((s * 0.066, 0.075, -0.045)), (0, 1, 0.06), r=0.052, depth=0.08, bezel="black", verts=28)
    steer.append(on_surface(text("cowl_num", NUM, pc + V((0, 0.12, 0.09)), 0.09, (0, 1, 0.2), role="white"), cowl, 0.002))
    steer.append(sheet("screen", [
        [pc + V(p) for p in ((-0.09, -0.1, 0.4), (-0.045, -0.075, 0.415), (0.045, -0.075, 0.415), (0.09, -0.1, 0.4))],
        [pc + V(p) for p in ((-0.125, -0.07, 0.28), (-0.06, -0.025, 0.285), (0.06, -0.025, 0.285), (0.125, -0.07, 0.28))],
        [pc + V(p) for p in ((-0.1, -0.02, 0.155), (-0.05, 0.02, 0.16), (0.05, 0.02, 0.16), (0.1, -0.02, 0.155))],
    ], "glass", t=0.003))
    steer.append(box("roadbook", (0.13, 0.05, 0.1), pc + V((0, -0.12, 0.17)), "black", rot=(math.radians(-25), 0, 0), bev=0.012))
    steer.append(box("roadbook_paper", (0.1, 0.004, 0.07), pc + V((0, -0.144, 0.182)), "white", rot=(math.radians(-25), 0, 0), bev=0))
else:
    lc = HEAD + V((0, 0.17, 0.06))
    steer += lamp("headlamp", lc, (0, 1, 0), r=0.085, depth=0.1, housing="black", verts=32)
    for s in (-1, 1):
        steer.append(tube(f"lamp_ear{s}", lc + V((s * 0.09, -0.05, 0)), HEAD + V((s * 0.095, 0.0, 0.02)), 0.009, "black"))
    steer += [tube(f"grille{k}", lc + V((-0.08 * math.cos(math.asin(z / 0.085)), 0.022, z)), lc + V((0.08 * math.cos(math.asin(z / 0.085)), 0.022, z)), 0.003, "black", verts=6) for k, z in enumerate((-0.05, -0.017, 0.017, 0.05))]
    steer.append(orient(cyl("clock", 0.04, 0.05, (0, 0, 0), "chrome", verts=24, bev=0.006), HEAD + axis * 0.2 + V((0.0, 0.055, 0)), (0, -0.55, 1)))
    steer.append(orient(cyl("clock_face", 0.034, 0.004, (0, 0, 0), "dark", verts=24, bev=0), HEAD + axis * 0.2 + V((0.0, 0.04, 0.026)), (0, -0.55, 1)))
if SCR:
    # A steel guard close over the tyre, on stays from the lower legs.
    gr = R + 0.052
    fork.append(sheet("front_fender", [[(x, FY + (gr - d) * math.sin(math.radians(a)), R + (gr - d) * math.cos(math.radians(a))) for x, d in ((-0.066, 0.024), (-0.048, 0.004), (0, 0), (0.048, 0.004), (0.066, 0.024))] for a in (52, 24, -4, -32, -60)], "chrome", t=0.003))
    for s in (-1, 1):
        for a in (30, -40):
            fork.append(tube(f"stay{s}{a}", (s * 0.069, FY + (gr - 0.02) * math.sin(math.radians(a)), R + (gr - 0.02) * math.cos(math.radians(a))), (s * 0.098, FY - 0.02, R + 0.07), 0.0045, "chrome", verts=8))
else:
    # High: the wheel comes up 15 cm under it.
    z0 = 0.945
    pts = ((FY - 0.36, z0 - 0.015, 0.06), (FY - 0.2, z0 + 0.012, 0.085), (FY + 0.04, z0 + 0.024, 0.095), (FY + 0.26, z0 - 0.002, 0.085), (FY + (0.46 if MX else 0.38), z0 - 0.055, 0.05))
    ff = sheet("front_fender", [[(x * w, y, z - drop) for x, drop in ((-1, 0.04), (-0.78, 0.008), (-0.25, 0.0), (0.25, 0.0), (0.78, 0.008), (1, 0.04))] for y, z, w in pts], "paint", t=0.004)
    steer.append(ff)
    for s in (-1, 1):
        steer.append(on_surface(plate(f"ff_stripe{s}", 0.018, 0.4, (s * 0.04, FY + 0.05, 1.05), (0, 0, 1), (0, 1, 0), "accent", r=0.004, t=0.001), ff, 0.0015))
steer_pivot(join("steer", steer), HEAD, RAKE)
steer_pivot(join("fork", fork), HEAD, RAKE)
if gaiter:   # its origin at the sleeves' upper end, its foot on the lower legs
    L = (HEAD + axis * 0.12 - V((0, FY, R))).length
    steer_pivot(join("gaiter", gaiter), HEAD + axis * (0.12 - 0.265 * L), RAKE)
    empty("gaiter_foot", HEAD + axis * (0.12 - 0.525 * L))

# Rider: seated, hands on the grips, boots on the pegs. The game poses the segments every
# frame (lean, crouch, stand up in the air) and turns them into a ragdoll in a crash.
build_rider(hip=(0, -0.38, 1.12), chest=(0, -0.08, 1.48), neck=(0, 0.0, 1.6), grips=grip_at,
            knees={s: (s * 0.2, 0.15, 0.9) for s in (-1, 1)}, feet={s: (s * 0.2, -0.12, 0.45) for s in (-1, 1)},
            number=NUM)

join("body", body)
reorigin(join("swingarm", swing), PIVOT)
reorigin(join("shock", shock), SHOCK_TOP)
empty("shock_foot", SHOCK_FOOT)
join_parts()
moto_wheel("wheel_f", (0, FY, R), R, 0.108, rim_r=0.274, rows=38, knob=0.013 if SCR else 0.015, disc=-0.058, disc_r=0.125)
moto_wheel("wheel_r", (0, RY, R), R, 0.134, rim_r=0.25, rows=36, knob=0.014 if SCR else 0.018, rear=True, disc=0.062, disc_r=0.11, sprocket=-0.13)
if MX:
    exhaust("fx_exhaust", p0.lerp(p1, 1.1), p1 - p0, 0.045)
elif RAID:
    exhaust("fx_exhaust", p0.lerp(p1, 1.08), p1 - p0, 0.05)
else:
    exhaust("fx_exhaust", (0.182, -0.855, 0.82), (0, -0.978, 0.21), 0.042)
export(os.path.abspath(out))
