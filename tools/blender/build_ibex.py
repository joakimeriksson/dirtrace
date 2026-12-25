"""An alpine ibex for the mountain track's herds:

    blender -b -P tools/blender/build_ibex.py -- models/wildlife/ibex.glb [preview.png]

Metres, Z up, facing +Y (Godot's -Z), about 0.95 m at the shoulder. One mesh; its vertex colour
drives shaders/ibex.gdshader: R how far down a leg (0 at the hip), G which leg (its place in the
stride), B hide tone (0 dark, 0.5 coat, 1 pale belly), and alpha 0 on horns and hooves.
"""
import math
import sys

import bmesh
import bpy
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new("ibex")
bm = bmesh.new()
col = bm.loops.layers.float_color.new("Color")


def tube(path, radii, tint, segs=10, flat=1.0, leg=None, hide=1.0):
    """A lofted limb through `path`; radii are (sideways, up) or one number."""
    rings = []
    pts = [Vector(p) for p in path]
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        x = Vector((1, 0, 0))
        x = (x - d * x.dot(d)).normalized()
        y = d.cross(x)
        r = radii[i] if isinstance(radii[i], tuple) else (radii[i], radii[i] * flat)
        rings.append([bm.verts.new(p + x * math.cos(a) * r[0] + y * math.sin(a) * r[1]) for a in [math.tau * k / segs for k in range(segs)]])
    faces = []
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            faces.append(bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k])))
    faces += [bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])]
    for f in faces:
        f.smooth = True
        for l in f.loops:
            v = l.vert.co
            t = tint(v) if callable(tint) else tint
            down = 0.0 if leg is None else min(max((leg[1] - v.z) / leg[1], 0.0), 1.0)
            l[col] = (down, 0.0 if leg is None else leg[0], t, hide)
    return rings


def spline(keys, n):
    """Catmull-Rom through keys of equal-length tuples."""
    res = []
    m = len(keys) - 1
    for i in range(n):
        t = i / (n - 1) * m
        k = min(int(t), m - 1)
        f = t - k
        p = [keys[max(k - 1, 0)], keys[k], keys[k + 1], keys[min(k + 2, m)]]
        res.append(tuple(0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3) for a, b, c, d in zip(*p)))
    return res


