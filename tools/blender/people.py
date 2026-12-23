"""Riders and drivers: lofted bodies in race kit with folds in the cloth, motocross helmets with
goggles, gloves whose fingers wrap the grips, and buckled boots.

Everything is a `loft`: rings along a curved path, their radii eased between a few stations, and
pushed in and out by noise where cloth would crease. The kit's roles (jersey, jersey2, pants,
kit_black, boot, helmet, helmet2, goggle, strap) are matched to cloth and scuffed plastic by the
game (scripts/vehicle_materials.gd)."""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

import common as C


def _ease(vals, t):
    """Catmull-Rom through evenly spaced `vals` (tuples or Vectors) at t in 0..1."""
    n = len(vals) - 1
    x = min(max(t, 0.0), 1.0) * n
    i = min(int(x), n - 1)
    f = x - i
    p = [vals[max(i - 1, 0)], vals[i], vals[i + 1], vals[min(i + 2, n)]]
    out = []
    for k in range(len(p[0])):
        a, b, c, d = (q[k] for q in p)
        out.append(0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return out


def creases(amount, where, freq, seed):
    """Cloth: soft creases running round the limb, deepest near the places in `where`."""
    def f(t, a, length):
        w = 0.25 + sum(math.exp(-((t - c) / r) ** 2) for c, r in where)
        q = Vector((math.cos(a) * 1.1 + seed, math.sin(a) * 1.1, t * length * freq + 0.5 * math.sin(a * 2 + seed)))
        ridge = 1.0 - abs(noise.noise(q)) * 2.6
        broad = noise.noise(q * 0.45 + Vector((7, 3, seed)))
        return amount * min(w, 1.3) * (ridge * 0.6 + broad * 1.0)
    return f


def loft(name, path, radii, role, side=(1, 0, 0), rows=26, segs=26, push=None, roles=None, square=2.0, caps=True):
    path = [Vector(p) for p in path]
    length = sum((b - a).length for a, b in zip(path, path[1:]))
    bm = bmesh.new()
    slots = [role]
    rings = []
    ref = Vector(side)
    for r in range(rows + 1):
        t = r / rows
        c = Vector(_ease(path, t))
        d = (Vector(_ease(path, min(t + 0.02, 1))) - Vector(_ease(path, max(t - 0.02, 0)))).normalized()
        x = (ref - d * ref.dot(d)).normalized()
        y = d.cross(x)
        rx, ry = _ease(radii, t)
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            ca, sa = math.cos(a), math.sin(a)
            e = 2.0 / square
            px, py = math.copysign(abs(ca) ** e, ca) * rx, math.copysign(abs(sa) ** e, sa) * ry
            m = 1.0 + (push(t, a, length) / max(rx, ry, 0.01) if push else 0.0)
            ring.append(bm.verts.new(c + (x * px + y * py) * m))
        rings.append(ring)
    for r in range(rows):
        for k in range(segs):
            f = bm.faces.new((rings[r][k], rings[r][(k + 1) % segs], rings[r + 1][(k + 1) % segs], rings[r + 1][k]))
            if roles:
                want = roles((r + 0.5) / rows, 2 * math.pi * (k + 0.5) / segs)
                if want not in slots:
                    slots.append(want)
                f.material_index = slots.index(want)
    if caps:
        for f, t in ((bm.faces.new(rings[0][::-1]), 0.01), (bm.faces.new(rings[-1]), 0.99)):
            f.material_index = slots.index(roles(t, 0.0)) if roles and roles(t, 0.0) in slots else 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = C.mesh_obj(name, bm, role, smooth_angle=70)
    for s in slots[1:]:
        obj.data.materials.append(C.mat(s))
    return obj


def on_surface(obj, target, lift=0.004):
    """Wrap a flat decal (a printed number) onto a body."""
    bpy.context.view_layer.update()
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for _ in range(3):
        long = [e for e in bm.edges if e.calc_length() > 0.022]
        if long:
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1)
            bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    m = obj.modifiers.new("wrap", "SHRINKWRAP")
    m.target = target
    m.wrap_method = "PROJECT"
    m.use_project_z = True
    m.use_negative_direction = True
    m.use_positive_direction = True
    m.offset = lift
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=m.name)
    return obj


