#!/usr/bin/env python3
"""Bake a track definition (tools/track/<name>.json) into terrain data for Godot.

    python3 tools/track/bake_track.py tools/track/rustback_ridge.json tracks/rustback [--preview out.png]

Writes into the output folder:
  height.bin   float32 little-endian, FINE x FINE metres of terrain at 1 m, rows along +z
  far.bin      float32, FAR x FAR at 8 m: the mountains out to the horizon (fine area included)
  splat.png    RGBA8 over the fine area: R road, G mud, B across-track coordinate, A rock line
  track.json   the racing lines sampled every 2 m (position, width, bank, corner radius),
               the branch, water pools and prop spots
The Godot side (scripts/terrain.gd, scripts/track.gd) reads these; nothing here is needed at runtime.
"""
import argparse
import json
import math
import os

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

FINE = 1536          # px, 1 m each
FAR = 1024           # px, 8 m each
FAR_RES = 8.0
STEP = 1.0           # internal track sampling, metres
OUT_STEP = 2         # every Nth internal sample goes to track.json


# --- noise ---------------------------------------------------------------------------

def _hash(ix, iz, seed):
    h = (ix.astype(np.int64) * 374761393 + iz.astype(np.int64) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFFFF).astype(np.float64) / float(0xFFFFFF)


def gradient_noise(x, z, seed):
    """Perlin-style gradient noise in [0, 1]."""
    ix = np.floor(x).astype(np.int64)
    iz = np.floor(z).astype(np.int64)
    fx = x - ix
    fz = z - iz

    def grad(hx, hz, dx, dz):
        a = _hash(hx, hz, seed) * 6.283185307
        return np.cos(a) * dx + np.sin(a) * dz

    ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    uz = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    n00 = grad(ix, iz, fx, fz)
    n10 = grad(ix + 1, iz, fx - 1, fz)
    n01 = grad(ix, iz + 1, fx, fz - 1)
    n11 = grad(ix + 1, iz + 1, fx - 1, fz - 1)
    nx0 = n00 + (n10 - n00) * ux
    nx1 = n01 + (n11 - n01) * ux
    return np.clip((nx0 + (nx1 - nx0) * uz) * 0.75 + 0.5, 0.0, 1.0)


_ROT = (math.cos(0.65), math.sin(0.65))


def fbm(x, z, seed, octaves, lacunarity=2.0, gain=0.5):
    total = np.zeros_like(x)
    amp = 1.0
    norm = 0.0
    c, s_ = _ROT
    for o in range(octaves):
        total += amp * gradient_noise(x, z, seed + o * 101)
        norm += amp
        amp *= gain
        # Rotate each octave so the lattice axes never line up into a grid.
        x, z = (x * c - z * s_) * lacunarity + 17.3, (x * s_ + z * c) * lacunarity - 9.1
    return total / norm


def ridged(x, z, seed, octaves):
    total = np.zeros_like(x)
    amp = 1.0
    norm = 0.0
    c, s_ = _ROT
    for o in range(octaves):
        n = 1.0 - np.abs(gradient_noise(x, z, seed + o * 57) * 2.0 - 1.0)
        total += amp * n * n
        norm += amp
        amp *= 0.5
        x, z = (x * c - z * s_) * 2.03 + 3.7, (x * s_ + z * c) * 2.03 - 5.3
    return total / norm


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def natural(x, z, seed):
    """Desert badlands: rolling basins, ridged mountains, terraced mesas, and a ring of
    high peaks around the arena so the world ends in mountains, not an edge."""
    wx = x + 120.0 * (fbm(x / 500.0, z / 500.0, seed + 201, 3) - 0.5)
    wz = z + 120.0 * (fbm(x / 500.0 + 9.0, z / 500.0, seed + 202, 3) - 0.5)
    base = fbm(wx / 650.0, wz / 650.0, seed, 5)
    ridge = ridged(wx / 420.0, wz / 420.0, seed + 7, 5)
    h = 8.0 + 38.0 * base + 70.0 * ridge ** 1.6
    # Mesas: flat-topped benches with steep steps between them.
    step = 13.0
    t = h / step
    frac = t - np.floor(t)
    mesa = fbm(wx / 300.0, wz / 300.0, seed + 41, 2)   # only some areas are terraced
    terr = (np.floor(t) + smoothstep(0.55, 0.92, frac)) * step
    h = h + (terr - h) * smoothstep(0.45, 0.65, mesa) * 0.85
    r = np.sqrt(x * x + z * z)
    ring = smoothstep(640.0, 980.0, r)
    h += ring * (90.0 + 150.0 * ridged(x / 300.0, z / 300.0, seed + 31, 5))
    far_ring = smoothstep(1800.0, 3200.0, r)
    h += far_ring * 260.0 * fbm(x / 1500.0, z / 1500.0, seed + 77, 4)
    # Fine grit so flat ground isn't billiard-table flat.
    h += 0.6 * fbm(x / 9.0, z / 9.0, seed + 99, 3)
    return h


