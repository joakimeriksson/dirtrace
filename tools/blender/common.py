"""Shared modelling helpers for the Dirtrace vehicle scripts (run inside Blender).

Conventions: metres, Z up, the vehicle faces +Y (glTF export turns that into Godot's -Z),
ground at Z = 0. Wheels are separate objects named wheel_* with their origin at the hub;
anything under rider_* or fx_* is ignored by the game's chassis collider.

Materials are named by role (paint, accent, metal, rust, rubber, chrome, alloy, gunmetal,
glass, dark, plastic, white, black, gold, leather, cloth, skin, lamp, taillamp, amber, bone); the
game swaps them for its own materials by name (scripts/vehicle_materials.gd), so the colours here
are only for previews. `paint` is the racer's colour and `accent` a contrasting livery colour
the game derives from it.
"""
import math
import os

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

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
    "accent": ((0.9, 0.75, 0.1, 1), 0.2, 0.45),
    "white": ((0.86, 0.85, 0.82, 1), 0.0, 0.4),
    "black": ((0.025, 0.025, 0.028, 1), 0.0, 0.45),
    "plastic": ((0.05, 0.05, 0.055, 1), 0.0, 0.6),
    "alloy": ((0.78, 0.78, 0.8, 1), 1.0, 0.32),
    "gunmetal": ((0.12, 0.12, 0.13, 1), 0.9, 0.4),
    "gold": ((0.85, 0.6, 0.2, 1), 1.0, 0.3),
    "taillamp": ((1.0, 0.08, 0.04, 1), 0.0, 0.3),
    "amber": ((1.0, 0.55, 0.05, 1), 0.0, 0.3),
    # Race kit (see people.py).
    "jersey": ((0.55, 0.12, 0.08, 1), 0.0, 0.95),
    "jersey2": ((0.1, 0.4, 0.45, 1), 0.0, 0.95),
    "pants": ((0.45, 0.44, 0.42, 1), 0.0, 0.95),
    "kit_black": ((0.03, 0.03, 0.032, 1), 0.0, 0.9),
    "glove": ((0.06, 0.06, 0.065, 1), 0.0, 0.9),
    "boot": ((0.5, 0.49, 0.47, 1), 0.0, 0.6),
    "boot2": ((0.08, 0.08, 0.085, 1), 0.0, 0.6),
    "helmet": ((0.8, 0.8, 0.78, 1), 0.0, 0.4),
    "helmet2": ((0.55, 0.12, 0.08, 1), 0.0, 0.4),
    "strap": ((0.1, 0.4, 0.45, 1), 0.0, 0.85),
    "goggle": ((0.3, 0.12, 0.02, 1), 0.8, 0.08),
}
EMISSIVE = ("lamp", "taillamp", "amber")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for role, (col, metal, rough) in ROLES.items():
        m = bpy.data.materials.new(role)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        if role in EMISSIVE:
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
        smooth_by_angle(me, smooth_angle)
    return obj


def smooth_by_angle(me, angle):
    """Smooth shading with hard edges past `angle` degrees (caps stay flat, sides round)."""
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(angle))


def bm_bevel(bm, width, segments=2, angle=40):
    """Bevel the edges sharper than `angle` degrees in place (before shading by angle)."""
    if not width:
        return
    edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0.0) > math.radians(angle)]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=width, offset_type="OFFSET", segments=segments,
                        profile=0.5, affect="EDGES", clamp_overlap=True)


def box(name, size, loc, role="paint", rot=(0, 0, 0), parent=None, bev=0.02, taper=None, seg=2):
    """A bevelled box. `taper` (x, y) scales the top face, for wedges and sloped panels."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if taper and v.co.z > 0:
            v.co.x *= taper[0]
            v.co.y *= taper[1]
    if bev:
        bm_bevel(bm, min(bev, min(size) * 0.45), seg)
    obj = mesh_obj(name, bm, role, parent, smooth_angle=35 if bev else None)
    obj.location = loc
    obj.rotation_euler = Euler(rot)
    return obj


def cyl(name, radius, depth, loc, role="metal", rot=(0, 0, 0), parent=None, verts=24, bev=0.01, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=radius,
                          radius2=radius if r2 is None else r2, depth=depth)
    if bev:
        bm_bevel(bm, min(bev, depth * 0.45, radius * 0.45), 1, 50)
    obj = mesh_obj(name, bm, role, parent, smooth_angle=30)
    obj.location = loc
    obj.rotation_euler = Euler(rot)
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


def bent_tube(name, points, radius=0.035, role="metal", parent=None, verts=10, res=3, smooth=False):
    """A pipe through several points (exhausts, cages with bends) as one mesh via a curve."""
    cu = bpy.data.curves.new(name + "_curve", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = res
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
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    if parent is not None:
        obj.parent = parent
    return obj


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


def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    _link(e, parent)
    return e


def exhaust(name, mouth, direction, radius):
    """Marks a pipe's mouth for the flame: the empty's Z (Y in the game) points out of the pipe,
    and its scale is the pipe's radius in metres."""
    e = empty(name, mouth)
    e.rotation_mode = "QUATERNION"
    e.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized())
    e.scale = (radius, radius, radius)
    return e


KIT = {"jersey", "jersey2", "pants", "kit_black", "glove", "boot", "boot2", "helmet", "helmet2", "strap", "goggle", "skin", "cloth", "leather"}


def _finer(me, longest):
    """Split long edges so there is metal in the middle of a panel to bend."""
    bm = bmesh.new()
    bm.from_mesh(me)
    for _ in range(3):
        edges = [e for e in bm.edges if e.calc_length() > longest]
        if not edges:
            break
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(me)
    bm.free()