# --- Helmet -----------------------------------------------------------------------------------

def _shell_point(az, el, k=1.0):
    """A point on the helmet: az 0 is straight ahead, el up; k scales it in or out."""
    ca, sa, ce, se = math.cos(az), math.sin(az), math.cos(el), math.sin(el)
    p = Vector((sa * ce * 0.127, ca * ce * 0.152, se * 0.142))
    front = max(ca, 0.0)
    chin = math.exp(-((math.degrees(el) + 33) / 17) ** 2)
    p.y += chin * front ** 1.3 * 0.062                      # the chin bar juts out
    p.x *= 1.0 - chin * front ** 3 * 0.18
    p.y -= max(-ca, 0.0) * max(-se, 0.0) * 0.03             # tucks in at the nape
    p.z += 0.006 * math.exp(-(sa / 0.28) ** 2) * max(se, 0)  # a low ridge over the crown
    return p * k


def helmet(name, c, main="helmet", second="helmet2", peak=True):
    c = Vector(c)
    objs = []
    port = lambda az, el: (abs(az) / 1.12) ** 3.2 + (abs(math.degrees(el) - 6) / 19.0) ** 3.2
    bm = bmesh.new()
    slots = [main, second, "kit_black"]
    na, ne = 64, 38
    grid = [[bm.verts.new(c + _shell_point(-math.pi + 2 * math.pi * i / na, math.radians(-64 + 153 * j / ne))) for i in range(na)] for j in range(ne + 1)]
    for j in range(ne):
        for i in range(na):
            az = -math.pi + 2 * math.pi * (i + 0.5) / na
            el = math.radians(-64 + 153 * (j + 0.5) / ne)
            if port(az, el) < 1.0:
                continue
            f = bm.faces.new((grid[j][i], grid[j][(i + 1) % na], grid[j + 1][(i + 1) % na], grid[j + 1][i]))
            if math.degrees(el) < -58:
                f.material_index = 2
    bm.faces.new(grid[ne])
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    shell = C.mesh_obj(name + "_shell", bm, main, smooth_angle=50)
    for s in slots[1:]:
        shell.data.materials.append(C.mat(s))
    m = shell.modifiers.new("thick", "SOLIDIFY")
    m.thickness = 0.012
    m.offset = -1
    objs.append(shell)
    objs.append(C.ball(name + "_dark", 0.118, c, "kit_black", scale=(0.96, 1.08, 1.0)))

    def patch(nm, az0, az1, el0, el1, k, role, n=20, e=6):
        b = bmesh.new()
        g = [[b.verts.new(c + _shell_point(az0 + (az1 - az0) * i / n, el0 + (el1 - el0) * j / e, k)) for i in range(n + 1)] for j in range(e + 1)]
        for j in range(e):
            for i in range(n):
                b.faces.new((g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]))
        o = C.mesh_obj(nm, b, role, smooth_angle=80)
        sm = o.modifiers.new("thick", "SOLIDIFY")
        sm.thickness = 0.005
        sm.offset = 0
        return o

    def ribbon(nm, az0, az1, lo, hi, k, role, n=26, e=4):
        """A strip between two curves lo(az) and hi(az) in degrees: painted graphics."""
        b = bmesh.new()
        g = []
        for j in range(e + 1):
            row = []
            for i in range(n + 1):
                az = az0 + (az1 - az0) * i / n
                row.append(b.verts.new(c + _shell_point(az, math.radians(lo(az) + (hi(az) - lo(az)) * j / e), k)))
            g.append(row)
        for j in range(e):
            for i in range(n):
                b.faces.new((g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]))
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        for f in b.faces:
            if f.normal.dot(f.calc_center_median() - c) < 0:
                f.normal_flip()
        return C.mesh_obj(nm, b, role, smooth_angle=80)

    for s in (-1, 1):
        objs.append(ribbon(f"{name}_slash{s}", s * 1.0, s * 2.75, lambda az: 20 + 24 * math.sin(abs(az) - 0.9), lambda az: 20 + 24 * math.sin(abs(az) - 0.9) + 17 * math.sin((abs(az) - 1.0) / 1.75 * math.pi) ** 0.7, 1.005, second))
        objs.append(ribbon(f"{name}_jaw{s}", s * 0.55, s * 2.0, lambda az: -44, lambda az: -44 + 15 * math.sin((abs(az) - 0.55) / 1.45 * math.pi) ** 0.8, 1.006, second))
    objs.append(ribbon(name + "_vent", -0.36, 0.36, lambda az: -46, lambda az: -22, 1.004, "kit_black", n=10))
    trim = []
    for i in range(49):
        a = 2 * math.pi * i / 48
        trim.append(tuple(c + _shell_point(math.copysign(abs(math.cos(a)) ** 0.62, math.cos(a)) * 1.13, math.radians(6 + 19.5 * math.copysign(abs(math.sin(a)) ** 0.62, math.sin(a))), 0.995)))
    objs.append(C.bent_tube(name + "_trim", trim, 0.0095, "kit_black", res=2, smooth=True))
    # Goggles: a curved lens in a fat frame, the strap round the back of the shell.
    objs.append(patch(name + "_lens", -0.92, 0.92, math.radians(-6), math.radians(18), 0.965, "goggle"))
    rim = []
    for i in range(41):
        a = 2 * math.pi * i / 40
        rim.append(tuple(c + _shell_point(math.copysign(abs(math.cos(a)) ** 0.55, math.cos(a)) * 0.97, math.radians(6 + 13.5 * math.copysign(abs(math.sin(a)) ** 0.6, math.sin(a))), 0.985)))
    objs.append(C.bent_tube(name + "_frame", rim, 0.009, "strap", res=2, smooth=True))
    objs.append(patch(name + "_strap", 1.08, 2 * math.pi - 1.08, math.radians(-2), math.radians(13), 1.018, "strap", n=36, e=2))
    for k in range(3):   # bars across the breather
        el = math.radians(-40 + 8 * k)
        objs.append(C.bent_tube(f"{name}_bar{k}", [tuple(c + _shell_point(az, el, 1.012)) for az in (-0.3, -0.15, 0, 0.15, 0.3)], 0.004, second, res=1, smooth=True))
    if peak:
        b = bmesh.new()
        nx, ny = 12, 10
        g = []
        for j in range(ny + 1):
            v = j / ny
            half = 0.098 - 0.028 * v ** 2
            row = []
            for i in range(nx + 1):
                u = 2 * i / nx - 1
                rib = 0.006 * math.exp(-((abs(u) - 0.45) / 0.14) ** 2) * (1 - v * 0.5)
                row.append(b.verts.new(c + Vector((u * half, 0.055 + 0.20 * v - 0.025 * u * u * v, 0.127 - 0.03 * u * u - 0.03 * v * v + 0.022 * v + rib))))
            g.append(row)
        for j in range(ny):
            for i in range(nx):
                f = b.faces.new((g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]))
                f.material_index = 1 if abs(2 * (i + 0.5) / nx - 1) < 0.3 else 0
        o = C.mesh_obj(name + "_peak", b, main, smooth_angle=60)
        o.data.materials.append(C.mat(second))
        sm = o.modifiers.new("thick", "SOLIDIFY")
        sm.thickness = 0.006
        objs.append(o)
        for s in (-1, 1):
            objs.append(C.orient(C.cyl(f"{name}_screw{s}", 0.013, 0.012, (0, 0, 0), "gunmetal", verts=10, bev=0.002), c + Vector((s * 0.112, 0.04, 0.085)), (s, 0, 0.5)))
    return objs