# --- spline --------------------------------------------------------------------------

def catmull_rom(points, closed):
    """Dense samples through the control points, with each sample's control-point parameter."""
    p = np.asarray(points, dtype=np.float64)
    n = len(p)
    out = []
    params = []
    segs = n if closed else n - 1
    for i in range(segs):
        if closed:
            p0, p1, p2, p3 = p[(i - 1) % n], p[i], p[(i + 1) % n], p[(i + 2) % n]
        else:
            p0 = p[max(i - 1, 0)]
            p1 = p[i]
            p2 = p[i + 1]
            p3 = p[min(i + 2, n - 1)]
        length = np.linalg.norm(p2[:3] - p1[:3])
        m = max(int(length / 0.25), 4)
        t = np.linspace(0.0, 1.0, m, endpoint=False)[:, None]
        seg = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)
        out.append(seg)
        params.append(i + t[:, 0])
    if not closed:
        out.append(p[-1][None, :])
        params.append(np.array([n - 1.0]))
    return np.concatenate(out), np.concatenate(params)


def resample(dense, params, step, closed):
    xyz = dense[:, [0, 2, 1]]  # x, y(height), z  -> keep as (x, y, z) ordering below
    pts3 = np.stack([dense[:, 0], dense[:, 2], dense[:, 1]], axis=1)
    if closed:
        pts3_c = np.vstack([pts3, pts3[:1]])
        seglen = np.linalg.norm(np.diff(pts3_c, axis=0), axis=1)
    else:
        seglen = np.linalg.norm(np.diff(pts3, axis=0), axis=1)
    s = np.concatenate([[0.0], np.cumsum(seglen)])
    total = s[-1]
    count = int(total / step) if closed else int(total / step) + 1
    targets = np.arange(count) * (total / count if closed else step)
    if not closed:
        targets = np.linspace(0.0, total, count)
    cols = []
    src = np.vstack([dense, dense[:1]]) if closed else dense
    for c in range(src.shape[1]):
        cols.append(np.interp(targets, s, src[:, c]))
    par_src = np.concatenate([params, [params[0] + len(params) and params[-1] + (params[-1] - params[-2])]]) if closed else params
    if closed:
        par_src = np.concatenate([params, [float(np.ceil(params[-1]))]])
    par = np.interp(targets, s, par_src)
    out = np.stack(cols, axis=1)
    return out, par, total