belly = lambda v: 0.5 + 0.45 * min(max((0.62 - v.z) / 0.12, 0), 1) - 0.25 * min(max((v.z - 0.9) / 0.06, 0), 1)
# Trunk: rump, loin, barrel, deep chest: (y, z, half width, half height)
trunk = spline([(-0.60, 0.80, 0.03, 0.05), (-0.55, 0.80, 0.13, 0.15), (-0.38, 0.79, 0.175, 0.20), (-0.10, 0.75, 0.185, 0.205), (0.18, 0.75, 0.185, 0.225), (0.38, 0.79, 0.15, 0.215), (0.50, 0.86, 0.085, 0.13)], 18)
tube([(0, a, b) for a, b, _, _ in trunk], [(c, d) for _, _, c, d in trunk], belly, 14)
# Neck and head, held up and alert.
neck = spline([(0.30, 0.84, 0.135, 0.21), (0.45, 0.95, 0.115, 0.17), (0.56, 1.05, 0.095, 0.13), (0.63, 1.12, 0.08, 0.10)], 9)
tube([(0, a, b) for a, b, _, _ in neck], [(c, d) for _, _, c, d in neck], 0.42, 12)
LOW = 0.13
head = spline([(0.56, 1.26, 0.045, 0.05), (0.63, 1.27, 0.078, 0.085), (0.72, 1.24, 0.068, 0.078), (0.82, 1.185, 0.046, 0.055), (0.90, 1.145, 0.036, 0.042), (0.925, 1.13, 0.018, 0.022)], 12)
tube([(0, a, b - LOW) for a, b, _, _ in head], [(c, d) for _, _, c, d in head], lambda v: 0.42 - 0.3 * min(max((v.y - 0.82) / 0.08, 0), 1), 10)
tube([(0, 0.80, 1.13 - LOW), (0, 0.80, 1.06 - LOW), (0, 0.78, 0.98 - LOW)], [0.026, 0.02, 0.004], 0.12, 6)  # beard
tube([(0, -0.57, 0.88), (0, -0.67, 0.86), (0, -0.70, 0.78)], [0.035, 0.03, 0.008], 0.1, 6)  # tail
for s in (-1, 1):
    tube([(s * 0.055, 0.60, 1.29 - LOW), (s * 0.13, 0.575, 1.30 - LOW), (s * 0.185, 0.555, 1.275 - LOW)], [(0.02, 0.012), (0.034, 0.014), (0.006, 0.004)], 0.55, 6)
    tube([(s * 0.062, 0.70, 1.268 - LOW), (s * 0.075, 0.702, 1.266 - LOW)], [0.016, 0.006], 0.0, 6)  # eye
    # Horns: a long knuckled scimitar, up and back.
    path, rad = [], []
    for i in range(30):
        t = i / 29
        a = t * 2.35
        path.append((s * (0.035 + 0.17 * t), 0.62 - 0.36 * (1 - math.cos(a)) + 0.02, 1.33 - LOW + 0.36 * math.sin(a)))
        rad.append((0.040 * (1 - t) ** 0.7 + 0.004) * (1.22 if i % 3 == 0 and i < 25 else 0.95))
    tube(path, rad, 0.22, 8, 1.1, hide=0.0)
    # Legs: hip or shoulder, knee or hock, fetlock, hoof.
    front = [(s * 0.10, 0.34, 0.78), (s * 0.115, 0.35, 0.62), (s * 0.115, 0.36, 0.46), (s * 0.11, 0.375, 0.40), (s * 0.11, 0.36, 0.24), (s * 0.11, 0.355, 0.12), (s * 0.11, 0.38, 0.06)]
    tube(front, [(0.07, 0.115), (0.058, 0.078), (0.036, 0.042), (0.037, 0.041), (0.022, 0.024), (0.026, 0.028), (0.026, 0.03)], lambda v: 0.42 - 0.34 * min(max((0.5 - v.z) / 0.15, 0), 1), 9, leg=(0.0 if s < 0 else 0.12, 0.74))
    hind = [(s * 0.10, -0.40, 0.82), (s * 0.125, -0.36, 0.64), (s * 0.12, -0.40, 0.52), (s * 0.115, -0.50, 0.40), (s * 0.11, -0.49, 0.34), (s * 0.11, -0.45, 0.14), (s * 0.11, -0.42, 0.06)]
    tube(hind, [(0.085, 0.16), (0.075, 0.12), (0.045, 0.062), (0.028, 0.038), (0.026, 0.032), (0.026, 0.028), (0.026, 0.03)], lambda v: 0.42 - 0.34 * min(max((0.5 - v.z) / 0.15, 0), 1), 9, leg=(0.5 if s < 0 else 0.62, 0.74))
    for y, g in ((0.385, 0.0 if s < 0 else 0.12), (-0.41, 0.5 if s < 0 else 0.62)):
        tube([(s * 0.11, y - 0.01, 0.075), (s * 0.11, y, 0.035), (s * 0.11, y + 0.012, 0.0)], [(0.027, 0.032), (0.031, 0.040), (0.033, 0.046)], 0.05, 8, leg=(g, 0.74), hide=0.0)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
me.color_attributes.active_color_index = 0
me.color_attributes.render_color_index = 0
ob = bpy.data.objects.new("ibex", me)
bpy.context.scene.collection.objects.link(ob)
print("ibex:", sum(len(p.vertices) - 2 for p in me.polygons), "triangles")
bpy.ops.export_scene.gltf(filepath=out[0], export_format="GLB", export_yup=True, export_vertex_color="ACTIVE", export_materials="NONE")