# --- Body pieces ------------------------------------------------------------------------------

def torso(name, hip, neck, belly=0.0, seed=1.0):
    """Hip to neck, a little hunched: broad at the shoulder blades, narrow at the waist."""
    hip, neck = Vector(hip), Vector(neck)
    up = (neck - hip).normalized()
    back = Vector((1, 0, 0)).cross(up).normalized()
    if back.y > 0:
        back = -back
    L = (neck - hip).length
    path = [hip - up * 0.13 - back * 0.02, hip - up * 0.05 + back * 0.015, hip + up * L * 0.16 + back * 0.012, hip + up * L * 0.36 + back * 0.03, hip + up * L * 0.56 + back * 0.045,
            hip + up * L * 0.74 + back * 0.036, hip + up * L * 0.87 + back * 0.012, neck + up * 0.0, neck + up * 0.05]
    radii = [(0.085, 0.070), (0.158, 0.135), (0.155, 0.120), (0.158, 0.122), (0.182, 0.134), (0.202, 0.132), (0.160, 0.104), (0.072, 0.074), (0.062, 0.066)]

    def roles(t, a):
        if t < 0.215:
            return "pants"
        if t < 0.25:
            return "kit_black"
        if t > 0.86:
            return "kit_black"
        if t > 0.74 and abs(math.cos(a)) > 0.25 + (0.86 - t) * 2.2:
            return "jersey2"
        if abs(math.cos(a)) > 0.90 and t < 0.6:
            return "kit_black"
        return "jersey"
    return loft(name, path, radii, "jersey", rows=60, segs=48, square=2.35, roles=roles,
                push=creases(0.017, [(0.34, 0.13), (0.72, 0.14)], 11.0, seed)), up, back