def frames(samples, closed):
    """Tangent, right vector and signed curvature (1/m, positive turning left) per sample."""
    x, z, y = samples[:, 0], samples[:, 1], samples[:, 2]
    p = np.stack([x, y, z], axis=1)
    if closed:
        nxt = np.roll(p, -1, axis=0)
        prv = np.roll(p, 1, axis=0)
    else:
        nxt = np.vstack([p[1:], p[-1:] + (p[-1:] - p[-2:-1])])
        prv = np.vstack([p[:1] - (p[1:2] - p[:1]), p[:-1]])
    t = nxt - prv
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    flat = t.copy()
    flat[:, 1] = 0
    flat /= np.linalg.norm(flat, axis=1, keepdims=True)
    right = np.stack([-flat[:, 2], np.zeros(len(flat)), flat[:, 0]], axis=1)
    # Heading change over a window, for curvature that ignores sampling noise.
    w = 6
    if closed:
        f2 = np.roll(flat, -w, axis=0)
        f1 = np.roll(flat, w, axis=0)
    else:
        idx = np.arange(len(flat))
        f2 = flat[np.minimum(idx + w, len(flat) - 1)]
        f1 = flat[np.maximum(idx - w, 0)]
    cross_y = f1[:, 2] * f2[:, 0] - f1[:, 0] * f2[:, 2]
    dot = np.sum(f1 * f2, axis=1)
    angle = np.arctan2(cross_y, dot)
    curv = -angle / (2 * w * STEP)   # positive = turning left
    return p, t, right, curv


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("spec")
    ap.add_argument("out")
    ap.add_argument("--preview")
    args = ap.parse_args()
    spec = json.load(open(args.spec))
    seed = spec.get("seed", 1)
    os.makedirs(args.out, exist_ok=True)

    # Main loop.
    main_pts = np.array(spec["main"], dtype=np.float64)   # x, z, y, w
    dense, dpar = catmull_rom(main_pts, closed=True)
    main_s, main_par, main_len = resample(dense, dpar, STEP, closed=True)
    n_main = len(main_s)
    print(f"main loop: {main_len:.0f} m, {n_main} samples")

    def s_at(param):
        """Arc-length index of a control-point parameter on the main loop."""
        return int(np.argmin(np.abs(((main_par - param + len(main_pts) / 2) % len(main_pts)) - len(main_pts) / 2)))

    # Height offsets along the main loop from features.
    dh = np.zeros(n_main)
    mud = np.zeros(n_main)
    rock = np.zeros(n_main)
    wall = np.zeros(n_main)
    ridge = np.zeros(n_main)
    blend = np.full(n_main, 30.0)
    berm = np.full(n_main, 0.9)
    idx = np.arange(n_main)
    water = []
    ravines = []
    for f in spec.get("features", []):
        if f["type"] == "crest":
            c = s_at(f["at"])
            d = (idx - c + n_main // 2) % n_main - n_main // 2
            dh += f["height"] * np.exp(-(d / (f["length"] / 2.5)) ** 2)
        elif f["type"] == "whoops":
            a, b = s_at(f["from"]), s_at(f["to"])
            span = (idx - a) % n_main
            length = (b - a) % n_main
            inside = span < length
            env = np.sin(np.pi * np.clip(span / max(length, 1), 0, 1)) ** 0.5
            dh += np.where(inside, f["amplitude"] * env * (0.5 - 0.5 * np.cos(2 * np.pi * span * STEP / f["wavelength"])), 0.0)
        elif f["type"] == "jump":
            c = s_at(f["at"])
            d = ((idx - c + n_main // 2) % n_main - n_main // 2) * STEP
            kl = f["kicker_length"]
            gap = f["gap"]
            # Kicker: rises over kl metres, ends at the gap's near edge.
            kick = np.where((d > -kl - gap / 2) & (d <= -gap / 2), f["kicker"] * np.clip((d + kl + gap / 2) / kl, 0, 1) ** 2.0, 0.0)
            # Gap: a rounded gully, deep enough to look scary, shallow-sided enough that
            # anyone who comes up short can drive out of it.
            g = np.abs(d) / (gap / 2)
            trench = np.where(g < 1.0, -f["depth"] * (0.5 + 0.5 * np.cos(np.pi * np.clip(g, 0, 1))), 0.0)
            # Landing: a long down-slope from the far lip, so it doesn't hurt.
            land = np.where((d > gap / 2) & (d < gap / 2 + 45), 1.6 * (1 - (d - gap / 2) / 45.0) ** 1.5, 0.0)
            dh += kick + trench + land
            p = main_s[c]
            ravines.append((c, f["depth"], gap))
        elif f["type"] == "canyon":
            a, b = s_at(f["from"]), s_at(f["to"])
            inside = ((idx - a) % n_main) < ((b - a) % n_main)
            ramp = np.minimum((idx - a) % n_main, (b - idx) % n_main) * STEP
            k = np.clip(ramp / 60.0, 0, 1) * inside
            wall = np.maximum(wall, f["wall"] * k)
            blend = np.where(inside, 30.0 + (f["blend"] - 30.0) * k, blend)
            berm = np.where(inside, 0.5, berm)
            rock = np.maximum(rock, 0.45 * k)
        elif f["type"] == "ridge":
            a, b = s_at(f["from"]), s_at(f["to"])
            inside = ((idx - a) % n_main) < ((b - a) % n_main)
            ramp = np.minimum((idx - a) % n_main, (b - idx) % n_main) * STEP
            k = np.clip(ramp / 60.0, 0, 1) * inside
            ridge = np.maximum(ridge, f["drop"] * k)
            blend = np.where(inside, 30.0 + (8.0 - 30.0) * k, blend)
            berm = np.where(inside, 0.6, berm)
        elif f["type"] == "mud":
            a, b = s_at(f["from"]), s_at(f["to"])
            inside = ((idx - a) % n_main) < ((b - a) % n_main)
            ramp = np.minimum((idx - a) % n_main, (b - idx) % n_main) * STEP
            mud = np.maximum(mud, inside * np.clip(ramp / 25.0, 0, 1))
        elif f["type"] == "water":
            c = s_at(f["at"])
            d = ((idx - c + n_main // 2) % n_main - n_main // 2) * STEP
            dh -= f["depth"] * 1.6 * smoothstep(f["length"] / 2 + 12, f["length"] / 2 - 6, np.abs(d))
            water.append({"index": int(c), "length": f["length"], "depth": f["depth"]})
        elif f["type"] == "start":
            c = s_at(f["at"])
            d = ((idx - c + n_main // 2) % n_main - n_main // 2) * STEP
            # Flatten the grid area.
            dh *= 1 - smoothstep(90, 60, np.abs(d))
    # Smooth the main loop's heights so control-point kinks don't become ledges.
    main_s[:, 2] = ndimage.gaussian_filter1d(main_s[:, 2], 6, mode="wrap")
    p_main, t_main, r_main, curv_main = frames(main_s, closed=True)
    curv_main = ndimage.gaussian_filter1d(curv_main, 8, mode="wrap")
    bank_main = np.clip(curv_main * 9.0, -0.14, 0.14)   # rad; positive = right side higher (left turn)
    bank_main = ndimage.gaussian_filter1d(bank_main, 10, mode="wrap")
    surf_y_main = p_main[:, 1] + dh
    width_main = main_s[:, 3]

    # Branch: an open spline from the main loop out through its own points and back.
    br = spec.get("branch")
    branch = None
    if br:
        a, b = s_at(br["from"]), s_at(br["to"])
        def main_ctrl(i):
            return [p_main[i % n_main, 0], p_main[i % n_main, 2], surf_y_main[i % n_main], width_main[i % n_main]]
        ctrl = [main_ctrl(a - 30), main_ctrl(a)] + [list(q) for q in br["points"]] + [main_ctrl(b), main_ctrl(b + 30)]
        bdense, bpar = catmull_rom(np.array(ctrl), closed=False)
        bs, bpar2, blen = resample(bdense, bpar, STEP, closed=False)
        # Keep only the part between the two junctions.
        keep = (bpar2 >= 1.0) & (bpar2 <= len(ctrl) - 2.0)
        bs = bs[keep]
        bs[:, 2] = ndimage.gaussian_filter1d(bs[:, 2], 6, mode="nearest")
        p_b, t_b, r_b, curv_b = frames(bs, closed=False)
        curv_b = ndimage.gaussian_filter1d(curv_b, 8, mode="nearest")
        bank_b = ndimage.gaussian_filter1d(np.clip(curv_b * 9.0, -0.14, 0.14), 10, mode="nearest")
        nb = len(bs)
        main_span = (b - a) % n_main
        branch = {
            "p": p_b, "t": t_b, "r": r_b, "curv": curv_b, "bank": bank_b, "w": bs[:, 3],
            "surf_y": p_b[:, 1], "from": a, "to": b,
            "main_index": (a + np.linspace(0, main_span, nb)).astype(np.int64) % n_main,
            "rock": 1.0 if br.get("surface") == "rock" else 0.0,
        }
        print(f"branch: {blen:.0f} m, {nb} samples, main {a}->{b}")

    # --- terrain ---------------------------------------------------------------------
    half = FINE / 2.0
    coords = (np.arange(FINE) - (FINE - 1) / 2.0)
    gx, gz = np.meshgrid(coords, coords)       # [row=z, col=x]
    print("natural terrain...")
    nat = natural(gx, gz, seed)

    # All track samples in one KD-tree: main then branch.
    P = [p_main]
    R = [r_main]
    W = [width_main]
    SY = [surf_y_main]
    BANK = [bank_main]
    WALL = [wall]
    RIDGE = [ridge]
    BLEND = [blend]
    BERM = [berm]
    MUD = [mud]
    ROCK = [rock]
    if branch:
        nb = len(branch["p"])
        P.append(branch["p"])
        R.append(branch["r"])
        W.append(branch["w"])
        SY.append(branch["surf_y"])
        BANK.append(branch["bank"])
        WALL.append(np.zeros(nb))
        RIDGE.append(np.full(nb, float(br.get("ridge", 0.0))))
        BLEND.append(np.full(nb, 8.0 if br.get("ridge") else 22.0))
        BERM.append(np.full(nb, 0.6))
        MUD.append(np.zeros(nb))
        ROCK.append(np.full(nb, branch["rock"]))
    P = np.concatenate(P)
    R = np.concatenate(R)
    W = np.concatenate(W)
    SY = np.concatenate(SY)
    BANK = np.concatenate(BANK)
    WALL = np.concatenate(WALL)
    RIDGE = np.concatenate(RIDGE)
    BLEND = np.concatenate(BLEND)
    BERM = np.concatenate(BERM)
    MUD = np.concatenate(MUD)
    ROCK = np.concatenate(ROCK)

    print("carving track...")
    tree = cKDTree(P[:, [0, 2]])
    cells = np.stack([gx.ravel(), gz.ravel()], axis=1)
    dist, k = tree.query(cells, k=1)
    dist = dist.reshape(FINE, FINE)
    k = k.reshape(FINE, FINE)
    dx = gx - P[k, 0]
    dz = gz - P[k, 2]
    lat = dx * R[k, 0] + dz * R[k, 2]
    d = np.sqrt(dx * dx + dz * dz)
    hw = W[k] / 2.0
    lat_c = np.clip(lat, -hw, hw)
    road_h = SY[k] - lat_c * np.tan(BANK[k]) - 0.12 * (lat_c / hw) ** 2
    # Ruts: two shallow grooves where the wheels run, plus a racing-line groove.
    ruts = -0.06 * (np.exp(-((np.abs(lat_c) - hw * 0.35) / 0.9) ** 2))
    road_h = road_h + ruts
    over = np.maximum(d - hw, 0.0)
    berm_h = BERM[k] * np.where(over < 7.0, np.sin(np.pi * np.clip(over / 7.0, 0, 1)) ** 1.5, 0.0)
    edge_h = SY[k] - np.sign(lat) * hw * np.tan(BANK[k]) - 0.12
    near = np.where(over > 0, edge_h + berm_h, road_h)
    # Canyon walls: the natural ground beside the track is pushed up to a cliff.
    # Fades out again past ~100 m so it's a canyon, not a plateau.
    rim = smoothstep(BLEND[k] + 110.0, BLEND[k] + 40.0, over)
    cliff = np.maximum(nat, SY[k] + WALL[k] * (0.75 + 0.5 * fbm(gx / 40.0, gz / 40.0, seed + 5, 3)))
    nat_local = np.where(WALL[k] > 0, nat + (cliff - nat) * rim, nat)
    # Ridges: the ground beside the road falls away below it, a steep drop within ~50 m of
    # the shoulder easing back into the natural landscape further out.
    fall = SY[k] - RIDGE[k] * smoothstep(4.0, 50.0, over) - 2.0 * smoothstep(0.0, 6.0, over)
    away = smoothstep(BLEND[k] + 190.0, BLEND[k] + 80.0, over)
    nat_local = np.where(RIDGE[k] > 0, nat_local + (np.minimum(nat_local, fall) - nat_local) * away, nat_local)
    tb = smoothstep(2.0, BLEND[k], over)
    h = near + (nat_local - near) * tb
    # Ravines across the track at jumps, so the gap is a real gully and not a pothole.
    for (c, depth, gap) in ravines:
        cp = p_main[c]
        tv = t_main[c]
        rel_x = gx - cp[0]
        rel_z = gz - cp[2]
        along = rel_x * tv[0] + rel_z * tv[2]
        side = np.abs(rel_x * r_main[c, 0] + rel_z * r_main[c, 2])
        # Only beside the road: the road itself keeps its own smooth dip (from the jump feature),
        # so there's no flat-bottomed trench with a wall to drive into on the far side.
        mask = smoothstep(gap / 2 + 6, gap / 2 - 2, np.abs(along)) * smoothstep(90.0, 40.0, side) * smoothstep(W[c] / 2 - 1.0, W[c] / 2 + 6.0, side)
        target = surf_y_main[c] - 1.0
        h = np.where(mask > 0, h + (np.minimum(h, target) - h) * mask, h)

    # --- splat -----------------------------------------------------------------------
    road = 1.0 - smoothstep(-1.0, 2.0, d - hw)
    mudmask = MUD[k] * (1.0 - smoothstep(4.0, 14.0, over))
    mudmask *= 0.55 + 0.45 * fbm(gx / 6.0, gz / 6.0, seed + 11, 3)
    mudmask = np.clip(mudmask * 1.6, 0, 1)
    across = np.clip(lat / np.maximum(hw, 1.0) * 0.5 + 0.5, 0, 1)
    rockmask = ROCK[k] * road
    water_out = []
    for wdef in water:
        c = wdef["index"]
        cp = p_main[c]
        level = surf_y_main[c] + wdef["depth"] * 1.6 - wdef["depth"] + 0.05
        level = float(surf_y_main[c] + wdef["depth"])
        # The pool fills the dip; a little wider than the track.
        rel = np.sqrt((gx - cp[0]) ** 2 + (gz - cp[2]) ** 2)
        pool = (h < level) & (rel < wdef["length"] * 1.2)
        mudmask = np.maximum(mudmask, ndimage.binary_dilation(pool, iterations=4) * 1.0)
        water_out.append({"center": [float(cp[0]), level, float(cp[2])], "radius": wdef["length"] * 1.2,
                          "index": int(c)})

    splat = np.stack([road, mudmask, across, rockmask], axis=-1)
    splat_img = (np.clip(splat, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(splat_img, "RGBA").save(os.path.join(args.out, "splat.png"))

    # Far map, with the carved fine terrain dropped in so the two agree where they overlap.
    far_coords = (np.arange(FAR) - (FAR - 1) / 2.0) * FAR_RES
    fx, fz = np.meshgrid(far_coords, far_coords)
    print("far terrain...")
    far = natural(fx, fz, seed)
    small = ndimage.zoom(h, 1.0 / FAR_RES, order=1)
    off = (FAR - small.shape[0]) // 2
    far[off:off + small.shape[0], off:off + small.shape[1]] = small

    h.astype("<f4").tofile(os.path.join(args.out, "height.bin"))
    far.astype("<f4").tofile(os.path.join(args.out, "far.bin"))

    # --- track.json ------------------------------------------------------------------
    def line(p, w, bank, curv, surf_y, extra=None):
        sel = slice(None, None, OUT_STEP)
        radius = np.clip(1.0 / np.maximum(np.abs(curv), 1e-4), 8.0, 2000.0)
        radius = ndimage.minimum_filter1d(radius, 9)
        out = {
            "points": [[round(float(a), 3), round(float(b), 3), round(float(c), 3)] for a, b, c in zip(p[sel, 0], surf_y[sel], p[sel, 2])],
            "width": [round(float(v), 2) for v in w[sel]],
            "bank": [round(float(v), 4) for v in bank[sel]],
            "radius": [round(float(v), 1) for v in radius[sel]],
        }
        if extra:
            out.update(extra)
        return out

    track = {
        "name": spec["name"],
        "laps": spec.get("laps", 3),
        "step": STEP * OUT_STEP,
        "fine_size": FINE,
        "far_size": FAR,
        "far_res": FAR_RES,
        "main": line(p_main, width_main, bank_main, curv_main, surf_y_main),
        "water": water_out,
    }
    if branch:
        track["branch"] = line(branch["p"], branch["w"], branch["bank"], branch["curv"], branch["surf_y"], {
            "main_index": [int(v) // OUT_STEP for v in branch["main_index"][::OUT_STEP]],
            "from": int(branch["from"]) // OUT_STEP,
            "to": int(branch["to"]) // OUT_STEP,
        })

    # Prop spots: boulders off the road, tyre stacks and banners on the outside of corners.
    rng = np.random.default_rng(seed)
    props = {"boulder": [], "banner": [], "tyres": [], "wreck": [], "deadtree": [], "scrapwall": []}
    slope_y, slope_x = np.gradient(h)
    slope = np.sqrt(slope_x ** 2 + slope_y ** 2)
    for _ in range(9000):
        i, j = rng.integers(8, FINE - 8, size=2)
        if road[j, i] > 0.01 or over[j, i] < 9.0:
            continue
        x, z = float(coords[i]), float(coords[j])
        if math.hypot(x, z) > 900:
            continue
        y = float(h[j, i])
        o = float(over[j, i])
        if slope[j, i] > 0.9:
            if rng.random() < 0.4:
                props["boulder"].append([x, y, z, float(rng.uniform(2.5, 7.0)), float(rng.uniform(0, 6.283))])
        elif o < 40 and rng.random() < 0.25:
            props["boulder"].append([x, y, z, float(rng.uniform(0.8, 3.2)), float(rng.uniform(0, 6.283))])
        elif o < 120 and rng.random() < 0.06:
            props["deadtree"].append([x, y, z, float(rng.uniform(0.8, 1.4)), float(rng.uniform(0, 6.283))])
        elif o < 60 and rng.random() < 0.012:
            props["wreck"].append([x, y, z, 1.0, float(rng.uniform(0, 6.283))])
    for i in range(0, n_main, 3):
        c = curv_main[i]
        if abs(c) > 1 / 120.0 and rng.random() < 0.35:
            side = -1.0 if c > 0 else 1.0   # outside of the corner
            off = width_main[i] / 2 + 4.0
            px = p_main[i, 0] + r_main[i, 0] * off * side
            pz = p_main[i, 2] + r_main[i, 2] * off * side
            j_, i_ = int(round(pz + (FINE - 1) / 2)), int(round(px + (FINE - 1) / 2))
            if 0 <= i_ < FINE and 0 <= j_ < FINE:
                yaw = math.atan2(t_main[i, 0], t_main[i, 2])
                props["tyres"].append([float(px), float(h[j_, i_]), float(pz), 1.0, yaw])
    for i in range(0, n_main, 40):
        if rng.random() < 0.5:
            continue
        side = 1.0 if rng.random() < 0.5 else -1.0
        off = width_main[i] / 2 + 8.0
        px = p_main[i, 0] + r_main[i, 0] * off * side
        pz = p_main[i, 2] + r_main[i, 2] * off * side
        j_, i_ = int(round(pz + (FINE - 1) / 2)), int(round(px + (FINE - 1) / 2))
        if 0 <= i_ < FINE and 0 <= j_ < FINE:
            yaw = math.atan2(t_main[i, 0], t_main[i, 2])
            kind = "banner" if rng.random() < 0.6 else "scrapwall"
            props[kind].append([float(px), float(h[j_, i_]), float(pz), 1.0, yaw])
    track["props"] = props
    with open(os.path.join(args.out, "track.json"), "w") as f:
        json.dump(track, f, separators=(",", ":"))
    print("props:", {k: len(v) for k, v in props.items()})
    print(f"height range {h.min():.1f} .. {h.max():.1f}")

    if args.preview:
        ys, xs = np.gradient(h)
        shade = np.clip(0.6 + (-xs * 0.7 - ys * 0.7) * 0.8, 0, 1)
        hn = (h - h.min()) / (h.max() - h.min())
        rgb = np.stack([0.75 * hn + 0.25, 0.55 * hn + 0.2, 0.35 * hn + 0.15], axis=-1) * shade[..., None]
        rgb = rgb * (1 - road[..., None] * 0.5) + road[..., None] * np.array([0.9, 0.5, 0.25]) * 0.5
        rgb = rgb * (1 - mudmask[..., None] * 0.6) + mudmask[..., None] * np.array([0.2, 0.15, 0.1]) * 0.6
        img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB")
        img.save(args.preview)
        print("preview:", args.preview)


if __name__ == "__main__":
    main()
