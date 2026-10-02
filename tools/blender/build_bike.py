"""BONESHAKER: a stripped two-stroke dirt bike with a skull on the number board, a rattling
expansion chamber, and a goggled rider in a leather jacket.

    blender -b -P tools/blender/build_bike.py -- models/vehicles/bike.glb
"""
import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "models/vehicles/bike.glb"
reset()

R = 0.36
FY = 0.78    # front axle
RY = -0.72   # rear axle
HEAD = Vector((0, 0.5, 1.0))   # steering head
RAKE = math.radians(26)
body = []

# Frame: backbone, down tubes, sub-frame, swingarm.
body.append(bent_tube("backbone", [HEAD, (0, 0.2, 0.98), (0, -0.2, 0.88)], 0.035, "dark"))
for s in (-1, 1):
    body.append(bent_tube(f"downtube{s}", [HEAD - Vector((0, 0.02, 0.08)), (s * 0.06, 0.38, 0.55), (s * 0.08, 0.12, 0.32), (s * 0.08, -0.2, 0.36), (s * 0.08, -0.2, 0.88)], 0.03, "dark"))
    body.append(tube(f"subframe{s}", (s * 0.08, -0.2, 0.86), (s * 0.08, -0.75, 0.98), 0.022, "dark"))
    body.append(tube(f"swingarm{s}", (s * 0.09, -0.12, 0.42), (s * 0.1, RY, R), 0.03, "metal"))
    body.append(cyl(f"peg{s}", 0.025, 0.14, (s * 0.2, -0.12, 0.38), "dark", rot=(0, math.pi / 2, 0), verts=8))
body.append(cyl("shock", 0.05, 0.42, (0, -0.32, 0.65), "chrome", rot=(math.radians(-35), 0, 0), verts=12))

# Engine: a finned single with a chunky crankcase.
body.append(box("crankcase", (0.22, 0.38, 0.28), (0, 0.12, 0.42), "dark", bev=0.03))
body.append(box("cylinder", (0.16, 0.16, 0.24), (0, 0.22, 0.66), "metal", rot=(math.radians(15), 0, 0), bev=0.02))
for k in range(5):
    body.append(box(f"fin{k}", (0.24, 0.22, 0.012), (0, 0.24 - k * 0.01, 0.6 + k * 0.035), "metal", rot=(math.radians(15), 0, 0), bev=0))
body.append(cyl("clutch", 0.11, 0.05, (0.13, 0.08, 0.42), "chrome", rot=(0, math.pi / 2, 0), verts=20))
# Expansion chamber: out the front, fat belly under the frame, up to a silencer by the seat.
part("pipe", bent_tube("pipe_head", [(0, 0.32, 0.66), (0.05, 0.42, 0.58), (0.12, 0.38, 0.4)], 0.035, "rust"))
part("pipe", bent_tube("pipe_belly", [(0.12, 0.38, 0.4), (0.16, 0.15, 0.32), (0.18, -0.15, 0.5), (0.18, -0.4, 0.78)], 0.065, "rust"))
part("pipe", cyl("silencer", 0.06, 0.38, (0.18, -0.58, 0.86), "chrome", rot=(math.radians(-70), 0, 0), verts=14))

# Tank, seat, side plates, fenders.
tank = box("tank", (0.3, 0.46, 0.22), (0, 0.2, 1.0), "paint", taper=(0.75, 0.9), bev=0.07)
part("tank", tank)
part("tank", cyl("tank_cap", 0.04, 0.03, (0, 0.26, 1.12), "chrome", verts=10))
part("seat", box("seat", (0.24, 0.7, 0.09), (0, -0.33, 1.0), "leather", bev=0.035))
for s in (-1, 1):
    part(f"sideplate_{'l' if s < 0 else 'r'}", box(f("sideplate{s}") if False else f"sideplate{s}", (0.03, 0.34, 0.24), (s * 0.13, -0.42, 0.88), "paint", bev=0.015))
part("rear_fender", box("rear_fender", (0.16, 0.55, 0.025), (0, -0.85, 1.0), "rust", rot=(math.radians(14), 0, 0), bev=0.008))
part("rear_fender", box("plate", (0.16, 0.02, 0.12), (0, -1.1, 0.92), "rust", bev=0.004))
part("rear_fender", cyl("taillamp", 0.035, 0.03, (0, -1.08, 1.0), "lamp", rot=(math.pi / 2, 0, 0), bev=0))

# Steering: forks, bars, number board, front fender, all on a raked axis about the head.
steer = []
axis = Vector((0, -math.sin(RAKE), math.cos(RAKE)))
for s in (-1, 1):
    top = HEAD + Vector((s * 0.09, 0, 0)) + axis * 0.12
    bottom = Vector((s * 0.09, FY, R))
    steer.append(tube(f"stanchion{s}", top, top.lerp(bottom, 0.55), 0.03, "chrome"))
    steer.append(tube(f"slider{s}", top.lerp(bottom, 0.5), bottom, 0.042, "dark"))