def arm(name, shoulder, elbow, grip, s, seed=2.0):
    """Sleeves and a glove. Returns (upper arm objects, forearm and hand objects)."""
    shoulder, elbow, grip = Vector(shoulder), Vector(elbow), Vector(grip)
    d = (elbow - shoulder).normalized()
    out = Vector((s, 0, 0.35)).normalized()
    upper = [loft(name + "_up", [shoulder - d * 0.05, shoulder + d * 0.02, shoulder.lerp(elbow, 0.45), shoulder.lerp(elbow, 0.8), elbow + d * 0.03],
                  [(0.052, 0.05), (0.082, 0.078), (0.070, 0.066), (0.060, 0.058), (0.044, 0.044)], "jersey", side=out, rows=24, segs=24,
                  roles=lambda t, a: "jersey2" if t < 0.42 and math.cos(a) > -0.2 else "jersey",
                  push=creases(0.013, [(0.85, 0.25), (0.15, 0.15)], 15.0, seed + s))]
    f = (grip - elbow).normalized()
    wrist = grip - f * 0.075
    fore = [loft(name + "_fo", [elbow - f * 0.03, elbow + f * 0.02, elbow.lerp(wrist, 0.4), elbow.lerp(wrist, 0.8), wrist],
                 [(0.045, 0.045), (0.058, 0.057), (0.058, 0.054), (0.045, 0.042), (0.040, 0.036)], "jersey", side=out, rows=24, segs=24,
                 roles=lambda t, a: "kit_black" if 0.1 < t < 0.42 and math.cos(a) > 0.35 else "jersey",
                 push=creases(0.010, [(0.05, 0.25), (0.85, 0.2)], 16.0, seed * 2 + s))]
    bar = Vector((1, 0, 0))
    over = (Vector((0, 0, 1)) - f * f.z).normalized()       # the back of the hand
    fore.append(loft(name + "_cuff", [wrist - f * 0.035, wrist - f * 0.005, wrist + f * 0.012], [(0.044, 0.040), (0.045, 0.040), (0.036, 0.030)], "kit_black", side=bar, rows=6, segs=18))
    top = grip + over * 0.028
    fore.append(loft(name + "_palm", [wrist - f * 0.005, wrist + f * 0.03 + over * 0.01, top - f * 0.012, top + f * 0.022],
                     [(0.032, 0.027), (0.043, 0.026), (0.047, 0.020), (0.043, 0.012)], "glove", side=bar, rows=10, segs=18, square=2.8,
                     roles=lambda t, a: "jersey2" if t > 0.35 and math.sin(a) * (1 if bar.cross(f).dot(over) < 0 else -1) > 0.4 else "glove"))
    for k in range(4):   # fingers over the front of the grip and under it
        x = (k - 1.5) * 0.0215
        pts = []
        for ang in (20, -15, -55, -95, -140, -175):
            a = math.radians(ang)
            pts.append(tuple(grip + bar * x + (over * math.sin(a + math.pi / 2) * 0.034 - f * math.cos(a + math.pi / 2) * 0.034)))
        fore.append(C.bent_tube(f"{name}_finger{k}", pts, 0.0115, "glove", res=2, smooth=True))
        fore.append(C.ball(f"{name}_knuckle{k}", 0.0135, Vector(pts[1]), "kit_black"))
    fore.append(C.bent_tube(name + "_thumb", [tuple(grip - f * 0.02 - bar * s * 0.045), tuple(grip - over * 0.028 - bar * s * 0.05), tuple(grip + f * 0.022 - over * 0.018 - bar * s * 0.045)], 0.013, "glove", res=2, smooth=True))
    return upper, fore


