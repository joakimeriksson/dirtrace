"""Shared modelling helpers for the Dirtrace vehicle scripts (run inside Blender).

Conventions: metres, Z up, the vehicle faces +Y (glTF export turns that into Godot's -Z),
ground at Z = 0. Wheels are separate objects named wheel_* with their origin at the hub;
anything under rider_* or fx_* is ignored by the game's chassis collider.

Materials are named by role (paint, metal, rust, rubber, chrome, glass, dark, leather, cloth,
skin, lamp, bone); the game swaps them for its own textured materials by name, so the colours
here are only for previews.
"""
import math

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROLES = {
    "paint": ((0.55, 0.32, 0.12, 1), 0.3, 0.55),
    "metal": ((0.32, 0.31, 0.3, 1), 0.85, 0.5),
    "rust": ((0.36, 0.17, 0.07, 1), 0.2, 0.9),
    "rubber": ((0.03, 0.028, 0.025, 1), 0.0, 0.92),
    "chrome": ((0.8, 0.8, 0.8, 1), 1.0, 0.18),
    "glass": ((0.1, 0.12, 0.12, 1), 0.0, 0.08),
    "dark": ((0.06, 0.055, 0.05, 1), 0.6, 0.6),
    "leather": ((0.16, 0.09, 0.05, 1), 0.0, 0.7),
    "cloth": ((0.3, 0.26, 0.2, 1), 0.0, 0.95),
    "skin": ((0.55, 0.38, 0.28, 1), 0.0, 0.6),
    "lamp": ((1.0, 0.85, 0.5, 1), 0.0, 0.3),
    "bone": ((0.85, 0.8, 0.68, 1), 0.0, 0.6),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for role, (col, metal, rough) in ROLES.items():
        m = bpy.data.materials.new(role)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        if role == "lamp":
            bsdf.inputs["Emission Color"].default_value = col
            bsdf.inputs["Emission Strength"].default_value = 4.0


def mat(role):
    return bpy.data.materials[role]


def _link(obj, parent=None):
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def mesh_obj(name, bm, role, parent=None, loc=(0, 0, 0), smooth_angle=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(role))
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    _link(obj, parent)
    if smooth_angle is not None:
        for p in me.polygons:
            p.use_smooth = True
        try:
            obj.modifiers.new("Smooth", "SMOOTH_BY_ANGLE")
        except Exception:
            pass
    return obj


def bevel(obj, width=0.02, segments=2, angle=40):
    m = obj.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.harden_normals = False
    return obj


def box(name, size, loc, role="paint", rot=(0, 0, 0), parent=None, bev=0.02, taper=None):
    """A bevelled box. `taper` (x, y) scales the top face, for wedges and sloped armour."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if taper and v.co.z > 0:
            v.co.x *= taper[0]
            v.co.y *= taper[1]
    obj = mesh_obj(name, bm, role, parent)
    obj.location = loc
    obj.rotation_euler = Euler(rot)
    if bev:
        bevel(obj, bev, 2)
    return obj


def cyl(name, radius, depth, loc, role="metal", rot=(0, 0, 0), parent=None, verts=24, bev=0.01, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=radius,
                          radius2=radius if r2 is None else r2, depth=depth)
    obj = mesh_obj(name, bm, role, parent, smooth_angle=30)
    obj.location = loc
    obj.rotation_euler = Euler(rot)
    if bev:
        bevel(obj, bev, 1, 50)
    return obj


def tube(name, p0, p1, radius=0.035, role="metal", parent=None, verts=10):
    """A straight pipe between two points: roll cages, frames, bull bars."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=radius, radius2=radius, depth=d.length)
    obj = mesh_obj(name, bm, role, parent, smooth_angle=60)
    obj.location = (p0 + p1) / 2
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


def bent_tube(name, points, radius=0.035, role="metal", parent=None, verts=10):
    """A pipe through several points (exhausts, cages with bends) as one mesh via a curve."""
    cu = bpy.data.curves.new(name + "_curve", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (p[0], p[1], p[2], 1)
    obj = bpy.data.objects.new(name, cu)
    _link(obj)
    obj.data.materials.append(mat(role))
    # Curves export as meshes when converted; do it now so joins and naming are simple.
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    obj.select_set(False)
    if parent is not None:
        obj.parent = parent
    return obj


def cone(name, r, depth, loc, rot=(0, 0, 0), role="chrome", parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=r, radius2=0.0, depth=depth)
    obj = mesh_obj(name, bm, role, parent)
    obj.location = loc
    obj.rotation_euler = Euler(rot)
    return obj


def spike(name, base, tip, r=0.04, role="chrome", parent=None):
    base, tip = Vector(base), Vector(tip)
    d = tip - base
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=r, radius2=0.002, depth=d.length)
    obj = mesh_obj(name, bm, role, parent)
    obj.location = (base + tip) / 2
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


def bolts(name, origin, axis_u, axis_v, nu, nv, spacing_u, spacing_v, normal, r=0.018, role="chrome", parent=None):
    """A grid of bolt heads on a plate: rows along axis_u, columns along axis_v."""
    objs = []
    o = Vector(origin)
    u = Vector(axis_u).normalized()
    v = Vector(axis_v).normalized()
    n = Vector(normal).normalized()
    for i in range(nu):
        for j in range(nv):
            p = o + u * (i - (nu - 1) / 2) * spacing_u + v * (j - (nv - 1) / 2) * spacing_v + n * 0.005
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r, radius2=r * 0.7, depth=0.015)
            ob = mesh_obj(f"{name}_{i}_{j}", bm, role)
            ob.location = p
            ob.rotation_euler = n.to_track_quat("Z", "Y").to_euler()
            objs.append(ob)
    return join(name, objs, parent)