steer.append(box("triple_top", (0.26, 0.08, 0.04), HEAD + axis * 0.12, "metal", bev=0.01))
steer.append(box("triple_bot", (0.26, 0.08, 0.04), HEAD - axis * 0.05, "metal", bev=0.01))
bar_c = HEAD + axis * 0.2 + Vector((0, -0.06, 0))
steer.append(bent_tube("bars", [bar_c + Vector((-0.38, -0.08, 0.06)), bar_c + Vector((-0.2, 0, 0.02)), bar_c + Vector((0.2, 0, 0.02)), bar_c + Vector((0.38, -0.08, 0.06))], 0.016, "chrome"))
for s in (-1, 1):
    steer.append(cyl(f"grip{s}", 0.022, 0.13, bar_c + Vector((s * 0.34, -0.07, 0.055)), "rubber", rot=(0, math.pi / 2, math.radians(s * 12)), verts=10))
board = box("number_board", (0.3, 0.03, 0.26), HEAD + axis * 0.02 + Vector((0, 0.12, 0)), "paint", rot=(math.radians(-RAKE * 57.3), 0, 0), bev=0.02)
steer.append(board)
steer.append(ball("skull", 0.07, HEAD + axis * 0.02 + Vector((0, 0.15, 0)), "bone", scale=(1, 0.8, 1.05)))
steer.append(cyl("headlamp", 0.06, 0.05, HEAD + Vector((0, 0.15, -0.12)), "lamp", rot=(math.pi / 2, 0, 0), verts=14, bev=0))
steer.append(box("front_fender", (0.14, 0.5, 0.02), (0, FY + 0.02, R * 2 + 0.06), "rust", rot=(math.radians(-6), 0, 0), bev=0.006))
steer_obj = join("steer", steer)
# Re-origin the steering group on the head, with its local Z up the fork axis, so the game
# can turn it about its own Y (Blender Z) axis.
pivot = Matrix.Translation(HEAD) @ Matrix.Rotation(RAKE, 4, "X")
steer_obj.data.transform(pivot.inverted())
steer_obj.matrix_world = pivot

# Rider: seated, leaning in, hands on the grips, boots on the pegs. Built as separate body
# segments, each with its origin at the joint it hangs from, plus empties at the hands and
# feet: the game poses them every frame (lean, crouch, stand up in the air) and turns them
# into a jointed ragdoll in a crash.
#   rider_torso   hip -> neck          rider_head     neck
#   rider_upper_* shoulder -> elbow    rider_fore_*   elbow -> rider_grip_*
#   rider_thigh_* hip -> knee          rider_shin_*   knee -> rider_foot_*


def segment(name, a, b, r0, r1, role, extra=()):
    """A limb from joint a to joint b as one object whose origin is a."""
    objs = limb(name + "_m", a, b, r0, r1, role) + list(extra)
    return reorigin(join(name, objs), a)


def reorigin(obj, at):
    """Bake the object's transform into its mesh and put its origin at `at`, unrotated."""
    at = Vector(at)
    obj.data.transform(Matrix.Translation(-at) @ obj.matrix_world)
    obj.matrix_world = Matrix.Translation(at)
    return obj


hip = Vector((0, -0.38, 1.12))
chest = Vector((0, -0.08, 1.48))
neck = Vector((0, 0.0, 1.6))
pads = []
for s in (-1, 1):
    shoulder = chest + Vector((s * 0.19, 0.0, 0.02))
    pads.append(ball(f"rider_pad{s}", 0.1, shoulder + Vector((0, 0, 0.05)), "rust", scale=(1.1, 1, 0.6)))
segment("rider_torso", hip, neck - Vector((0, 0.02, 0.05)), 0.17, 0.2, "leather", pads)
head_parts = [
    ball("rider_helmet", 0.15, neck + Vector((0, 0.06, 0.14)), "paint", scale=(0.95, 1.1, 1.0)),
    box("rider_visor", (0.2, 0.06, 0.07), neck + Vector((0, 0.2, 0.13)), "glass", bev=0.02),
    box("rider_goggles", (0.24, 0.05, 0.06), neck + Vector((0, 0.19, 0.2)), "chrome", bev=0.015),
]
reorigin(join("rider_head", head_parts), neck)
for s in (-1, 1):
    side = "l" if s < 0 else "r"
    shoulder = chest + Vector((s * 0.19, 0.0, 0.02))
    grip = bar_c + Vector((s * 0.34, -0.07, 0.055))
    elbow = shoulder.lerp(grip, 0.5) + Vector((s * 0.1, -0.06, -0.08))
    segment(f"rider_upper_{side}", shoulder, elbow, 0.07, 0.06, "leather")
    segment(f"rider_fore_{side}", elbow, grip, 0.06, 0.05, "leather", [ball(f"rider_glove{s}", 0.055, grip, "dark")])
    empty(f"rider_grip_{side}", grip)
    knee = Vector((s * 0.2, 0.15, 0.9))
    foot = Vector((s * 0.2, -0.12, 0.45))
    segment(f"rider_thigh_{side}", hip + Vector((s * 0.12, 0, -0.03)), knee, 0.1, 0.08, "cloth")
    segment(f"rider_shin_{side}", knee, foot + Vector((0, 0, 0.08)), 0.08, 0.07, "cloth",
            [box(f"rider_boot{s}", (0.11, 0.24, 0.12), foot + Vector((0, 0.04, 0.03)), "dark", bev=0.03)])
    empty(f"rider_foot_{side}", foot + Vector((0, 0, 0.08)))

join("body", body)
join_parts()
wheel("wheel_f", (0, FY, R), R, 0.16, knobs=20, spokes=0)
wheel("wheel_r", (0, RY, R), R, 0.2, knobs=20, spokes=0)
empty("fx_exhaust", (0.18, -0.78, 0.94))
export(os.path.abspath(out))