def leg(name, hip, knee, foot, s, seed=3.0):
    """Race trousers with a knee guard's bulge, and a tall buckled boot on the peg."""
    hip, knee, foot = Vector(hip), Vector(knee), Vector(foot)
    d = (knee - hip).normalized()
    fwd = Vector((0, 1, 0))
    front = lambda t, a: math.sin(a)
    thigh = [loft(name + "_thigh", [hip - d * 0.07, hip + d * 0.02, hip.lerp(knee, 0.4), hip.lerp(knee, 0.78), knee + d * 0.03],
                  [(0.085, 0.09), (0.108, 0.112), (0.098, 0.102), (0.078, 0.082), (0.062, 0.066)], "pants", rows=36, segs=30,
                  roles=lambda t, a: "jersey" if 0.3 < t < 0.72 and s * math.cos(a) > 0.72 else "kit_black" if s * math.cos(a) < -0.75 else "pants",
                  push=creases(0.016, [(0.12, 0.2), (0.88, 0.2)], 12.0, seed + s))]
    ankle = foot + Vector((0, 0, 0.08))
    g = (ankle - knee).normalized()
    top = knee.lerp(ankle, 0.36)
    shin = [loft(name + "_knee", [knee - g * 0.055, knee, knee + g * 0.07, top + g * 0.05], [(0.050, 0.052), (0.075, 0.080), (0.074, 0.078), (0.064, 0.068)], "pants", rows=20, segs=26,
                 roles=lambda t, a: "kit_black" if 0.12 < t < 0.62 and math.sin(a) < -0.45 else "pants",
                 push=creases(0.011, [(0.75, 0.3)], 16.0, seed * 3 + s))]
    shin.append(loft(name + "_boot", [top - g * 0.012, top + g * 0.01, top.lerp(ankle, 0.45), top.lerp(ankle, 0.85), ankle - Vector((0, 0, 0.03))],
                     [(0.070, 0.074), (0.074, 0.080), (0.063, 0.070), (0.052, 0.062), (0.050, 0.066)], "boot", rows=20, segs=26, square=2.5,
                     roles=lambda t, a: "boot2" if t > 0.08 and math.sin(a) < -0.62 else "kit_black" if t < 0.07 else "boot"))
    base = foot + Vector((0, 0, 0.035))
    shin.append(loft(name + "_foot", [base + fwd * y + Vector((0, 0, z)) for y, z in ((-0.095, 0.008), (-0.06, 0.014), (0.02, 0.02), (0.09, 0.006), (0.15, -0.004), (0.185, -0.006))],
                     [(0.030, 0.034), (0.046, 0.052), (0.047, 0.056), (0.050, 0.040), (0.045, 0.032), (0.020, 0.016)], "boot", rows=20, segs=22, square=2.6,
                     roles=lambda t, a: "boot2" if t > 0.72 else "boot"))
    shin.append(loft(name + "_sole", [base + fwd * y + Vector((0, 0, -0.037)) for y in (-0.105, -0.06, 0.03, 0.12, 0.19)],
                     [(0.030, 0.009), (0.048, 0.011), (0.046, 0.011), (0.052, 0.011), (0.022, 0.008)], "kit_black", rows=12, segs=16, square=5.0))
    for k, u in enumerate((0.2, 0.47, 0.74)):   # straps and buckles
        c = top.lerp(ankle, u)
        w = _ease([(0.074, 0.080), (0.063, 0.070), (0.052, 0.062)], u)
        shin.append(loft(f"{name}_strap{k}", [c - g * 0.014, c, c + g * 0.014], [(w[0] + 0.004, w[1] + 0.004)] * 3, "strap", rows=2, segs=26, square=2.5))
        shin.append(C.box(f"{name}_buckle{k}", (0.014, 0.045, 0.026), c + Vector((s * (w[0] + 0.007), 0.012, 0)), "alloy", bev=0.004))
    return thigh, shin


