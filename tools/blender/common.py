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


def export(path):
    add_dents()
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
    cu.offset = bold * size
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
               hub_role="chrome", bolt_count=16):
    """An off-road wheel as one object with its origin at the hub, axle along X: a bulging
    carcass with a moulded tread (`block`, `ag` tractor chevrons, `mt` big mud
    blocks), and a rim (`spoke` cast, `steel` dished with holes) with an
    optional beadlock ring. The outer radius is 1.065 x `radius`, the size the old wheels had
    and the physics reads off the mesh. Only the outward face is detailed (both on bikes and
    spares: pass outward=0)."""
    M = _Multi()
    R_out = radius * 1.065
    h = radius * {"ag": 0.12, "mt": 0.09}.get(tread, 0.075)
    rc = R_out - h
    hw = width / 2
    r_in = radius * rim_ratio
    if outward is None:
        outward = 1 if center[0] > 0.01 else -1 if center[0] < -0.01 else 0
    sides = (outward,) if outward else (-1, 1)
    segs = 40
    # Carcass: bead, bulging sidewall, rounded shoulder, flat crown.
    wall = rc - r_in
    half = [(hw * 0.8, r_in * 0.97), (hw * 0.93, r_in + wall * 0.2), (hw, r_in + wall * 0.5),
            (hw * 0.97, r_in + wall * 0.78), (hw * 0.86, rc - wall * 0.04), (hw * 0.62, rc)]
    prof = half + [(-x, r) for (x, r) in half[::-1]]
    _lathe(M["rubber"], prof, segs)
    # Tread.
    bm = M["rubber"]
    p = 2 * math.pi / lugs

    def blk(x0, x1, a0, a1, rb, rt, skew=0.0, shrink=0.12):
        """A block over x0..x1 (metres) and a0..a1 (radians); skew shifts the x1 end round."""
        xm, am = (x0 + x1) / 2, (a0 + a1) / 2
        pts = []
        for (r, k) in ((rb, 0.0), (rt, shrink)):
            for (x, a) in ((x0, a0), (x1, a0 + skew), (x1, a1 + skew), (x0, a1)):
                pts.append(_ring_pt(x + (xm - x) * k, r, a + (am + skew / 2 - a) * k))
        _hull(bm, pts)

    sink = rc - radius * 0.03
    for i in range(lugs):
        a = p * i
        if tread == "ag":
            for s in (-1, 1):
                ao = a + (p / 2 if s > 0 else 0)
                blk(s * hw * 0.02, s * hw * 1.03, ao, ao + p * 0.34, sink, R_out, skew=p * 0.9, shrink=0.06)
        elif tread == "mt":
            for s in (-1, 1):
                ao = a + (p / 2 if s > 0 else 0)
                blk(s * hw * 0.06, s * hw * 0.5, ao, ao + p * 0.6, sink, R_out, skew=s * p * 0.12)
                blk(s * hw * 0.56, s * hw * 1.04, ao + p * 0.1, ao + p * 0.62, sink - radius * 0.1, R_out * 0.99)
        else:  # block
            for s in (-1, 1):
                ao = a + (p / 2 if s > 0 else 0)
                blk(s * hw * 0.04, s * hw * 0.46, ao, ao + p * 0.55, sink, R_out)
                blk(s * hw * 0.54, s * hw * 1.02, ao + p * 0.05, ao + p * 0.55, sink - radius * 0.08, R_out * 0.985)
    # Rim barrel and the closed back.
    rim_bm = M[rim_role]
    _lathe(rim_bm, [(hw * 0.84, r_in), (-hw * 0.84, r_in)], 32)
    for s in sides:
        xf = s * (hw * 0.86 - width * dish)   # face plane
        # Lip: rolls from the bead in to the face.
        lip = [(s * hw * 0.84, r_in * 1.03), (s * hw * 0.9, r_in * 0.99), (s * hw * 0.88, r_in * 0.9),
               (xf + s * 0.01, r_in * 0.86)]
        _lathe(rim_bm, lip, 32)
        if beadlock:
            ring = [(s * hw * 0.9, r_in * 1.07), (s * hw * 0.96, r_in * 1.06), (s * hw * 0.96, r_in * 0.86), (s * hw * 0.9, r_in * 0.85)]
            _lathe(M[beadlock], ring, 32)
            for b in range(bolt_count):
                _bolt(M["chrome"], s * hw * 0.96, r_in * 0.96, 2 * math.pi * (b + 0.5) / bolt_count, r_in * 0.035, 0.02, s)
        # Brake disc behind the face (dark, so the spokes read against it).
        _lathe(M["dark"], [(xf - s * 0.04, r_in * 0.86), (xf - s * 0.04, r_in * 0.25)], 24)
        # Face.
        if rim == "spoke":
            for k in range(spokes):
                ang = 2 * math.pi * k / spokes
                c, sn = math.cos(ang), math.sin(ang)
                pts = []
                for x in (xf, xf - s * 0.035):
                    for (r, w) in ((r_in * 0.3, r_in * 0.14), (r_in * 0.88, r_in * 0.09)):
                        for g in (-1, 1):
                            pts.append((x - s * (0.012 if r > r_in * 0.5 else 0), r * c - g * w * sn, r * sn + g * w * c))
                _hull(rim_bm, pts)
        elif rim == "steel":
            # Dished disc with a ring of round holes (dark discs) and a raised centre.
            _lathe(rim_bm, [(xf, r_in * 0.86), (xf + s * 0.005, r_in * 0.62), (xf + s * 0.03, r_in * 0.45), (xf + s * 0.03, r_in * 0.3)], 32)
            for k in range(spokes):
                ang = 2 * math.pi * (k + 0.5) / spokes
                Mh = Matrix.Rotation(ang, 4, "X") @ Matrix.Translation((xf + s * 0.008, 0, r_in * 0.66)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
                bmesh.ops.create_cone(M["dark"], cap_ends=True, segments=10, radius1=r_in * 0.1, radius2=r_in * 0.1, depth=0.01, matrix=Mh)
        # Hub: a boss, a cap and lug nuts.
        hub_x = xf + s * 0.015
        Mh = Matrix.Translation((hub_x, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        bmesh.ops.create_cone(M[hub_role], cap_ends=True, segments=16, radius1=r_in * 0.3, radius2=r_in * 0.22, depth=0.05, matrix=Mh)
        Mc = Matrix.Translation((hub_x + s * 0.035, 0, 0)) @ Matrix.Rotation(math.pi / 2 * s, 4, "Y")
        bmesh.ops.create_cone(M["chrome"], cap_ends=True, segments=12, radius1=r_in * 0.13, radius2=r_in * 0.04, depth=0.03, matrix=Mc)
        for k in range(5):
            _bolt(M["chrome"], hub_x + s * 0.02, r_in * 0.2, 2 * math.pi * k / 5 + 0.3, r_in * 0.035, 0.025, s)
    parts = M.objects(name, smooth={"rubber": 34, rim_role: 40})
    w = join(name, parts)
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