def join(name, objs, parent=None):
    """Join objects into one (modifiers applied first so bevels survive)."""
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=m.name)
            except Exception:
                o.modifiers.remove(m)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    out = bpy.context.view_layer.objects.active
    out.name = name
    out.select_set(False)
    if parent is not None:
        mw = out.matrix_world.copy()
        out.parent = parent
        out.matrix_world = mw
    return out


def wheel(name, center, radius, width, knobs=22, rim_role="metal", spokes=6, parent=None, deep_dish=False):
    """A knobbly off-road tyre on a steel rim, as one object with its origin at the hub.
    The axle runs along X."""
    parts = []
    # Tyre: a lathe profile (rounded square section) swept round the axle.
    bm = bmesh.new()
    prof = []
    rr = radius
    inner = radius * 0.62
    hw = width / 2
    shoulder = width * 0.18
    for a in range(0, 91, 15):
        t = math.radians(a)
        prof.append((hw - shoulder + shoulder * math.sin(t), rr - shoulder + shoulder * math.cos(t)))
    prof = [(hw, inner)] + prof[::-1]
    prof = prof + [(-x, z) for (x, z) in prof[::-1]]
    segs = 48
    rings = []
    for s in range(segs):
        ang = 2 * math.pi * s / segs
        ring = []
        for (x, rz) in prof:
            ring.append(bm.verts.new((x, rz * math.cos(ang), rz * math.sin(ang))))
        rings.append(ring)
    for s in range(segs):
        a = rings[s]
        b = rings[(s + 1) % segs]
        for k in range(len(prof) - 1):
            bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tyre = mesh_obj(name + "_tyre", bm, "rubber", smooth_angle=40)
    parts.append(tyre)
    # Knobs: chunky blocks in two staggered rows round the tread.
    for i in range(knobs):
        ang = 2 * math.pi * i / knobs
        for row, off in ((0, -width * 0.22), (1, width * 0.22)):
            a2 = ang + (math.pi / knobs if row else 0)
            kb = box(f"{name}_k{i}_{row}", (width * 0.36, radius * 0.22, radius * 0.09), (0, 0, 0), "rubber", bev=0.008)
            kb.location = (off, (rr + radius * 0.02) * math.cos(a2), (rr + radius * 0.02) * math.sin(a2))
            kb.rotation_euler = Euler((a2 - math.pi / 2, 0, 0))
            parts.append(kb)
        # Shoulder lugs.
        for side in (-1, 1):
            lb = box(f"{name}_l{i}_{side}", (width * 0.12, radius * 0.16, radius * 0.18), (0, 0, 0), "rubber", bev=0.006)
            lb.location = (side * (hw - width * 0.02), (rr - radius * 0.1) * math.cos(ang + 0.07), (rr - radius * 0.1) * math.sin(ang + 0.07))
            lb.rotation_euler = Euler((ang + 0.07 - math.pi / 2, 0, 0))
            parts.append(lb)
    # Rim: a dished steel wheel with a hub and bolts.
    dish = width * (0.35 if deep_dish else 0.2)
    rim = cyl(name + "_rim", inner * 1.02, width * 0.9, (0, 0, 0), rim_role, rot=(0, math.pi / 2, 0), verts=32)
    parts.append(rim)
    for side in (-1, 1):
        face = cyl(f"{name}_face{side}", inner * 0.95, 0.02, (side * (hw * 0.95 - dish), 0, 0), "rust", rot=(0, math.pi / 2, 0), verts=32)
        parts.append(face)
        hub = cyl(f"{name}_hub{side}", inner * 0.32, 0.12, (side * (hw * 0.95 - dish + 0.03), 0, 0), "dark", rot=(0, math.pi / 2, 0), verts=12)
        parts.append(hub)
        for b in range(spokes):
            ang = 2 * math.pi * b / spokes
            hole = cyl(f"{name}_h{side}_{b}", inner * 0.12, 0.04, (side * (hw * 0.95 - dish + 0.01), inner * 0.6 * math.cos(ang), inner * 0.6 * math.sin(ang)), "dark", rot=(0, math.pi / 2, 0), verts=10)
            parts.append(hole)
            nut = cyl(f"{name}_n{side}_{b}", 0.022, 0.05, (side * (hw * 0.95 - dish + 0.06), inner * 0.22 * math.cos(ang + 0.5), inner * 0.22 * math.sin(ang + 0.5)), "chrome", rot=(0, math.pi / 2, 0), verts=6, bev=0)
            parts.append(nut)
    w = join(name, parts)
    w.location = center
    if parent is not None:
        w.parent = parent
    return w