def rider(hip, chest, neck, grips, knees, feet, number=None):
    """A seated rider as the separate segments the game's RiderRig poses (see common.build_rider)."""
    hip, chest, neck = Vector(hip), Vector(chest), Vector(neck)
    body, up, back = torso("rider_t", hip, neck)
    extra = [body]
    if number:
        n = C.text("rider_num", number, hip.lerp(neck, 0.60) + back * 0.3, 0.25, back, up, "white", bold=0.02, spacing=1.12)
        extra.append(on_surface(n, body))
    # Neck brace.
    ring = [tuple(neck - up * 0.012 + Vector((math.cos(a) * 0.105, 0, 0)) + back * (-math.sin(a) * 0.105) + up * 0.012 * math.cos(2 * a)) for a in [2 * math.pi * k / 24 for k in range(25)]]
    extra.append(C.bent_tube("rider_brace", ring, 0.022, "kit_black", res=3, smooth=True))
    C.reorigin(C.join("rider_torso", extra), hip)
    C.reorigin(C.join("rider_head", helmet("rider_h", neck + Vector((0, 0.05, 0.14)))), neck)
    for s in (-1, 1):
        side = "l" if s < 0 else "r"
        shoulder = chest + Vector((s * 0.185, 0.0, 0.015))
        grip = Vector(grips[s])
        elbow = shoulder.lerp(grip, 0.5) + Vector((s * 0.12, -0.05, -0.03))
        upper, fore = arm(f"rider_a{side}", shoulder, elbow, grip, s)
        C.reorigin(C.join(f"rider_upper_{side}", upper), shoulder)
        C.reorigin(C.join(f"rider_fore_{side}", fore), elbow)
        C.empty(f"rider_grip_{side}", grip)
        h = hip + Vector((s * 0.095, 0, -0.02))
        thigh, shin = leg(f"rider_l{side}", h, knees[s], feet[s], s)
        C.reorigin(C.join(f"rider_thigh_{side}", thigh), h)
        C.reorigin(C.join(f"rider_shin_{side}", shin), Vector(knees[s]))
        C.empty(f"rider_foot_{side}", Vector(feet[s]) + Vector((0, 0, 0.08)))


def driver(name, hip, wheel_c):
    """A belted driver at the wheel, for the cars. Static: joined into the body."""
    hip, wheel_c = Vector(hip), Vector(wheel_c)
    neck = hip + Vector((0, -0.02, 0.56))
    body, up, back = torso(name + "_t", hip, neck)
    objs = [body] + helmet(name + "_h", neck + Vector((0, 0.03, 0.14)), peak=False)
    for s in (-1, 1):   # harness
        pts = [neck + Vector((s * 0.085, -0.10, -0.02)), neck + Vector((s * 0.095, 0.02, -0.035)), neck + Vector((s * 0.085, 0.125, -0.14)), hip + Vector((s * 0.03, 0.15, 0.14))]
        objs.append(loft(f"{name}_belt{s}", pts, [(0.024, 0.006)] * 4, "strap", rows=14, segs=8, square=6.0))
        shoulder = neck + Vector((s * 0.185, 0, -0.11))
        grip = wheel_c + Vector((s * 0.15, 0, 0.02))
        elbow = shoulder.lerp(grip, 0.5) + Vector((s * 0.09, -0.02, -0.09))
        upper, fore = arm(f"{name}_a{s}", shoulder, elbow, grip, s)
        objs += upper + fore
    return objs