def add_dents(longest=0.24):
    """Gives the body and its parts five shape keys, dent_front, _rear, _left, _right and _roof: how
    the vehicle looks crushed from that side. They are one bend of the space the vehicle stands in,
    so panels that touch stay together. The game mixes them by where the knocks land."""
    objs = [o for o in bpy.data.objects if o.type == "MESH" and (o.name == "body" or o.name.startswith("part_"))]
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs if "aerial" not in o.name for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    size, mid = hi - lo, (hi + lo) / 2

    def crushed(p, side):
        slow = noise.noise(p * 1.3 + Vector((3.1, 0, 7.7)))              # -1..1, broad
        fold = noise.noise_vector(p * 3.4) + noise.noise_vector(p * 8.0) * 0.4
        up = max(0.0, min(1.0, (p.z - lo.z) / size.z))
        d = Vector((0, 0, 0))
        if side in ("front", "rear"):
            f = 1.0 if side == "front" else -1.0
            deep = size.y * 0.34
            s = max(0.0, 1.0 - (hi.y - p.y if f > 0 else p.y - lo.y) / deep)
            d.y = -f * deep * 0.46 * s ** 1.3 * (0.85 + 0.45 * slow)
            d.z = size.z * 0.34 * s * (1.0 - s) * up * (1.2 + slow) - 0.07 * s * s    # the bonnet tents up, the nose drops
            d.x = 0.10 * s * slow
        elif side in ("left", "right"):
            f = 1.0 if side == "right" else -1.0
            deep = size.x * 0.42
            s = max(0.0, 1.0 - (hi.x - p.x if f > 0 else p.x - lo.x) / deep)
            along = math.exp(-((p.y - mid.y) / (size.y * 0.36)) ** 2)
            d.x = -f * deep * 0.44 * s ** 1.2 * along * (0.9 + 0.5 * slow)
            d.z = 0.06 * s * slow * along
            s *= along
        else:
            s = max(0.0, (up - 0.42) / 0.58)
            d.z = -size.z * 0.24 * s * (0.95 + 0.6 * slow)
            d.x = size.x * 0.07 * s
        return d + fold * 0.075 * min(s * 1.6, 1.0)

    for o in objs:
        for m in list(o.modifiers):
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=m.name)
        me = o.data
        _finer(me, longest)
        soft = set()        # the driver doesn't fold like sheet metal
        for f in me.polygons:
            if me.materials[f.material_index].name.split(".")[0] in KIT:
                soft.update(f.vertices)
        o.shape_key_add(name="Basis", from_mix=False)
        m, inv = o.matrix_world, o.matrix_world.inverted().to_3x3()
        world = [m @ v.co for v in me.vertices]
        for side in ("front", "rear", "left", "right", "roof"):
            key = o.shape_key_add(name="dent_" + side, from_mix=False)
            for i, p in enumerate(world):
                if i not in soft:
                    key.data[i].co = me.vertices[i].co + inv @ crushed(p, side)
            key.value = 0.0


def bake_wear(reach=0.32, rays=12):
    """Bakes how sheltered (red: 1 open, 0 buried) and how exposed (green: 0 on a sharp outer edge,
    1 elsewhere) each vertex is into its colour. The game's materials put grime in the first and
    chips and rub marks on the second (shaders/worn_surface.gdshader)."""
    from mathutils.bvhtree import BVHTree
    bpy.context.view_layer.update()
    groups = {}
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.data.polygons:
            continue
        key = o.name if o.name.startswith("wheel") else "rider" if o.name.startswith("rider") else "body"
        groups.setdefault(key, []).append(o)
    g = math.pi * (3 - math.sqrt(5))
    dirs = []
    for k in range(rays):   # cosine-ish spread over the hemisphere about +Z
        z = math.sqrt(1 - (k + 0.5) / rays * 0.97)
        q = math.sqrt(1 - z * z)
        dirs.append((q * math.cos(k * g), q * math.sin(k * g), z))
    for objs in groups.values():
        verts, polys, base = [], [], 0
        for o in objs:
            m = o.matrix_world
            verts += [m @ v.co for v in o.data.vertices]
            polys += [[base + i for i in p.vertices] for p in o.data.polygons]
            base += len(o.data.vertices)
        tree = BVHTree.FromPolygons(verts, polys)
        base = 0
        for o in objs:
            me = o.data
            n3 = o.matrix_world.to_3x3().inverted().transposed()
            convex, count = [0.0] * len(me.vertices), [0] * len(me.vertices)
            for e in me.edges:
                a, b = e.vertices
                d = (me.vertices[a].co - me.vertices[b].co).normalized()
                convex[a] += me.vertices[a].normal.dot(d)
                convex[b] -= me.vertices[b].normal.dot(d)
                count[a] += 1
                count[b] += 1
            col = me.color_attributes.new(name="wear", type="FLOAT_COLOR", domain="POINT")
            for i, v in enumerate(me.vertices):
                n = (n3 @ v.normal).normalized()
                t = n.orthogonal().normalized()
                bt = n.cross(t)
                at = verts[base + i] + n * 0.003
                hit = 0.0
                for (x, y, z) in dirs:
                    d = tree.ray_cast(at, t * x + bt * y + n * z, reach)[3]
                    if d is not None:
                        hit += 1.0 - d / reach * 0.6
                ao = max(0.0, 1.0 - hit / rays)
                edge = min(1.0, max(0.0, (convex[i] / max(count[i], 1) - 0.14) / 0.34))
                col.data[i].color = (ao, 1.0 - edge, 1.0, 1.0)
            me.color_attributes.active_color = col
            base += len(me.vertices)


def export(path):
    add_dents()
    bake_wear()
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_apply=False,      # shape keys don't survive it; add_dents applied what mattered
        export_morph=True,
        export_morph_normal=True,
        export_yup=True,
        export_extras=False,
        export_animations=False,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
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


def build_rider(hip, chest, neck, grips, knees, feet, number=None):
    """A seated rider in motocross kit as separate body segments, each with its origin at the
    joint it hangs from, plus empties at the hands and feet, named the way the game's RiderRig
    expects:
      rider_torso   hip -> neck          rider_head     neck
      rider_upper_* shoulder -> elbow    rider_fore_*   elbow -> rider_grip_*
      rider_thigh_* hip -> knee          rider_shin_*   knee -> rider_foot_*
    `grips`, `knees` and `feet` map the side (-1 left, +1 right) to a point. `number` is printed
    on the jersey's back, where the chase camera sees it."""
    import people
    people.rider(hip, chest, neck, grips, knees, feet, number)


def steer_pivot(obj, at, rake):
    """Re-origin a steering group on its pivot `at`, with its local Z up the steering axis
    (tilted back by `rake` radians), so the game can turn it about its own Y axis."""
    pivot = Matrix.Translation(Vector(at)) @ Matrix.Rotation(rake, 4, "X")
    obj.data.transform(pivot.inverted() @ obj.matrix_world)
    obj.matrix_world = pivot
    return obj


# ---------------------------------------------------------------------------------------------
# Crafted-model kit: lofted body shells, detailed wheels, lamps, coilovers, livery decals and a
# seated driver. Everything is plain geometry with role materials (the models carry no UVs).

FONT_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts", "Oswald.ttf")


def basis(normal, up=(0, 0, 1)):
    """Rotation whose local Z is `normal` and local Y points as near `up` as it can: lays a
    flat decal, lamp or plate (built facing +Z) onto a surface."""
    z = Vector(normal).normalized()
    u = Vector(up)
    if abs(u.normalized().dot(z)) > 0.98:
        u = Vector((0, 1, 0)) if abs(z.y) < 0.9 else Vector((0, 0, 1))
    x = u.cross(z).normalized()
    y = z.cross(x).normalized()
    return Matrix((x, y, z)).transposed()