def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    _link(e, parent)
    return e


def export(path):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_extras=False,
        export_materials="EXPORT",
    )
    print("exported", path)


def ball(name, r, loc, role="leather", parent=None, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    obj = mesh_obj(name, bm, role, parent, smooth_angle=80)
    obj.location = loc
    return obj


def limb(name, a, b, r0, r1, role="leather"):
    """A tapered capsule between two joints: arms, legs, a torso."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=r0, radius2=r1, depth=d.length)
    obj = mesh_obj(name, bm, role, smooth_angle=80)
    obj.location = (a + b) / 2
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return [obj, ball(name + "_j0", r0, a, role), ball(name + "_j1", r1, b, role)]


# Detachable parts: grouped here instead of into the body, each group exported as its own
# object named part_<name>. In a crash the game knocks these off and throws them around.
PARTS = {}


def part(name, obj):
    PARTS.setdefault(name, []).append(obj)
    return obj


def join_parts():
    for name, objs in PARTS.items():
        join("part_" + name, objs)


def reorigin(obj, at):
    """Bake the object's transform into its mesh and put its origin at `at`, unrotated."""
    at = Vector(at)
    obj.data.transform(Matrix.Translation(-at) @ obj.matrix_world)
    obj.matrix_world = Matrix.Translation(at)
    return obj


def segment(name, a, b, r0, r1, role, extra=()):
    """A limb from joint a to joint b as one object whose origin is a."""
    objs = limb(name + "_m", a, b, r0, r1, role) + list(extra)
    return reorigin(join(name, objs), a)


def build_rider(hip, chest, neck, grips, knees, feet, helmet_role="paint"):
    """A seated rider as separate body segments, each with its origin at the joint it hangs
    from, plus empties at the hands and feet, named the way the game's RiderRig expects:
      rider_torso   hip -> neck          rider_head     neck
      rider_upper_* shoulder -> elbow    rider_fore_*   elbow -> rider_grip_*
      rider_thigh_* hip -> knee          rider_shin_*   knee -> rider_foot_*
    `grips`, `knees` and `feet` map the side (-1 left, +1 right) to a point."""
    hip, chest, neck = Vector(hip), Vector(chest), Vector(neck)
    pads = []
    for s in (-1, 1):
        shoulder = chest + Vector((s * 0.19, 0.0, 0.02))
        pads.append(ball(f"rider_pad{s}", 0.1, shoulder + Vector((0, 0, 0.05)), "rust", scale=(1.1, 1, 0.6)))
    segment("rider_torso", hip, neck - Vector((0, 0.02, 0.05)), 0.17, 0.2, "leather", pads)
    head_parts = [
        ball("rider_helmet", 0.15, neck + Vector((0, 0.06, 0.14)), helmet_role, scale=(0.95, 1.1, 1.0)),
        box("rider_visor", (0.2, 0.06, 0.07), neck + Vector((0, 0.2, 0.13)), "glass", bev=0.02),
        box("rider_goggles", (0.24, 0.05, 0.06), neck + Vector((0, 0.19, 0.2)), "chrome", bev=0.015),
    ]
    reorigin(join("rider_head", head_parts), neck)
    for s in (-1, 1):
        side = "l" if s < 0 else "r"
        shoulder = chest + Vector((s * 0.19, 0.0, 0.02))
        grip = Vector(grips[s])
        elbow = shoulder.lerp(grip, 0.5) + Vector((s * 0.1, -0.06, -0.08))
        segment(f"rider_upper_{side}", shoulder, elbow, 0.07, 0.06, "leather")
        segment(f"rider_fore_{side}", elbow, grip, 0.06, 0.05, "leather", [ball(f"rider_glove{s}", 0.055, grip, "dark")])
        empty(f"rider_grip_{side}", grip)
        knee = Vector(knees[s])
        foot = Vector(feet[s])
        segment(f"rider_thigh_{side}", hip + Vector((s * 0.12, 0, -0.03)), knee, 0.1, 0.08, "cloth")
        segment(f"rider_shin_{side}", knee, foot + Vector((0, 0, 0.08)), 0.08, 0.07, "cloth",
                [box(f"rider_boot{s}", (0.11, 0.24, 0.12), foot + Vector((0, 0.04, 0.03)), "dark", bev=0.03)])
        empty(f"rider_foot_{side}", foot + Vector((0, 0, 0.08)))


def steer_pivot(obj, at, rake):
    """Re-origin a steering group on its pivot `at`, with its local Z up the steering axis
    (tilted back by `rake` radians), so the game can turn it about its own Y axis."""
    pivot = Matrix.Translation(Vector(at)) @ Matrix.Rotation(rake, 4, "X")
    obj.data.transform(pivot.inverted() @ obj.matrix_world)
    obj.matrix_world = pivot
    return obj