def orient(obj, loc, normal, up=(0, 0, 1)):
    obj.matrix_world = Matrix.Translation(Vector(loc)) @ basis(normal, up).to_4x4()
    return obj


def _rrect(hwb, hwt, zb, zt, rb, rt, n=3):
    """Cross-section ring: a trapezoid with rounded corners (bottom half-width hwb at zb, top
    half-width hwt at zt, corner radii rb and rt), as (x, z) points going round."""
    h = zt - zb
    rb = max(min(rb, hwb * 0.98, h * 0.49), 0.004)
    rt = max(min(rt, hwt * 0.98, h * 0.49), 0.004)
    pts = []
    for (cx, cz), r, a0, a1 in (((hwb - rb, zb + rb), rb, -90, 0), ((hwt - rt, zt - rt), rt, 0, 90),
                                ((-hwt + rt, zt - rt), rt, 90, 180), ((-hwb + rb, zb + rb), rb, 180, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * k / n)
            pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    return pts


class Shell:
    """A body panel lofted along Y through stations (y, hwb, hwt, zb, zt, rb, rt): a rounded
    trapezoid at each, skinned between. Keeps its stations so decals and seams can be laid on
    its sides (side_x) and top (top_z)."""

    def __init__(self, name, stations, role="paint", n=3, parent=None, smooth=32, x=0.0, fine=0):
        self.st = sorted(stations, key=lambda s: s[0])
        if fine:   # ease between the stations instead of folding at them
            from people import _ease
            m = (len(self.st) - 1) * fine
            self.st = [tuple(_ease(self.st, k / m)) for k in range(m + 1)]
        self.x = x
        bm = bmesh.new()
        rings = [[bm.verts.new((x + px, st[0], pz)) for (px, pz) in _rrect(*st[1:], n=n)] for st in self.st]
        m = len(rings[0])
        for a, b in zip(rings, rings[1:]):
            for k in range(m):
                bm.faces.new((a[k], a[(k + 1) % m], b[(k + 1) % m], b[k]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self.obj = mesh_obj(name, bm, role, parent, smooth_angle=smooth)

    def at(self, y):
        st = self.st
        if y <= st[0][0]:
            return st[0]
        for a, b in zip(st, st[1:]):
            if y <= b[0]:
                t = (y - a[0]) / max(b[0] - a[0], 1e-6)
                return tuple(a[i] + (b[i] - a[i]) * t for i in range(7))
        return st[-1]

    def side_x(self, y, z):
        _, hwb, hwt, zb, zt, _, _ = self.at(y)
        t = min(max((z - zb) / max(zt - zb, 1e-6), 0.0), 1.0)
        return hwb + (hwt - hwb) * t

    def side_normal(self, y, s):
        """Outward normal of the flat side at y on side s (tilted by the tumblehome)."""
        _, hwb, hwt, zb, zt, _, _ = self.at(y)
        return Vector((s * (zt - zb), 0, -(hwt - hwb))).normalized()

    def top_z(self, y):
        return self.at(y)[4]


def sheet(name, grid, role="paint", t=0.007, nu=7, nv=5, smooth=50, mirror=1):
    """A moulded or pressed panel: a smooth surface through a grid of points (rows of columns),
    `t` metres thick with its own rim. `mirror` -1 puts it on the other side of the vehicle."""
    from people import _ease
    rows = [[Vector(p) for p in row] for row in grid]
    mu, mv = (len(rows) - 1) * nu, (len(rows[0]) - 1) * nv
    lines = [[_ease(row, k / mv) for k in range(mv + 1)] for row in rows]
    pts = [[Vector(_ease([ln[k] for ln in lines], j / mu)) for k in range(mv + 1)] for j in range(mu + 1)]
    if mirror < 0:
        t = -t   # the thickness goes inward on both sides
        pts = [[Vector((-q.x, q.y, q.z)) for q in row] for row in pts]
    bm = bmesh.new()
    front = [[bm.verts.new(q) for q in row] for row in pts]
    back = []
    for j in range(mu + 1):
        row = []
        for k in range(mv + 1):
            du = pts[min(j + 1, mu)][k] - pts[max(j - 1, 0)][k]
            dv = pts[j][min(k + 1, mv)] - pts[j][max(k - 1, 0)]
            row.append(bm.verts.new(pts[j][k] - du.cross(dv).normalized() * t))
        back.append(row)
    for j in range(mu):
        for k in range(mv):
            bm.faces.new((front[j][k], front[j][k + 1], front[j + 1][k + 1], front[j + 1][k]))
            bm.faces.new((back[j][k], back[j + 1][k], back[j + 1][k + 1], back[j][k + 1]))
    ring = [(0, k) for k in range(mv)] + [(j, mv) for j in range(mu)] + [(mu, k) for k in range(mv, 0, -1)] + [(j, 0) for j in range(mu, 0, -1)]
    for (a, b), (c, d) in zip(ring, ring[1:] + ring[:1]):
        bm.faces.new((front[a][b], back[a][b], back[c][d], front[c][d]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj(name, bm, role, smooth_angle=smooth)


def skin(name, rings, role="paint", nu=6, nv=4, smooth=60):
    """A closed body (tank, cowl, seat) through rings of the same number of points."""
    from people import _ease
    rings = [[Vector(p) for p in ring] for ring in rings]
    m = len(rings[0])
    around = []
    for ring in rings:
        loop = [ring[-2], ring[-1]] + ring + [ring[0], ring[1], ring[2]]
        around.append([Vector(_ease(loop, (2 + k / nv) / (len(loop) - 1))) for k in range(m * nv)])
    bm = bmesh.new()
    n = (len(rings) - 1) * nu
    vs = [[bm.verts.new(Vector(_ease([a[k] for a in around], j / n))) for k in range(m * nv)] for j in range(n + 1)]
    for a, b in zip(vs, vs[1:]):
        for k in range(m * nv):
            bm.faces.new((a[k], a[(k + 1) % (m * nv)], b[(k + 1) % (m * nv)], b[k]))
    bm.faces.new(vs[0][::-1])
    bm.faces.new(vs[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj(name, bm, role, smooth_angle=smooth)


def oval(y, zb, zt, hwb, hwt, e=2.6, n=14, x=0.0):
    """A ring for `skin` across the vehicle at y: zb..zt high, wider or narrower at the top."""
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        c, q = math.cos(a), math.sin(a)
        u, v = math.copysign(abs(c) ** (2 / e), c), math.copysign(abs(q) ** (2 / e), q)
        w = hwb + (hwt - hwb) * (v + 1) / 2
        out.append((x + u * w, y, (zb + zt) / 2 + v * (zt - zb) / 2))
    return out


def arch_fender(name, side, x0, x1, cy, cz, r, a0, a1, role="plastic", drop=0.045, t=0.012, crown=0.012, lip=0.0, sweep=0.03):
    """A pressed wheel-arch from x0 (inboard) to x1 on `side`, following radius r about (cy, cz)
    from angle a0 to a1 (degrees from the top, + forward), its outer edge rolled down."""
    grid = []
    for k in range(9):
        a = math.radians(a0 + (a1 - a0) * k / 8)
        end = max(0.0, abs(k - 4) / 4 - 0.6) / 0.4   # the ends flick out from the tyre
        row = []
        for u, dr in ((0, 0), (0.45, crown), (0.82, crown * 0.7), (0.97, -drop * 0.3), (1.0, -drop)):
            q = r + dr + end * sweep
            row.append((side * (x0 + (x1 - x0) * u + (lip if u == 1.0 else 0.0)), cy + q * math.sin(a), cz + q * math.cos(a)))
        grid.append(row)
    return sheet(name, grid, role, t=-t * side, nu=4, nv=3, smooth=55)


def flank(name, s, under, top, xf, role="paint", cols=(0, 0.2, 0.42, 0.62, 0.82, 0.95, 1.0), t=0.012, nu=3, lift=0.0, smooth=50):
    """A car's side, one pressed skin: `under` is its lower edge [(y, z)...] (rising over the wheels),
    top(y) its upper edge, xf(y, z) how far out it stands."""
    grid = []
    for (y, zb) in under:
        zt = top(y)
        grid.append([(s * (xf(y, zb + (zt - zb) * u) + lift), y, zb + (zt - zb) * u) for u in cols])
    return sheet(name, grid, role, t=t * s, nu=nu, nv=3, smooth=smooth)


def band(name, s, ys, lo, hi, xf, role="accent", target=None, lift=0.002):
    """A stripe laid on a flank (`target`) between heights lo(y) and hi(y)."""
    a, b = ys
    o = sheet(name, [[(s * (xf(y, z) + 0.004), y, z) for z in (lo(y) + (hi(y) - lo(y)) * u for u in (0, 0.25, 0.5, 0.75, 1))] for y in (a + (b - a) * k / 16 for k in range(17))], role, t=0.0005, nu=2, nv=2)
    if target is not None:
        cling(o, target, lift)
    return o


def cling(o, target, lift=0.002):
    """Presses a thin decal onto the nearest surface of `target`."""
    bpy.context.view_layer.update()
    m = o.modifiers.new("cling", "SHRINKWRAP")
    m.target = target
    m.wrap_method = "NEAREST_SURFACEPOINT"
    m.wrap_mode = "ABOVE_SURFACE"
    m.offset = lift
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)
    return o


def section(sec, z):
    """Piecewise profile lookup: sec is ((z, value)...) rising in z."""
    if z <= sec[0][0]:
        return sec[0][1]
    for (z0, d0), (z1, d1) in zip(sec, sec[1:]):
        if z <= z1:
            t = (z - z0) / (z1 - z0)
            return d0 + (d1 - d0) * t
    return sec[-1][1]


def bucket_seat(name, x, y, z, role="black"):
    """A race seat with its cushion's front lip at (x, y, z)."""
    return sheet(name, [[(x + sx * w, y + dy + 0.1 * sx * sx, z + dz) for sx in (-1, -0.7, 0, 0.7, 1)] for dy, dz, w in ((-0.58, 0.7, 0.13), (-0.56, 0.56, 0.17), (-0.51, 0.4, 0.23), (-0.45, 0.13, 0.21), (-0.35, -0.04, 0.23), (0.0, 0.0, 0.21))], role, t=0.03, nu=4)


def bumper(name, pts, h, d, role="black", rows=40, square=4.5):
    """A moulded bumper bar through `pts`, `h` high and `d` deep, thinning toward its ends."""
    from people import loft
    n = len(pts)
    return loft(name, pts, [(h / 2 * (0.82 if k in (0, n - 1) else 1), d / 2 * (0.7 if k in (0, n - 1) else 1)) for k in range(n)], role, side=(0, 0, 1), rows=rows, segs=28, square=square)


def pillar(name, pts, w, d, role, side=(0, 1, 0)):
    """A window pillar: a flat pressed section, `w` wide along `side`."""
    from people import loft
    return loft(name, pts, [(w / 2, d / 2)] * len(pts), role, side=side, rows=12, segs=16, square=4.0)


def wing(name, xs, y, z, chord, thick, role, tilt=0.0, camber=0.02):
    """A rear wing: an aerofoil section across from xs[0] to xs[-1], leading edge forward."""
    rings = []
    prof = [(0.0, 0.0), (0.06, 0.55), (0.25, 1.0), (0.5, 0.85), (0.8, 0.4), (1.0, 0.05), (0.8, -0.1), (0.5, -0.25), (0.25, -0.35), (0.06, -0.3)]
    c, q = math.cos(tilt), math.sin(tilt)
    for x in xs:
        ring = []
        for (u, v) in prof:
            a, b = chord * (0.5 - u), thick * v - camber * math.sin(math.pi * u)
            ring.append((x, y + a * c - b * q, z + a * q + b * c))
        rings.append(ring)
    return skin(name, rings, role, nu=3, nv=3, smooth=60)


def bolts(name, points, normal, r=0.012, role="chrome", depth=0.012):
    """Hex bolt heads at `points`, facing `normal`."""
    bm = bmesh.new()
    b = basis(normal).to_4x4()
    for p in points:
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r, radius2=r * 0.82, depth=depth, matrix=Matrix.Translation(Vector(p)) @ b)
    return mesh_obj(name, bm, role, smooth_angle=30)


def hose(name, points, r=0.01, role="black", res=1):
    """A cable or hose drooping smoothly through `points`."""
    from people import _ease
    n = (len(points) - 1) * 6
    return bent_tube(name, [tuple(_ease([Vector(p) for p in points], k / n)) for k in range(n + 1)], r, role, res=res, smooth=True)


def plate(name, w, h, loc, normal, up=(0, 0, 1), role="white", r=0.03, t=0.006, n=3):
    """A flat rounded-corner plate (number boards, sponsor panels, stripes) facing `normal`."""
    bm = bmesh.new()
    pts = _rrect(w / 2, w / 2, -h / 2, h / 2, r, r, n)
    front = [bm.verts.new((x, z, t / 2)) for (x, z) in pts]
    back = [bm.verts.new((x, z, -t / 2)) for (x, z) in pts]
    bm.faces.new(front)
    bm.faces.new(back[::-1])
    m = len(pts)
    for k in range(m):
        bm.faces.new((back[k], back[(k + 1) % m], front[(k + 1) % m], front[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_obj(name, bm, role, smooth_angle=30)
    return orient(obj, loc, normal, up)


def disc(name, r, loc, normal, role="white", t=0.006, verts=24):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r, radius2=r, depth=t)
    obj = mesh_obj(name, bm, role, smooth_angle=30)
    return orient(obj, loc, normal)


_font = None


def text(name, s, loc, size, normal=(1, 0, 0), up=(0, 0, 1), role="black", bold=0.04, spacing=1.0, width=None, stretch=1.0):
    """Livery lettering: flat glyph meshes in Oswald, centred on `loc`, facing `normal` with
    the tops of the letters toward `up`. `width` squeezes it to fit; `stretch` widens it."""
    global _font
    if _font is None:
        _font = bpy.data.fonts.load(os.path.abspath(FONT_PATH))
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = s
    cu.font = _font
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.resolution_u = 3
    cu.offset = bold * size * 0.12   # Oswald is heavy already: more closes the numbers up
    cu.space_character = spacing
    obj = bpy.data.objects.new(name, cu)
    _link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    obj.select_set(False)
    obj.name = name
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=size * 0.002)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    xs = [v.co.x for v in bm.verts] or [0]
    sx = stretch
    if width and (max(xs) - min(xs)) * sx > width:
        sx = width / (max(xs) - min(xs))
    cx = (max(xs) + min(xs)) / 2
    ys = [v.co.y for v in bm.verts] or [0]
    cy = (max(ys) + min(ys)) / 2
    for v in bm.verts:
        v.co = Vector(((v.co.x - cx) * sx, v.co.y - cy, 0.0))
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(mat(role))
    for p in me.polygons:
        p.use_smooth = False
    return orient(obj, loc, normal, up)


def seam(name, pts, r=0.007, role="black"):
    """A panel line: a thin dark bead along a polyline on a body panel."""
    return bent_tube(name, pts, r, role, res=0)


# --- Wheels -----------------------------------------------------------------------------------

def _hull(bm, pts):
    vs = [bm.verts.new(p) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)


def _ring_pt(x, r, a):
    return (x, r * math.cos(a), r * math.sin(a))


def _lathe(bm, prof, segs, a0=0.0):
    rings = []
    for s in range(segs):
        a = a0 + 2 * math.pi * s / segs
        rings.append([bm.verts.new(_ring_pt(x, r, a)) for (x, r) in prof])
    for s in range(segs):
        a, b = rings[s], rings[(s + 1) % segs]
        for k in range(len(prof) - 1):
            bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    return rings


class _Multi:
    """Several role materials built as separate bmeshes, joined at the end."""

    def __init__(self):
        self.bms = {}

    def __getitem__(self, role):
        if role not in self.bms:
            self.bms[role] = bmesh.new()
        return self.bms[role]

    def objects(self, name, smooth=None):
        out = []
        for role, bm in self.bms.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            out.append(mesh_obj(f"{name}_{role}", bm, role, smooth_angle=(smooth or {}).get(role, 34)))
        return out


def _bolt(bm, x, r, a, size, depth, s):
    """A hex bolt head on a wheel face at radius r, angle a, pointing out along s*X."""
    M = Matrix.Rotation(a, 4, "X") @ Matrix.Translation((x + s * depth / 2, 0, r)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=size, radius2=size * 0.8, depth=depth, matrix=M)


def tyre_wheel(name, center, radius, width, tread="block", lugs=24, rim="spoke", rim_role="alloy",
               spokes=6, rim_ratio=0.6, beadlock="gunmetal", dish=0.22, outward=None, parent=None,
               hub_role="gunmetal", bolt_count=16, letters="BRUSVERK", letter_role="black"):
    """An off-road wheel as one object with its origin at the hub, axle along X: a casing with a
    round shoulder and ribbed, lettered sidewalls, a worn moulded tread (`block` gravel and
    all-terrain, `mt` mud blocks, `ag` tractor bars), and a rim (`spoke` cast, `steel` dished with
    holes) with an optional bolted beadlock ring round it. The outer radius is 1.065 x `radius`,
    which the physics reads off the mesh. Only the outward face is detailed (both on spares: pass
    outward=0)."""
    import random
    rnd = random.Random(name[:7])
    M = _Multi()
    R_out = radius * 1.065
    h = radius * {"ag": 0.105, "mt": 0.07}.get(tread, 0.05)
    rc = R_out - h
    hw = width / 2
    r_in = radius * rim_ratio
    wall = rc - r_in
    if outward is None:
        outward = 1 if center[0] > 0.01 else -1 if center[0] < -0.01 else 0
    sides = (outward,) if outward else (-1, 1)

    def crown(x):
        """The casing's radius at x: nearly flat in the middle, falling away over the shoulder."""
        u = min(abs(x) / (hw * 0.98), 1.0)
        return rc - wall * (0.05 * u ** 2 + 0.15 * u ** 6)

    # Casing: bead, a bulging sidewall with moulded ribs, the shoulder, the crown.
    side = [(0.78, 0.0), (0.9, 0.05), (0.955, 0.14), (0.962, 0.15), (0.985, 0.26), (1.0, 0.42), (1.012, 0.45), (1.012, 0.49),
            (1.002, 0.52), (0.995, 0.66), (0.985, 0.72), (0.99, 0.735), (0.965, 0.79)]
    half = [(hw * a, r_in * 0.98 + wall * b) for a, b in side] + [(hw * u, crown(hw * u)) for u in (0.92, 0.8, 0.6, 0.35, 0.12)]
    _lathe(M["rubber"], half + [(-x, q) for (x, q) in half[::-1]], 72)
    bm = M["rubber"]
    p = 2 * math.pi / lugs

    def block(corners, top, sink=0.012):
        """A moulded lug on corners (x, angle): a flared foot, straight walls, a worn top edge."""
        cx = sum(c[0] for c in corners) / len(corners)
        ca = sum(c[1] for c in corners) / len(corners)
        top *= 1.0 - rnd.uniform(0, 0.09)
        pts = []
        for (up, k) in ((-sink, 1.1), (top * 0.82, 0.93), (top, 0.82)):
            for (x, a) in corners:
                x2 = cx + (x - cx) * k
                pts.append(_ring_pt(x2, crown(x2) + up, a=ca + (a - ca) * k))
        _hull(bm, pts)

    def quad(x0, x1, a0, a1, skew=0.0, top=h):
        block([(x0, a0), (x1, a0 + skew), (x1, a1 + skew), (x0, a1)], top)

    for i in range(lugs):
        a = p * i
        if tread == "ag":
            # Curved bars from past the middle out over the shoulder, in overlapping lengths.
            for s in (-1, 1):
                a0 = a + (p / 2 if s > 0 else 0)
                st = [(-0.06, 0.0), (0.24, 0.24), (0.52, 0.42), (0.8, 0.54), (1.03, 0.6)]
                for (u0, b0), (u1, b1) in zip(st, st[1:]):
                    w0, w1 = p * (0.13 + 0.03 * u0), p * (0.13 + 0.03 * u1)
                    block([(s * hw * (u0 - 0.03), a0 + p * b0 - w0), (s * hw * (u1 + 0.03), a0 + p * b1 - w1),
                           (s * hw * (u1 + 0.03), a0 + p * b1 + w1), (s * hw * (u0 - 0.03), a0 + p * b0 + w0)], h, sink=0.03)
        elif tread == "mt":
            for s in (-1, 1):
                b = a + (p / 2 if s > 0 else 0)
                quad(s * hw * 0.05, s * hw * 0.36, b, b + p * 0.52, s * p * 0.14)
                quad(s * hw * 0.3, s * hw * 0.52, b + p * 0.3, b + p * 0.72, s * p * 0.1)
                far = 1.05 if i % 2 else 0.98
                quad(s * hw * 0.6, s * hw * far, b + p * 0.06, b + p * 0.6, 0.0, h * 0.95)
                # The lug carries on down the sidewall.
                x = s * hw * 1.005
                _hull(bm, [_ring_pt(x + s * g, q, b + p * w) for g, ww in ((-0.02, 0.27), (0.011, 0.2)) for q in (rc - wall * 0.42, rc - wall * 0.12) for w in (0.33 - ww, 0.33 + ww)])
        else:
            for s in (-1, 1):
                b = a + (p / 2 if s > 0 else 0)
                # Middle blocks, each cut across by a sipe; long shoulder blocks notched at the edge.
                quad(s * hw * 0.06, s * hw * 0.44, b, b + p * 0.29, s * p * 0.1)
                quad(s * hw * 0.06, s * hw * 0.44, b + p * 0.33, b + p * 0.62, s * p * 0.1)
                quad(s * hw * 0.54, s * hw * (1.01 if i % 2 else 0.96), b + p * 0.08, b + p * 0.62, 0.0, h * 0.95)
    # The physics reads the radius off the mesh: one lug always reaches it.
    _hull(bm, [_ring_pt(x, q, a) for x in (hw * 0.1, hw * 0.3) for a in (0.0, 0.03) for q in (rc, R_out)])

    # Rim: the barrel, with a drop centre you can see past the spokes.
    rb = M[rim_role]
    _lathe(rb, [(hw * 0.8, r_in * 0.985), (hw * 0.5, r_in * 0.95), (hw * 0.2, r_in * 0.88), (-hw * 0.5, r_in * 0.9), (-hw * 0.8, r_in * 0.985)], 48)
    extra = []
    for s in sides:
        xf = s * (hw * 0.86 - width * dish)   # where the face stands
        _lathe(rb, [(s * hw * 0.8, r_in * 1.03), (s * hw * 0.88, r_in * 1.035), (s * hw * 0.9, r_in * 1.0), (s * hw * 0.88, r_in * 0.965),
                    (s * hw * 0.8, r_in * 0.945), (xf + s * 0.012, r_in * 0.9), (xf, r_in * 0.86)], 48)
        if beadlock:
            _lathe(M[beadlock], [(s * hw * 0.88, r_in * 1.09), (s * hw * 0.955, r_in * 1.08), (s * hw * 0.97, r_in * 1.06), (s * hw * 0.97, r_in * 0.93),
                                 (s * hw * 0.955, r_in * 0.91), (s * hw * 0.86, r_in * 0.9)], 48)
            for b in range(bolt_count):
                _bolt(M["chrome"], s * hw * 0.97, r_in * 0.995, 2 * math.pi * (b + 0.5) / bolt_count, r_in * 0.03, 0.014, s)
        # Brake disc and drum in the dark behind the face.
        back = xf - s * width * 0.17
        _lathe(M["dark"], [(back, r_in * 0.86), (back, 0.0)], 32)
        _lathe(M["alloy"], [(back + s * 0.012, r_in * 0.72), (back + s * 0.016, r_in * 0.71), (back + s * 0.016, r_in * 0.42), (back + s * 0.012, r_in * 0.41)], 40)
        if rim == "spoke":
            for k in range(spokes):
                ang = 2 * math.pi * k / spokes
                c, sn = math.cos(ang), math.sin(ang)
                # Each spoke sweeps in from the hub, waists, and spreads into the rim; its face is
                # narrower than its root, so the edges catch the light.
                st = [(0.2, 0.17, 0.02), (0.42, 0.12, 0.0), (0.68, 0.1, -0.002), (0.9, 0.17, 0.008)]
                for (q0, w0, d0), (q1, w1, d1) in zip(st, st[1:]):
                    pts = []
                    for (q, w, d) in ((q0, w0, d0), (q1, w1, d1)):
                        for (x, kw) in ((xf + s * d, 0.66), (xf + s * (d - 0.012), 1.0), (xf + s * (d - 0.045), 1.0)):
                            for g in (-1, 1):
                                pts.append((x, r_in * (q * c - g * w * kw * sn), r_in * (q * sn + g * w * kw * c)))
                    _hull(rb, pts)
        else:
            # A pressed steel disc: a rolled outer step, a raised ring round the nuts, dark holes.
            _lathe(rb, [(xf, r_in * 0.88), (xf - s * 0.012, r_in * 0.82), (xf - s * 0.004, r_in * 0.76), (xf + s * 0.012, r_in * 0.6),
                        (xf + s * 0.03, r_in * 0.5), (xf + s * 0.034, r_in * 0.42), (xf + s * 0.022, r_in * 0.36), (xf + s * 0.022, 0.0)], 48)
            for k in range(spokes):
                ang = 2 * math.pi * (k + 0.5) / spokes
                tilt = math.atan2(0.016, r_in * 0.16) * s
                Mh = Matrix.Rotation(ang, 4, "X") @ Matrix.Translation((xf + s * 0.0055, 0, r_in * 0.68)) @ Matrix.Rotation(math.pi / 2 - tilt, 4, "Y")
                bmesh.ops.create_cone(M["dark"], cap_ends=True, segments=14, radius1=r_in * 0.085, radius2=r_in * 0.085, depth=0.008, matrix=Mh)
        # Hub: a stepped boss, a grease cap, lug nuts, a valve.
        _lathe(M[hub_role], [(xf + s * 0.01, r_in * 0.27), (xf + s * 0.036, r_in * 0.26), (xf + s * 0.04, r_in * 0.24), (xf + s * 0.04, r_in * 0.13),
                             (xf + s * 0.075, r_in * 0.12), (xf + s * 0.085, r_in * 0.09), (xf + s * 0.087, 0.0)], 28)
        for k in range(6):
            _bolt(M["chrome"], xf + s * 0.038, r_in * 0.19, 2 * math.pi * k / 6 + 0.3, r_in * 0.03, 0.026, s)
        # The maker's name, twice round the sidewall.
        if letters:
            size = wall * 0.3
            q = r_in + wall * 0.62
            step = size * 0.62 / q
            for turn in (0.0, math.pi):
                for k, ch in enumerate(letters):
                    a = turn + (k - (len(letters) - 1) / 2) * step * -s
                    up = Vector((0, math.cos(a), math.sin(a)))
                    extra.append(text(f"{name}_t{turn:.0f}{k}{s}", ch, Vector((s * hw * 1.006, 0, 0)) + up * q, size, (s, 0, 0), up, letter_role, stretch=1.15))
    w = join(name, M.objects(name, smooth={"rubber": 30, rim_role: 34}) + extra)
    w.location = center
    if parent is not None:
        w.parent = parent
    return w


def moto_wheel(name, center, radius, width, rim_r, rows=36, knob=0.016, rear=False, disc=None, disc_r=0.12, sprocket=None):
    """A motocross wheel, axle along X, origin at the hub: a casing with a round section, knobs
    standing square to that curve from the crown over the shoulders, a rim laced with crossed
    spokes and, at x = `disc`, a drilled wave brake disc. The outer radius is 1.065 x `radius`,
    as for `tyre_wheel`."""
    import random
    rnd = random.Random(name)
    M = _Multi()
    R_out = radius * 1.065
    rc = R_out - knob
    hw, hh = width / 2, (rc - rim_r) / 2
    rm = rim_r + hh

    def skin(th, up=0.0):
        """The casing's surface at `th` radians from the crown, `up` metres out along its normal."""
        n = Vector((math.sin(th) / hw, math.cos(th) / hh)).normalized()
        return (hw * math.sin(th) + n.x * up, rm + hh * math.cos(th) + n.y * up)

    # Casing, with two moulded ribs on each sidewall.
    prof = []
    for k in range(-30, 31):
        th = math.radians(k * 5)
        prof.append(skin(th, 0.0022 if abs(k) in (19, 25) else 0.0))
    _lathe(M["rubber"], prof, 96)

    # Knobs: (from, to) degrees off the crown; the rows alternate. Rear tyres have wider ones.
    pitch = 2 * math.pi / rows
    if rear:
        pattern = [[(2, 25), (-25, -2), (52, 73), (-73, -52)], [(-13, 13), (27, 47), (-47, -27)]]
    else:
        pattern = [[(3, 23), (-23, -3), (54, 74), (-74, -54)], [(-11, 11), (29, 49), (-49, -29)]]
    for i in range(rows):
        for (t0, t1) in pattern[i % 2]:
            t0, t1 = math.radians(t0), math.radians(t1)
            tm, am = (t0 + t1) / 2, pitch * i
            shoulder = abs(tm) > 0.8
            half = pitch * (0.27 if shoulder else 0.235)
            top = knob * (0.8 if shoulder else 1.0) - rnd.uniform(0, knob * 0.1)
            pts = []
            # Flared foot, straight wall, worn (rounded) top edge.
            for (up, k) in ((-0.004, 1.12), (top * 0.8, 0.92), (top, 0.76)):
                for (t, a) in ((t0, -half), (t1, -half), (t1, half), (t0, half)):
                    x, r = skin(tm + (t - tm) * k, up)
                    pts.append(_ring_pt(x, r, am + a * k))
            _hull(M["rubber"], pts)
    # The physics reads the radius off the mesh: one knob always reaches it.
    _hull(M["rubber"], [_ring_pt(x, r, a) for x in (-0.004, 0.004) for a in (-0.02, 0.02) for r in (rc, R_out)])

    # Rim: flanges that hold the bead and a drop centre.
    rw = hw * 0.66
    _lathe(M["black"], [(-rw * 0.9, rim_r + 0.012), (-rw, rim_r + 0.012), (-rw, rim_r - 0.008), (-rw * 0.6, rim_r - 0.014),
                        (-rw * 0.4, rim_r - 0.024), (rw * 0.4, rim_r - 0.024), (rw * 0.6, rim_r - 0.014), (rw, rim_r - 0.008),
                        (rw, rim_r + 0.012), (rw * 0.9, rim_r + 0.012)], 72)

    # Hub: a waisted barrel between two spoke flanges, and the axle.
    hx, fr = 0.042, 0.036
    _lathe(M["alloy"], [(-hx - 0.012, 0.0), (-hx - 0.012, 0.024), (-hx - 0.004, 0.026), (-hx - 0.004, fr), (-hx + 0.004, fr), (-hx + 0.01, 0.022),
                        (hx - 0.01, 0.022), (hx - 0.004, fr), (hx + 0.004, fr), (hx + 0.004, 0.026), (hx + 0.012, 0.024), (hx + 0.012, 0.0)], 24)

    # 36 spokes, crossed, from alternate flanges to nipples in the drop centre.
    n = 36
    for k in range(n):
        s = 1 if k % 2 else -1
        ang = 2 * math.pi * k / n
        cross = 1.05 * (1 if (k // 2) % 2 else -1)
        a = Vector(_ring_pt(s * hx, fr * 0.88, ang + cross))
        b = Vector(_ring_pt(s * rw * 0.18, rim_r - 0.024, ang))
        d = b - a
        q = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.create_cone(M["chrome"], cap_ends=False, segments=5, radius1=0.0021, radius2=0.0021, depth=d.length, matrix=Matrix.Translation((a + b) / 2) @ q)
        bmesh.ops.create_cone(M["chrome"], cap_ends=True, segments=6, radius1=0.0036, radius2=0.0036, depth=0.016, matrix=Matrix.Translation(b - d.normalized() * 0.006) @ q)

    if disc is not None:
        # A wave disc: scalloped edge, a gap between the arms, dark drillings.
        bm, m, t = M["chrome"], 72, 0.002
        ring = []
        for k in range(m):
            a = 2 * math.pi * k / m
            ro = disc_r * (1 + 0.028 * math.cos(a * 9))
            ri = disc_r * (0.72 + 0.03 * math.cos(a * 9 + 0.6))
            ring.append([bm.verts.new(_ring_pt(disc + x, r, a)) for (x, r) in ((-t, ri), (-t, ro), (t, ro), (t, ri))])
        for k in range(m):
            p, q = ring[k], ring[(k + 1) % m]
            for j in range(4):
                bm.faces.new((p[j], p[(j + 1) % 4], q[(j + 1) % 4], q[j]))
        for k in range(6):
            a = 2 * math.pi * k / 6
            _hull(bm, [_ring_pt(disc + x, r, a + g * w / r) for x in (-t, t) for (r, w) in ((0.02, 0.012), (disc_r * 0.76, 0.006)) for g in (-1, 1)])
        for k in range(27):
            a = 2 * math.pi * k / 27
            r = disc_r * (0.8, 0.87, 0.94)[k % 3]
            Mh = Matrix.Translation(_ring_pt(disc, r, a)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
            bmesh.ops.create_cone(M["black"], cap_ends=True, segments=7, radius1=0.0042, radius2=0.0042, depth=t * 2 + 0.0012, matrix=Mh)

    if sprocket is not None:
        # The chain sprocket: 48 teeth, open between its arms, on a carrier from the hub.
        bm, t, ring = M["gunmetal"], 0.003, []
        for k in range(96):
            a = 2 * math.pi * k / 96
            ring.append([bm.verts.new(_ring_pt(sprocket + x, r, a)) for (x, r) in ((-t, 0.078), (-t, 0.104 if k % 2 else 0.097), (t, 0.104 if k % 2 else 0.097), (t, 0.078))])
        for k in range(96):
            p, q = ring[k], ring[(k + 1) % 96]
            for j in range(4):
                bm.faces.new((p[j], p[(j + 1) % 4], q[(j + 1) % 4], q[j]))
        for k in range(6):
            a = 2 * math.pi * k / 6
            _hull(bm, [_ring_pt(sprocket + x, r, a + g * w / r) for x in (-t, t) for (r, w) in ((0.02, 0.014), (0.082, 0.009)) for g in (-1, 1)])
        _lathe(bm, [(sprocket - t * 2, 0.0), (sprocket - t * 2, 0.026), (-hx, 0.026)], 20)

    w = join(name, M.objects(name, smooth={"rubber": 30, "black": 40, "alloy": 40}))
    w.location = center
    return w


# --- Lamps, suspension, people ----------------------------------------------------------------

def lamp(name, loc, normal=(0, 1, 0), r=0.1, depth=0.12, housing="black", bezel="chrome", lens="lamp", up=(0, 0, 1), square=None, verts=16):
    """A spot or head lamp facing `normal`: a housing, a bezel and an emissive lens. `square`
    (w, h) makes a rectangular one."""
    objs = []
    if square:
        w, h = square
        objs.append(orient(box(name + "_h", (w * 1.15, h * 1.15, depth), (0, 0, 0), housing, bev=min(w, h) * 0.12), Vector(loc) - Vector(normal).normalized() * depth / 2, normal, up))
        objs.append(plate(name + "_b", w * 1.08, h * 1.08, Vector(loc) + Vector(normal).normalized() * 0.004, normal, up, bezel, r=min(w, h) * 0.12, t=0.012))
        objs.append(plate(name + "_l", w * 0.95, h * 0.92, Vector(loc) + Vector(normal).normalized() * 0.012, normal, up, lens, r=min(w, h) * 0.1, t=0.008))
    else:
        objs.append(orient(cyl(name + "_h", r * 1.12, depth, (0, 0, 0), housing, verts=verts, r2=r * 1.05, bev=0.01), Vector(loc) - Vector(normal).normalized() * depth / 2, normal, up))
        objs.append(orient(cyl(name + "_b", r * 1.1, 0.02, (0, 0, 0), bezel, verts=verts, bev=0.005), loc, normal, up))
        objs.append(orient(cyl(name + "_l", r * 0.92, 0.024, (0, 0, 0), lens, verts=verts, bev=0), Vector(loc) + Vector(normal).normalized() * 0.004, normal, up))
    return objs


def lightbar(name, a, b, n, normal=(0, 1, 0), h=0.1, depth=0.1, lens="lamp", housing="black"):
    """An LED bar from a to b: a slim housing with n square emissive cells."""
    a, b = Vector(a), Vector(b)
    d = b - a
    nrm = Vector(normal).normalized()
    up = nrm.cross(d).normalized()
    if up.z < 0:
        up = -up
    objs = [orient(box(name + "_h", (d.length + 0.04, h, depth), (0, 0, 0), housing, bev=0.02), (a + b) / 2 - nrm * depth / 2, nrm, up)]
    cell = d.length / n
    for k in range(n):
        c = a + d * ((k + 0.5) / n) + nrm * 0.006
        objs.append(plate(f"{name}_c{k}", cell * 0.82, h * 0.7, c, nrm, up, lens, r=0.01, t=0.006))
    return objs


def coilover(name, p0, p1, r=0.06, spring="accent", body="alloy", turns=6):
    """A coil-over shock from p0 (body mount) to p1 (axle end): a body, a shaft, eyelets and a
    coloured spring round it."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    L = d.length
    q = d.to_track_quat("Z", "Y")
    objs = [tube(name + "_body", p0, p0 + d * 0.55, r * 0.55, body, verts=12),
            tube(name + "_shaft", p0 + d * 0.5, p1, r * 0.28, "chrome", verts=8)]
    pts = []
    n = turns * 6
    for k in range(n + 1):
        t = k / n
        a = 2 * math.pi * turns * t
        local = Vector((r * math.cos(a), r * math.sin(a), -L / 2 + L * (0.12 + 0.72 * t)))
        pts.append(tuple((p0 + p1) / 2 + q @ local))
    objs.append(bent_tube(name + "_spring", pts, r * 0.16, spring, res=1, smooth=True))
    for e, pt in (("a", p0), ("b", p1)):
        objs.append(orient(cyl(f"{name}_eye{e}", r * 0.45, r * 0.5, (0, 0, 0), "dark", verts=10, bev=0), pt, (1, 0, 0)))
    return objs


def driver(name, hip, wheel_c, **_kit):
    """A seated driver for the cars, joined into the body (people.py)."""
    import people
    return people.driver(name, hip, wheel_c)
