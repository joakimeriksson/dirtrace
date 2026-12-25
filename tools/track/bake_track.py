#!/usr/bin/env python3
"""Bake a track definition (tools/track/<id>.json) into terrain data for Godot.

    python3 tools/track/bake_track.py tools/track/rustback_ridge.json tracks/rustback

Writes into the output folder:
  height.bin   float32 little-endian, FINE x FINE metres of terrain at 1 m, rows along +z
  far.bin      float32, FAR x FAR at 8 m: the mountains out to the horizon (fine area included)
  splat.png    RGBA8 over the fine area: R road, G mud, B across-track coordinate, A rock line
  growth.png   RGB8, only with "growth" in the terrain: R grass, G forest floor, B heather and moss
  map.png      a shaded map of the track, for the track-select screen
  track.json   the racing lines sampled every 2 m (position, width, bank, corner radius),
               the branches, water pools, prop spots and the track's look (sun, fog, tints)
The Godot side (scripts/terrain.gd, scripts/track.gd) reads these; nothing here is needed at runtime.

A track is a closed main loop through control points [x, z, y, width] plus any number of
branches that leave it and rejoin. The landscape follows the track: near the road the ground
takes the road's height (plus the natural landscape's bumps), and features shape it from there:
  sides   {from, to, left, right}   ground beside the road: + a wall that high, - a drop that deep
  canyon  {from, to, wall}          walls on both sides        ridge {from, to, drop} drops on both
  crest   {at, length, height}      a hump                     whoops {from, to, amplitude, wavelength}
  jump    {at, kicker, kicker_length, gap, depth}   a kicker over a gully
  table   {at, height, up, top, down}               a table-top jump
  drop    {at, height, approach}                    a ledge: a long rise, then it falls away
  mud / rock {from, to}             surface            water {at, length, depth}   a pool across the road
  bridge  {at, length, depth, width}   a timber deck over a gorge (built by scripts/mountain.gd)
  ford    {at, width, depth}   a mountain stream across a wild trail, traced up and down the slope
  woods   {from, to, reach}    spruce forest close on both sides of a wild trail
  start   {at}                      flat grid area
Positions on the main loop are control-point numbers with fractions (7.5 = halfway from point 7
to point 8); on a branch they are fractions of its length (0..1).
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


def natural(x, z, seed, T):
    """The landscape before the track is cut into it, in one of four styles:
    badlands  rolling basins, ridged hills and terraced mesas
    mesa      a high tableland cut by canyons, with buttes standing on the canyon floors
    basin     a low bowl of dunes and mud flats
    massif    valley hills only: the mountain itself is raised under the road (see main), which
              climbs it, and falls away to the valley outside the lap
    alpine    a mountain pass: a valley rising toward one side (`tilt`, metres per metre
              along -z) between rocky knolls, under jagged, sharp-ridged peaks
    All end in a ring of mountains around the arena, so the world has no edge."""
    style = T.get("style", "badlands")
    wx = x + 120.0 * (fbm(x / 500.0, z / 500.0, seed + 201, 3) - 0.5)
    wz = z + 120.0 * (fbm(x / 500.0 + 9.0, z / 500.0, seed + 202, 3) - 0.5)
    if style == "mesa":
        m = fbm(wx / 560.0, wz / 560.0, seed, 4)
        table = smoothstep(0.47, 0.53, m)
        floor = T.get("floor", 30.0) + 16.0 * fbm(wx / 240.0, wz / 240.0, seed + 3, 3)
        top = T.get("top", 105.0) + 14.0 * fbm(wx / 380.0, wz / 380.0, seed + 4, 3)
        # Cliff faces in two steps with a bench between, like eroded sandstone.
        bench = smoothstep(0.43, 0.47, m) * 0.35 + table * 0.65
        h = floor + (top - floor) * bench
        butte = smoothstep(0.66, 0.72, fbm(wx / 170.0, wz / 170.0, seed + 9, 3)) * (1.0 - table)
        h += butte * (38.0 + 30.0 * fbm(wx / 90.0, wz / 90.0, seed + 10, 2))
        h += 3.0 * ridged(wx / 60.0, wz / 60.0, seed + 12, 3)
    elif style == "basin":
        r0 = np.sqrt(x * x + z * z)
        h = T.get("floor", 10.0) + T.get("bowl", 46.0) * (r0 / 620.0) ** 2
        # Long dune ridges, all running the same way, and soft swells under them.
        dune = ridged((wx * 0.8 + wz * 0.6) / 120.0, (wz * 0.8 - wx * 0.6) / 420.0, seed + 5, 3)
        h += 9.0 * dune * smoothstep(120.0, 420.0, r0) + 12.0 * fbm(wx / 260.0, wz / 260.0, seed, 4)
    elif style == "alpine":
        base = fbm(wx / 520.0, wz / 520.0, seed, 5)
        knolls = ridged(wx / 260.0, wz / 260.0, seed + 7, 5)
        h = T.get("floor", 30.0) + 40.0 * base + 60.0 * knolls ** 2.0 - T.get("tilt", 0.1) * z
        # Moraine ribs: long low ridges left by the glacier, across the valley.
        h += 4.0 * ridged((wx * 0.6 - wz * 0.8) / 90.0, (wx * 0.8 + wz * 0.6) / 300.0, seed + 8, 3)
    elif style == "massif":
        h = T.get("floor", 10.0) + 30.0 * fbm(wx / 300.0, wz / 300.0, seed, 4) + 55.0 * ridged(wx / 330.0, wz / 330.0, seed + 7, 5) ** 1.8
    else:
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
    ring = smoothstep(T.get("ring_start", 640.0), T.get("ring_end", 980.0), r)
    # The peaks: sharper (a higher power of the ridged noise) for alpine ranges.
    sharp = T.get("ring_sharpness", 1.0)
    h += ring * (T.get("ring_height", 90.0) + T.get("ring_relief", 150.0) * ridged(x / 300.0, z / 300.0, seed + 31, 5) ** sharp)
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


class Line:
    """One racing line: the main loop or a branch, sampled every STEP metres, with everything
    the terrain needs to know about the road at each sample."""

    def __init__(self, samples, par, closed):
        self.closed = closed
        self.par = par
        self.n = len(samples)
        samples = samples.copy()
        mode = "wrap" if closed else "nearest"
        # Smooth the heights so control-point kinks don't become ledges.
        samples[:, 2] = ndimage.gaussian_filter1d(samples[:, 2], 6, mode=mode)
        self.p, self.t, self.r, curv = frames(samples, closed)
        self.curv = ndimage.gaussian_filter1d(curv, 8, mode=mode)
        # Banked into the turn; positive = right side higher (left turn).
        self.bank = ndimage.gaussian_filter1d(np.clip(self.curv * 9.0, -0.14, 0.14), 10, mode=mode)
        self.w = samples[:, 3]
        n = self.n
        self.dh = np.zeros(n)
        self.mud = np.zeros(n)
        self.rock = np.zeros(n)
        self.side_l = np.zeros(n)    # ground beside the road: + wall height, - drop depth
        self.side_r = np.zeros(n)
        self.blend_l = np.full(n, 30.0)
        self.blend_r = np.full(n, 30.0)
        self.berm = np.full(n, 0.9)
        self.festival = None         # {index, length, depth}: the flat ground either side of the start
        self.water = []              # [{index, length, depth}]
        self.ravines = []            # [(index, depth, gap)]
        self.bridges = []            # [{index, length, depth, width}]
        self.fords = []              # [{index, width, depth}]
        self.woods = np.zeros(n)     # how closely the forest stands beside the trail

    @property
    def surf_y(self):
        return self.p[:, 1] + self.dh

    def index(self, pos):
        """Sample index of a position: a control-point number on the main loop, a 0..1
        fraction on a branch."""
        if not self.closed:
            return int(round(np.clip(pos, 0.0, 1.0) * (self.n - 1)))
        m = float(np.ceil(self.par.max()))   # number of control points
        return int(np.argmin(np.abs(((self.par - pos + m / 2) % m) - m / 2)))

    def along(self, c):
        """Signed distance in metres of every sample from sample c."""
        idx = np.arange(self.n)
        if self.closed:
            return ((idx - c + self.n // 2) % self.n - self.n // 2) * STEP
        return (idx - c) * STEP

    def span(self, a, b, ease=60.0):
        """0..1 weight that is 1 between samples a and b, easing in and out over `ease` metres."""
        idx = np.arange(self.n)
        if self.closed:
            inside = ((idx - a) % self.n) < ((b - a) % self.n)
            ramp = np.minimum((idx - a) % self.n, (b - idx) % self.n) * STEP
        else:
            inside = (idx >= a) & (idx <= b)
            ramp = np.minimum(idx - a, b - idx) * STEP
            # A branch that starts or ends inside the span keeps full weight there.
            if a <= 0:
                ramp = (b - idx) * STEP
            if b >= self.n - 1:
                ramp = np.where(a <= 0, 1e9, (idx - a) * STEP)
        return np.clip(ramp / max(ease, 1e-6), 0, 1) * inside

    def apply(self, f):
        kind = f["type"]
        if kind == "crest":
            d = self.along(self.index(f["at"]))
            self.dh += f["height"] * np.exp(-(d / (f["length"] / 2.5)) ** 2)
        elif kind == "whoops":
            a, b = self.index(f["from"]), self.index(f["to"])
            idx = np.arange(self.n)
            span = (idx - a) % self.n if self.closed else idx - a
            length = (b - a) % self.n if self.closed else b - a
            inside = (span >= 0) & (span < length)
            env = np.sin(np.pi * np.clip(span / max(length, 1), 0, 1)) ** 0.5
            self.dh += np.where(inside, f["amplitude"] * env * (0.5 - 0.5 * np.cos(2 * np.pi * span * STEP / f["wavelength"])), 0.0)
        elif kind == "jump":
            c = self.index(f["at"])
            d = self.along(c)
            kl, gap = f["kicker_length"], f["gap"]
            # Kicker: rises over kl metres, ends at the gap's near edge.
            kick = np.where((d > -kl - gap / 2) & (d <= -gap / 2), f["kicker"] * np.clip((d + kl + gap / 2) / kl, 0, 1) ** 2.0, 0.0)
            # Gap: a rounded gully, deep enough to look scary, shallow-sided enough that
            # anyone who comes up short can drive out of it.
            g = np.abs(d) / (gap / 2)
            trench = np.where(g < 1.0, -f["depth"] * (0.5 + 0.5 * np.cos(np.pi * np.clip(g, 0, 1))), 0.0)
            # Landing: a long down-slope from the far lip, so it doesn't hurt.
            land = np.where((d > gap / 2) & (d < gap / 2 + 45), 1.6 * np.clip(1 - (d - gap / 2) / 45.0, 0, 1) ** 1.5, 0.0)
            self.dh += kick + trench + land
            self.ravines.append((c, f["depth"], gap))
        elif kind == "table":
            # Table-top: up a ramp, a flat top to clear (or roll over), down a ramp.
            d = self.along(self.index(f["at"]))
            up, top, down, hgt = f.get("up", 22.0), f.get("top", 14.0), f.get("down", 30.0), f["height"]
            rise = np.clip((d + top / 2 + up) / up, 0, 1)
            fall = np.clip((top / 2 + down - d) / down, 0, 1)
            # Curved up-ramp (steepest at the lip), straight landing ramp.
            self.dh += hgt * np.minimum(rise ** 1.7, fall)
        elif kind == "drop":
            # A ledge: the road climbs gently for `approach` metres, then falls away.
            d = self.along(self.index(f["at"]))
            ap, hgt = f.get("approach", 70.0), f["height"]
            rise = smoothstep(-ap, 0.0, d)
            fall = smoothstep(0.0, f.get("edge", 7.0), d)
            self.dh += hgt * rise * (1.0 - fall)
        elif kind in ("sides", "canyon", "ridge"):
            a, b = self.index(f["from"]), self.index(f["to"])
            k = self.span(a, b)
            if kind == "canyon":
                left = right = f["wall"]
            elif kind == "ridge":
                left = right = -f["drop"]
            else:
                left, right = f.get("left", 0.0), f.get("right", 0.0)
            for side, val in (("l", left), ("r", right)):
                if val == 0:
                    continue
                arr = getattr(self, "side_" + side)
                setattr(self, "side_" + side, np.where(np.abs(val * k) > np.abs(arr), val * k, arr))
                # Walls stand close to the road, drops start just past the shoulder.
                near = f.get("blend", 5.0 if val > 0 else 8.0)
                bl = getattr(self, "blend_" + side)
                setattr(self, "blend_" + side, np.where(k > 0, 30.0 + (near - 30.0) * k, bl))
            self.berm = np.where(k > 0, 0.5, self.berm)
            if kind == "canyon":
                self.rock = np.maximum(self.rock, 0.45 * k)
        elif kind == "mud" or kind == "ice":
            # On a snow track the mud channel is ice: same patches, frozen.
            self.mud = np.maximum(self.mud, self.span(self.index(f["from"]), self.index(f["to"]), 25.0))
        elif kind == "rock":
            self.rock = np.maximum(self.rock, self.span(self.index(f["from"]), self.index(f["to"]), 25.0))
        elif kind == "water":
            c = self.index(f["at"])
            d = self.along(c)
            self.dh -= f["depth"] * 1.6 * smoothstep(f["length"] / 2 + 12, f["length"] / 2 - 6, np.abs(d))
            self.water.append({"index": int(c), "length": f["length"], "depth": f["depth"]})
        elif kind == "ford":
            # The stream has worn a level step across the trail, with its bed in the middle.
            c = self.index(f["at"])
            d = np.abs(self.along(c))
            half = f["width"] / 2.0
            self.dh += (self.surf_y[c] - self.surf_y) * smoothstep(half + 24.0, half + 2.0, d) - f["depth"] * smoothstep(half + 3.5, half - 1.0, d)
            self.fords.append({"index": int(c), "width": float(f["width"]), "depth": float(f["depth"])})
        elif kind == "woods":
            self.woods = np.maximum(self.woods, self.span(self.index(f["from"]), self.index(f["to"]), 30.0))
        elif kind == "bridge":
            c = self.index(f["at"])
            d = np.abs(self.along(c))
            # The road narrows to the deck over 80 m, so nobody meets the parapet by surprise.
            half = f["length"] / 2.0
            self.w = np.minimum(self.w, f["width"] + np.clip((d - half - 14.0) / 80.0, 0, 1) * 16.0 + np.where(d > half + 94.0, 40.0, 0.0))
            self.bridges.append({"index": int(c), "length": float(f["length"]), "depth": float(f["depth"]), "width": float(f["width"]), "natural": bool(f.get("natural", False))})
        elif kind == "start":
            c = self.index(f["at"])
            d = self.along(c)
            self.dh *= 1 - smoothstep(90, 60, np.abs(d))   # flatten the grid area
            # The festival ground: `length` metres of the start straight, flat for `depth`
            # metres either side of the road, for the crowd, stage and camp.
            self.festival = {"index": c, "length": float(f.get("festival_length", 230.0)), "depth": float(f.get("festival_depth", 118.0))}
        else:
            raise SystemExit(f"unknown feature type '{kind}'")

    def level_bridges(self):
        """A deck is flat and straight: once every feature is in, draw the line straight from
        one abutment to the other."""
        for b in self.bridges:
            reach = int(b["length"] / 2.0 + 5.0)
            idx = np.arange(b["index"] - reach, b["index"] + reach + 1) % self.n
            t = np.linspace(0.0, 1.0, len(idx))[:, None]
            start, end = self.p[idx[0]].copy(), self.p[idx[-1]].copy()
            start[1], end[1] = self.surf_y[idx[0]], self.surf_y[idx[-1]]
            straight = start + (end - start) * t
            b["off"] = float(np.abs(self.p[idx][:, [0, 2]] - straight[:, [0, 2]]).max())
            self.p[idx] = straight
            self.dh[idx] = 0.0
            self.bank[idx] = 0.0
            tv = (end - start) / np.linalg.norm(end - start)
            self.t[idx] = tv
            self.r[idx] = np.array([-tv[2], 0.0, tv[0]]) / math.hypot(tv[0], tv[2])
            b["a"], b["b"] = [float(v) for v in start], [float(v) for v in end]

    def export(self, extra=None):
        sel = slice(None, None, OUT_STEP)
        radius = np.clip(1.0 / np.maximum(np.abs(self.curv), 1e-4), 8.0, 2000.0)
        radius = ndimage.minimum_filter1d(radius, 9)
        out = {
            "points": [[round(float(a), 3), round(float(b), 3), round(float(c), 3)] for a, b, c in zip(self.p[sel, 0], self.surf_y[sel], self.p[sel, 2])],
            "width": [round(float(v), 2) for v in self.w[sel]],
            "bank": [round(float(v), 4) for v in self.bank[sel]],
            "radius": [round(float(v), 1) for v in radius[sel]],
        }
        if extra:
            out.update(extra)
        return out


def trace_stream(h, line, fd, over):
    """A stream through a ford: from there down the slope the way water runs, and up it to a
    spring. Returns its course [x, z] every 2 m from the top down, the height of its bed and its
    half width. The bed never rises."""
    soft = ndimage.gaussian_filter(h, 4.0)
    gz_, gx_ = np.gradient(soft)
    c = fd["index"]
    mid, r = line.p[c], np.array([line.r[c][0], line.r[c][2]])
    r /= np.hypot(*r)
    half_t = line.w[c] / 2.0 + 3.0
    at = lambda a, q: a[int(np.clip(round(q[1] + (FINE - 1) / 2), 2, FINE - 3)), int(np.clip(round(q[0] + (FINE - 1) / 2), 2, FINE - 3))]
    centre = np.array([mid[0], mid[2]])
    # Which side is downhill?
    if at(soft, centre + r * 40.0) > at(soft, centre - r * 40.0):
        r = -r
    def run(sign, length, pull):
        q, d = centre + r * sign * half_t, r * sign
        out = []
        for i in range(int(length / 2)):
            out.append(q)
            g = np.array([at(gx_, q), at(gz_, q)]) * -sign
            d = d * (1.0 - pull) + g / (np.hypot(*g) + 1e-6) * pull
            d /= np.hypot(*d) + 1e-9
            q = q + d * 2.0
            if i > 8 and at(over, q) < 14.0 or max(abs(q[0]), abs(q[1])) > FINE / 2 - 20:
                break
        return out
    down = run(1.0, 190.0, 0.22)
    up = run(-1.0, 130.0, 0.12)
    across = [centre + r * a for a in np.arange(-half_t + 2.0, half_t - 1.0, 2.0)]
    path = np.array(up[::-1] + across + down)
    path = ndimage.gaussian_filter1d(path, 2.0, axis=0, mode="nearest")
    level = float(line.surf_y[c])
    bed = np.array([at(h, q) for q in path]) - 0.9
    a, b = len(up), len(up) + len(across)
    bed[:a] = np.maximum(bed[:a], level + 0.02 * np.arange(a, 0, -1))
    bed[a:b] = level
    bed[b:] = np.minimum(bed[b:], level)
    bed = np.minimum.accumulate(bed)
    keep = bed.copy()
    bed = ndimage.gaussian_filter1d(bed, 1.2, mode="nearest")
    bed[a:b] = keep[a:b]
    n = len(path)
    half = fd["width"] / 2.0
    wide = half * (0.45 + 0.25 * np.sin(np.arange(n) * 0.31) ** 2) * smoothstep(-1, 14, np.arange(n))
    near = np.zeros(n)
    near[a:b] = 1.0
    near = np.clip(ndimage.gaussian_filter1d(near, 4.0) * 1.3, 0, 1)
    near[a:b] = 1.0
    return path, bed, np.maximum(wide + (half - wide) * near, 0.5)


def make_line(points, closed):
    dense, par = catmull_rom(np.array(points, dtype=np.float64), closed)
    samples, par, length = resample(dense, par, STEP, closed)
    return samples, par, length


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("spec")
    ap.add_argument("out")
    ap.add_argument("--preview")
    args = ap.parse_args()
    spec = json.load(open(args.spec))
    seed = spec.get("seed", 1)
    T = spec.get("terrain", {})
    os.makedirs(args.out, exist_ok=True)

    # --- lines -----------------------------------------------------------------------
    samples, par, length = make_line(spec["main"], True)
    main_line = Line(samples, par, True)
    for f in spec.get("features", []):
        main_line.apply(f)
    main_line.level_bridges()
    print(f"main loop: {length:.0f} m, {main_line.n} samples")

    branch_specs = spec.get("branches") or ([spec["branch"]] if "branch" in spec else [])
    branches = []
    junctions = []   # (branch, fork/merge, turn radius, degrees turned), for the log
    for br in branch_specs:
        a, b = main_line.index(br["from"]), main_line.index(br["to"])
        n = main_line.n

        def ctrl(i):
            i %= n
            return [main_line.p[i, 0], main_line.p[i, 2], main_line.surf_y[i], main_line.w[i]]
        def junction(i, sign, q):
            """Control points for the turn between the main line at sample i and the branch's
            first (sign +1) or last (sign -1) own point q: an arc that starts along the main
            line's direction and bends, at the largest radius that fits, until q is dead ahead.
            A spline alone would leave the main line with a kink (up to 75 degrees in the
            first version of these tracks, which threw bikes off at every fork)."""
            i %= n
            f = np.array([main_line.p[i, 0], main_line.p[i, 2]])
            t = main_line.t[i]
            h = sign * np.array([t[0], t[2]]) / math.hypot(t[0], t[2])
            target = np.array(q[:2], dtype=np.float64)
            rel = target - f
            dist = float(np.linalg.norm(rel))
            side = 1.0 if h[0] * rel[1] - h[1] * rel[0] >= 0 else -1.0
            nrm = side * np.array([-h[1], h[0]])
            radius = float(br.get("turn_radius", np.clip(dist * 0.6, 40.0, 110.0)))
            while radius > 20.0 and np.linalg.norm(target - (f + nrm * radius)) < radius * 1.2:
                radius *= 0.85

            def on_arc(phi):
                return f + nrm * radius * (1.0 - math.cos(phi)) + h * radius * math.sin(phi)
            phi = 0.0
            while phi < math.radians(170.0):
                phi += 0.01
                heading = h * math.cos(phi) + nrm * math.sin(phi)
                to = target - on_arc(phi)
                if (heading[0] * to[1] - heading[1] * to[0]) * side <= 0 and heading @ to > 0:
                    break
            arc = radius * phi
            if arc < 12.0:
                # Nearly straight on: one point ahead is enough to set the direction.
                spots = [(f + h * min(20.0, dist * 0.3), min(20.0, dist * 0.3))]
            else:
                count = max(1, int(round(arc / 15.0)))
                spots = [(on_arc(phi * c / count), arc * c / count) for c in range(1, count + 1)]
            total = arc + float(np.linalg.norm(target - on_arc(phi)))
            y0, w0 = main_line.surf_y[i], main_line.w[i]
            out = [[p[0], p[1], y0 + (q[2] - y0) * d / total, w0 + (q[3] - w0) * d / total] for p, d in spots]
            junctions.append((br.get("name", "?"), "fork" if sign > 0 else "merge", radius, math.degrees(phi)))
            return out if sign > 0 else out[::-1]
        LEAD = 30
        own = [list(q) for q in br["points"]]
        pts = [ctrl(a - LEAD), ctrl(a)] + junction(a, 1, own[0]) + own + junction(b, -1, own[-1]) + [ctrl(b), ctrl(b + LEAD)]
        dense, bpar = catmull_rom(np.array(pts, dtype=np.float64), False)
        bs, bpar, blen = resample(dense, bpar, STEP, False)
        keep = (bpar >= 1.0) & (bpar <= len(pts) - 2.0)   # only the part between the junctions
        line = Line(bs[keep], bpar[keep], False)
        # Where the branch still shares the road with the main line it must also share its
        # height: it only starts to climb or fall away once the two have parted. Otherwise the
        # shared surface is an average of two different slopes, a ramp that throws everyone
        # into the air right at the fork.
        j = np.arange(line.n)
        from_fork = 1.0 - smoothstep(20.0, 100.0, j * STEP)
        from_merge = 1.0 - smoothstep(20.0, 100.0, (line.n - 1 - j) * STEP)
        y = line.p[:, 1]
        y = y + (main_line.surf_y[(a + j) % n] - y) * from_fork
        y = y + (main_line.surf_y[(b - (line.n - 1 - j)) % n] - y) * from_merge
        line.p[:, 1] = y
        surface = br.get("surface")
        if surface == "rock":
            line.rock[:] = 1.0
        elif surface == "mud":
            ends = np.minimum(np.arange(line.n), line.n - 1 - np.arange(line.n)) * STEP
            line.mud = np.clip(ends / 25.0, 0, 1)
        line.blend_l[:] = 22.0
        line.blend_r[:] = 22.0
        line.berm[:] = 0.6
        if "ridge" in br:
            line.apply({"type": "ridge", "from": 0.0, "to": 1.0, "drop": br["ridge"]})
        if "sides" in br:
            line.apply({"type": "sides", "from": 0.0, "to": 1.0, "left": br["sides"][0], "right": br["sides"][1]})
        for f in br.get("features", []):
            line.apply(f)
        # Ease the branch's side profile in from nothing at both ends, where it shares the road.
        ease = np.clip(np.minimum(np.arange(line.n), line.n - 1 - np.arange(line.n)) * STEP / 50.0, 0, 1)
        line.side_l *= ease
        line.side_r *= ease
        span = (b - a) % n
        line.main_from, line.main_to = a, b
        line.main_index = (a + np.linspace(0, span, line.n)).astype(np.int64) % n
        line.spec = br
        branches.append(line)
        rad = np.clip(1.0 / np.maximum(np.abs(line.curv), 1e-4), 8.0, 2000.0)
        turns = ", ".join(f"{kind} turns {deg:.0f} deg at radius {r:.0f} m" for (nm, kind, r, deg) in junctions[-2:])
        print(f"branch '{br.get('name', '?')}': {line.n} m (main takes {span} m), tightest corner {rad.min():.0f} m; {turns}")

    # A wild track is a line across an untouched mountain, not a road built on one: no berms.
    wild = T.get("wild", 0.0)
    lines = [main_line] + branches
    if wild:
        for line in lines:
            line.berm[:] = 0.0

    def cat(attr):
        return np.concatenate([getattr(l, attr) for l in lines])
    P, R, W, SY, BANK = cat("p"), cat("r"), cat("w"), cat("surf_y"), cat("bank")
    SL, SR, BL, BR, BERM, MUD, ROCK = cat("side_l"), cat("side_r"), cat("blend_l"), cat("blend_r"), cat("berm"), cat("mud"), cat("rock")

    # --- terrain ---------------------------------------------------------------------
    coords = (np.arange(FINE) - (FINE - 1) / 2.0)
    gx, gz = np.meshgrid(coords, coords)       # [row=z, col=x]
    print("natural terrain...")
    nat = natural(gx, gz, seed, T)

    print("carving track...")
    tree = cKDTree(P[:, [0, 2]])
    cells = np.stack([gx.ravel(), gz.ravel()], axis=1)
    _, k = tree.query(cells, k=1)
    k = k.reshape(FINE, FINE)
    dx = gx - P[k, 0]
    dz = gz - P[k, 2]
    lat = dx * R[k, 0] + dz * R[k, 2]
    d = np.sqrt(dx * dx + dz * dz)
    hw = W[k] / 2.0
    over = np.maximum(d - hw, 0.0)

    fill = None
    if T.get("style") == "massif":
        # The roads' heights spread smoothly over the ground between and around them.
        on = np.zeros((FINE, FINE))
        val = np.zeros((FINE, FINE))
        pi = np.clip((P[:, [0, 2]] + FINE / 2).astype(int), 0, FINE - 1)
        on[pi[:, 1], pi[:, 0]] = 1.0
        val[pi[:, 1], pi[:, 0]] = SY
        weight = ndimage.gaussian_filter(on, 55.0) + 1e-9
        fill = ndimage.gaussian_filter(val, 55.0) / weight
    # The land follows the track: near the road the ground sits at the road's height, keeping
    # the natural landscape's bumps on top; further out it eases into the natural landscape.
    conform = T.get("conform", 0.85)
    if conform > 0:
        edge = np.maximum(np.abs(gx), np.abs(gz))
        c = conform * (1.0 - smoothstep(T.get("conform_near", 50.0), T.get("conform_far", 260.0), over)) * (1.0 - smoothstep(600.0, 740.0, edge))
        base = ndimage.gaussian_filter(SY[k], 30.0)
        if fill is not None:
            base = base + (fill - base) * smoothstep(50.0, 130.0, over)
        detail = nat - ndimage.gaussian_filter(nat, 45.0)
        land = nat * (1.0 - c) + (base + detail * T.get("detail", 0.7)) * c
    else:
        land = nat
    if T.get("style") == "massif":
        # Raise the mountain: inside the lap the ground is filled in between the roads.
        from PIL import ImageDraw
        poly = Image.new("L", (FINE, FINE), 0)
        ImageDraw.Draw(poly).polygon([(float(x) + FINE / 2, float(z) + FINE / 2) for x, z in main_line.p[::4][:, [0, 2]]], fill=1)
        inside = ndimage.gaussian_filter(np.asarray(poly, dtype=np.float64), 14.0)
        land = land + (fill - land) * inside * smoothstep(8.0, 60.0, over)

    def surface(group):
        """Road surface height from the nearest sample of a group of lines (banked, crowned,
        rutted; level with the road's edge beyond it), and how far past the edge each cell is."""
        gp, gr, gw, gy, gb = (np.concatenate([getattr(l, a) for l in group]) for a in ("p", "r", "w", "surf_y", "bank"))
        _, gk = cKDTree(gp[:, [0, 2]]).query(cells, k=1)
        gk = gk.reshape(FINE, FINE)
        ddx = gx - gp[gk, 0]
        ddz = gz - gp[gk, 2]
        glat = ddx * gr[gk, 0] + ddz * gr[gk, 2]
        ghw = gw[gk] / 2.0
        gover = np.maximum(np.sqrt(ddx * ddx + ddz * ddz) - ghw, 0.0)
        lc = np.clip(glat, -ghw, ghw)
        top = gy[gk] - lc * np.tan(gb[gk]) - 0.12 * (lc / ghw) ** 2
        top = top - 0.06 * (np.exp(-((np.abs(lc) - ghw * 0.35) / 0.9) ** 2))   # ruts where the wheels run
        # Before a branch's first sample and past its last, its slope carries on. Held level there,
        # it dug a step across the road it leaves wherever that road is steep.
        ends = np.concatenate([np.isin(np.arange(l.n), (0, l.n - 1)) & (l is not main_line) for l in group])
        if ends.any():
            fwd = np.concatenate([np.gradient(l.p[:, [0, 2]], axis=0) for l in group])
            rise = np.concatenate([np.gradient(l.surf_y) for l in group])
            run = np.maximum(np.hypot(fwd[:, 0], fwd[:, 1]), 1e-6)
            along = (ddx * fwd[gk, 0] + ddz * fwd[gk, 1]) / run[gk]
            top = top + np.where(ends[gk], np.clip(along, -20.0, 20.0) * (rise / run)[gk], 0.0)
        return top, gover, np.sqrt(ddx * ddx + ddz * ddz) - ghw

    # Where a branch leaves or rejoins, two roads overlap, each with its own height and camber.
    # Blend them by how far inside each road a cell is, so they meet without a step.
    top, over, edge_dist = surface([main_line])
    if branches:
        top_m, over_m = top, over
        top_b, over_b, edge_b = surface(branches)
        wm = 1.0 - smoothstep(0.0, 6.0, over_m)
        wb = 1.0 - smoothstep(0.0, 6.0, over_b)
        both = wm + wb
        nearest_main = k < main_line.n
        top = np.where(both > 0, (wm * top_m + wb * top_b) / np.maximum(both, 1e-6), np.where(nearest_main, top_m, top_b))
        # "Off the road" means off every road: a cell on the branch is road even where the
        # main line's centre happens to be the nearer one.
        over = np.minimum(over_m, over_b)
        edge_dist = np.minimum(edge_dist, edge_b)
        # In the wedge where two roads part or meet, no cliffs or drops: they only start once
        # the other road is well clear, so a late change of mind costs time, not the car.
        wedge = smoothstep(10.0, 45.0, np.maximum(over_m, over_b))
    else:
        wedge = 1.0
    if wild:
        # The hillside carries on through the trail: it leans with the slope, and it is lumpy,
        # more so away from the middle where everyone drives. Level at the start and on arches.
        lean = ndimage.gaussian_filter1d(np.clip((SR - SL) / 100.0, -1.0, 1.0), 12)
        # Never leaning out of a bend: that would tip everyone over the edge.
        CV = cat("curv")
        lean = np.where(lean * CV < 0.0, lean * (1.0 - smoothstep(1 / 900.0, 1 / 300.0, np.abs(CV))), lean)
        lean = ndimage.gaussian_filter1d(lean, 12)
        keep = np.ones(len(P))
        for line, at in zip(lines, np.cumsum([0] + [l.n for l in lines[:-1]])):
            for b in line.bridges:
                keep[at:at + line.n] *= smoothstep(b["length"] / 2.0 + 4.0, b["length"] / 2.0 + 24.0, np.abs(line.along(b["index"])))
            if line.festival:
                f = line.festival
                keep[at:at + line.n] *= smoothstep(f["length"] / 2.0, f["length"] / 2.0 + 50.0, np.abs(line.along(f["index"])))
        out = np.clip(np.abs(lat) / np.maximum(hw, 1.0), 0.0, 1.0)
        lump = (fbm(gx / 15.0, gz / 15.0, seed + 81, 3) - 0.5) * (0.28 + 1.3 * out ** 2) + (fbm(gx / 4.5, gz / 4.5, seed + 82, 2) - 0.5) * (0.06 + 0.4 * out ** 2)
        top = top + wild * keep[k] * (np.clip(lat, -hw, hw) * 0.075 * lean[k] * wedge + lump)
    berm_h = BERM[k] * np.where(over < 7.0, np.sin(np.pi * np.clip(over / 7.0, 0, 1)) ** 1.5, 0.0)
    if wild:
        # The lip of a drop is a broken rim of harder rock, standing a little proud.
        edge_drop = smoothstep(8.0, 40.0, np.maximum(np.where(lat < 0, -SL[k], -SR[k]), 0.0)) * wedge * keep[k]
        berm_h = berm_h + edge_drop * ((1.45 if T.get("growth") else 0.75) + 1.5 * fbm(gx / 7.0, gz / 7.0, seed + 89, 3)) * smoothstep(-1.5, 3.0, edge_dist) * (1.0 - smoothstep(4.5, 9.0, over))
    near = top + berm_h
    side = np.where(lat < 0, SL[k], SR[k])
    blend = np.where(lat < 0, BL[k], BR[k])

    def soften(field):
        """Each cell takes these values from its nearest track sample, which jumps where the
        nearest sample changes (another part of the track, the other side of a bend). Away
        from the road, blur those jumps out so they don't show as seams in the ground."""
        return field + (ndimage.gaussian_filter(field, 18.0) - field) * smoothstep(8.0, 45.0, over)
    side = soften(side)
    blend = soften(blend)
    ref_y = soften(SY[k])
    wall = np.maximum(side, 0.0) * wedge
    drop = np.maximum(-side, 0.0) * wedge
    # Walls: the ground beside the track is pushed up to a cliff, fading out again past
    # ~100 m so it's a canyon, not a plateau.
    rim = smoothstep(blend + 110.0, blend + 40.0, over)
    cliff = np.maximum(land, ref_y + wall * (0.75 + 0.5 * fbm(gx / 40.0, gz / 40.0, seed + 5, 3)))
    # On a wild mountain the slope just goes on up from the trail, here gently, there steeply.
    strayed = over * (0.45 + 1.1 * fbm(gx / 38.0, gz / 38.0, seed + 83, 3)) if wild else over
    if wild:
        rim = smoothstep(blend + 190.0, blend + 90.0, over)
        cliff = np.maximum(land, ref_y + wall * 1.7 * np.clip(strayed / 75.0, 0.0, 1.0) ** 1.2)
    land = land + (cliff - land) * rim * smoothstep(0.0, 1.0, wall)
    # Drops: the ground beside the road falls away below it, steeply within ~50 m of the
    # shoulder, easing back into the landscape further out.
    fall = ref_y - drop * smoothstep(4.0 + 3.0 * wild, 50.0, np.maximum(strayed, over * 0.7) if wild else over) - 2.0 * smoothstep(5.0 * wild, 6.0 + 8.0 * wild, over)
    away = smoothstep(blend + 190.0, blend + 80.0, over)
    land = land + (np.minimum(land, fall) - land) * away * smoothstep(0.0, 1.0, drop)
    if T.get("style") == "massif":
        # Crags stand up out of the mountain, higher the further they are from any road.
        clear = smoothstep(14.0, 85.0, over)
        high = smoothstep(40.0, 200.0, land)
        crag = ridged(gx / 150.0, gz / 150.0, seed + 61, 5) ** 2.0
        land = land + clear * high * (T.get("crags", 60.0) * (crag - 0.25) + 12.0 * (ridged(gx / 34.0, gz / 34.0, seed + 62, 3) - 0.5))
        # Broken rock right up to the shoulder: the cliffs and drops are faces, not chutes.
        gully = ridged(gx / 46.0, gz / 46.0, seed + 65, 4) - 0.55
        land = land + smoothstep(5.0, 26.0, over) * high * 17.0 * gully
        if wild:
            # Nothing has been dug away beside the trail, so no face starts at its edge: how
            # steeply the ground may climb from there varies, broken up by ribs of rock.
            rib = 9.0 * ridged(gx / 27.0, gz / 27.0, seed + 84, 4) ** 1.5
            land = np.minimum(land, ref_y + 0.5 + strayed * 1.25 + rib * smoothstep(3.0, 22.0, over) + 260.0 * smoothstep(55.0, 150.0, over))
        if wild and branches:
            # Where two trails part, open hillside lies between them, not a pit: whoever picks
            # neither loses time and can ride out again.
            fork = 1.0 - smoothstep(26.0, 70.0, np.maximum(over_m, over_b))
            slope = (top_m * over_b + top_b * over_m) / np.maximum(over_m + over_b, 1e-6)
            slope = slope + (fbm(gx / 13.0, gz / 13.0, seed + 90, 3) - 0.5) * 1.6 * smoothstep(0.0, 8.0, over)
            land = land + (slope - land) * fork
        # Rock spires: needles with near-vertical sides and broken tops, clear of the roads.
        srng = np.random.default_rng(seed + 5)
        placed = []
        for _ in range(4000):
            if len(placed) >= int(T.get("spires", 24)):
                break
            j, i = srng.integers(60, FINE - 60, size=2)
            if not (42.0 < over[j, i] < 170.0) or land[j, i] < 60.0 or any(math.hypot(i - a, j - b) < 70 for a, b in placed):
                continue
            placed.append((i, j))
            rad = srng.uniform(11.0, 21.0)
            y0, y1, x0, x1 = j - 58, j + 58, i - 58, i + 58
            xx, zz = gx[y0:y1, x0:x1], gz[y0:y1, x0:x1]
            wob = 9.0 * (fbm(xx / 13.0, zz / 13.0, seed + 63, 3) - 0.5)
            rr = np.hypot(xx - coords[i], zz - coords[j]) + wob
            tall = srng.uniform(38.0, 85.0) * (0.85 * smoothstep(rad, rad * 0.45, rr) + 0.15 * smoothstep(rad * 1.7, rad * 0.8, rr))
            land[y0:y1, x0:x1] += tall * (0.86 + 0.28 * fbm(xx / 7.0, zz / 7.0, seed + 64, 2)) * smoothstep(20.0, 34.0, over[y0:y1, x0:x1])
        print(f"{len(placed)} spires")
    tb = smoothstep(3.0, 14.0, over) if wild else smoothstep(2.0, blend, over)
    h = near + (land - near) * tb
    # Ravines across the track at jumps, so the gap is a real gully and not a pothole.
    for line in lines:
        for (c, depth, gap) in line.ravines:
            cp, tv, rv = line.p[c], line.t[c], line.r[c]
            rel_x = gx - cp[0]
            rel_z = gz - cp[2]
            along = rel_x * tv[0] + rel_z * tv[2]
            across = np.abs(rel_x * rv[0] + rel_z * rv[2])
            # Only beside the road: the road itself keeps its own smooth dip (from the jump),
            # so there's no flat-bottomed trench with a wall to drive into on the far side.
            mask = smoothstep(gap / 2 + 6, gap / 2 - 2, np.abs(along)) * smoothstep(90.0, 40.0, across) * smoothstep(line.w[c] / 2 - 1.0, line.w[c] / 2 + 6.0, across)
            target = line.surf_y[c] - 1.0
            h = np.where(mask > 0, h + (np.minimum(h, target) - h) * mask, h)

    # Gorges under the bridges: sheer-sided, right across the shelf the road runs on.
    gorge = np.zeros_like(h)
    for b in main_line.bridges:
        a0, b0 = np.array(b["a"]), np.array(b["b"])
        mid, tv = (a0 + b0) / 2.0, (b0 - a0) / np.linalg.norm(b0 - a0)
        flat = math.hypot(tv[0], tv[2])
        along = ((gx - mid[0]) * tv[0] + (gz - mid[2]) * tv[2]) / flat
        across = np.abs(-(gx - mid[0]) * tv[2] + (gz - mid[2]) * tv[0]) / flat
        wander = (44.0 if wild else 16.0) * (fbm(gx / 30.0, gz / 30.0, seed + 71, 3) - 0.5) * smoothstep(b["width"] * 0.6, b["width"] + 25.0, across)
        # A wild gorge is a gully that has worn down and back, not a slot: leaning, ribbed walls.
        lean_in = 6.0 + (10.0 + 26.0 * fbm(gx / 19.0, gz / 19.0, seed + 73, 4) if wild else 0.0)
        cut = smoothstep(b["length"] / 2.0 + 0.5, b["length"] / 2.0 - lean_in, np.abs(along + wander)) * smoothstep(190.0, 110.0, across)
        other = np.abs(main_line.along(b["index"])[np.minimum(k, main_line.n - 1)]) > b["length"] / 2.0 + 40.0
        cut = np.where(other | (k >= main_line.n), cut * smoothstep(10.0, 45.0, over), cut)
        bottom = mid[1] - b["depth"] * (0.8 + 0.4 * fbm(gx / 22.0, gz / 22.0, seed + 72, 3))
        h = h + (np.minimum(h, bottom) - h) * cut
        gorge = np.maximum(gorge, cut)
        print(f"bridge: {b['length']:.0f} m, {b['width']:.0f} wide, gorge {b['depth']:.0f} deep, straightened {b['off']:.1f} m")

    # The festival ground beside the start straight: level with the road, cleared of scenery.
    pad = np.zeros_like(h)
    fest = main_line.festival
    if fest:
        c, n_main = fest["index"], main_line.n
        on_main = k < n_main
        along = ((np.where(on_main, k, c) - c + n_main // 2) % n_main - n_main // 2) * STEP
        half = fest["length"] / 2.0
        pad = on_main * (1.0 - smoothstep(half - 35.0, half, np.abs(along))) * (1.0 - smoothstep(fest["depth"] - 30.0, fest["depth"], over)) * smoothstep(0.0, 3.0, over)
        h = h + (SY[k] - 0.25 - h) * pad

    # --- streams ---------------------------------------------------------------------
    streams, stream_d, damp_d = [], np.full_like(h, 99.0), np.full_like(h, 99.0)
    for line in lines:
        for fd in line.fords:
            path, bed, hw_s = trace_stream(h, line, fd, over)
            tree_s = cKDTree(path)
            ds, ks = tree_s.query(cells, k=1, distance_upper_bound=26.0)
            ds = np.where(np.isfinite(ds), ds, 99.0).reshape(FINE, FINE)
            ks = np.minimum(ks, len(path) - 1).reshape(FINE, FINE)
            out_s = np.maximum(ds - hw_s[ks], 0.0)
            bank = bed[ks] + np.where(over < 3.0, 0.2, 0.55 + 0.7 * fbm(gx / 9.0, gz / 9.0, seed + 91, 3)) * out_s ** 1.15
            near_s = smoothstep(20.0, 9.0, out_s)
            h = np.where(out_s < 20.0, h + (np.minimum(h, bank) - h) * near_s, h)
            # And where the ground falls away beside it, it keeps a lip.
            lip = bed[ks] + 0.5 * smoothstep(0.0, 1.6, out_s)
            h = h + (np.maximum(h, lip) - h) * smoothstep(4.0, 1.6, out_s)
            stream_d = np.minimum(stream_d, out_s)
            streams.append([[round(float(a), 2), round(float(b + fd["depth"]), 2), round(float(c), 2), round(float(w), 2)] for (a, c), b, w in zip(path, bed, hw_s)])
            print(f"stream: {len(path) * 2} m, falls {bed[0] - bed[-1]:.0f} m")

    # --- splat -----------------------------------------------------------------------
    road = 1.0 - smoothstep(-1.0, 2.0, edge_dist)
    road = np.maximum(road, 0.55 * pad)   # trampled ground
    road = road * (1.0 - smoothstep(0.02, 0.3, gorge))
    mudmask = MUD[k] * (1.0 - smoothstep(4.0, 14.0, over))
    mudmask *= 0.55 + 0.45 * fbm(gx / 6.0, gz / 6.0, seed + 11, 3)
    mudmask = np.clip(mudmask * 1.6, 0, 1)
    across = np.clip(lat / np.maximum(hw, 1.0) * 0.5 + 0.5, 0, 1)
    if wild:
        # Only a worn trail shows, wandering about inside the driveable strip, wide here and
        # narrow there, with frayed edges. The rest of the strip is bare hillside.
        wander = hw * 0.55 * (fbm(gx / 55.0, gz / 55.0, seed + 85, 2) - 0.5) * 2.0
        core = hw * (0.34 + 0.5 * fbm(gx / 42.0, gz / 42.0, seed + 86, 2))
        if T.get("growth"):
            # Through turf it is only as wide as it has to be, and bare rock where turf ends.
            turfy = smoothstep(T["growth"]["meadow_top"] + 20.0, T["growth"]["meadow_top"] - 30.0, SY[k])
            core = core * (0.74 - 0.18 * turfy)
        fray = 7.0 * (fbm(gx / 6.0, gz / 6.0, seed + 87, 3) - 0.5)
        worn = 1.0 - smoothstep(-1.5, 2.5, np.abs(lat - wander) - core + fray)
        strip = 0.31 * (1.0 - smoothstep(-0.35 * hw, 0.0, edge_dist))
        trail = np.maximum(worn * (0.72 + 0.5 * fbm(gx / 9.0, gz / 9.0, seed + 88, 2)), strip)
        if T.get("growth"):
            # Two wheel tracks, with a ridge of grass left standing between them here and there.
            ridge = np.exp(-((lat - wander) / 1.1) ** 2) * smoothstep(0.42, 0.56, fbm(gx / 33.0, gz / 33.0, seed + 94, 2)) * turfy
            trail = np.maximum(trail * (1.0 - 0.75 * ridge), strip)
        road = np.maximum(np.clip(road, 0, 1) * np.clip(trail, 0, 1), 0.55 * pad)
        across = np.clip((lat - wander) / np.maximum(core, 1.0) * 0.4 + 0.5, 0, 1)
    rockmask = ROCK[k] * road
    if streams:
        # Bare, wet stones in the stream; damp ground beside it.
        road = np.maximum(road * smoothstep(0.0, 2.5, stream_d), 0.75 * smoothstep(1.2, 0.0, stream_d))
        rockmask = np.maximum(rockmask, smoothstep(2.5, 0.5, stream_d))
    # --- growth ----------------------------------------------------------------------
    gsl_z, gsl_x = np.gradient(ndimage.gaussian_filter(h, 1.2))
    incline = np.hypot(gsl_x, gsl_z)
    wood = np.zeros_like(h)
    if T.get("growth"):
        g = T["growth"]
        alt = h + 34.0 * (fbm(gx / 75.0, gz / 75.0, seed + 92, 4) - 0.5)
        holds = 1.0 - smoothstep(0.62, 1.05, incline)
        # Beaten bare in the wheel tracks, shorter where the trail is only sometimes driven.
        bare = smoothstep(0.34, 0.66, road)
        patchy = smoothstep(0.30, 0.50, fbm(gx / 24.0, gz / 24.0, seed + 93, 4))
        meadow = smoothstep(g["meadow_top"] + 16.0, g["meadow_top"] - 24.0, alt) * holds
        heath = smoothstep(g["heath_top"] + 14.0, g["heath_top"] - 18.0, alt) * holds * (1.0 - 0.8 * meadow)
        belt = fbm(gx / 150.0, gz / 150.0, seed + 55, 3) + 0.22 * (fbm(gx / 36.0, gz / 36.0, seed + 56, 2) - 0.5)
        WOODS = cat("woods")
        belt = belt + 0.5 * WOODS[k] * smoothstep(95.0, 45.0, over) - 0.10 * smoothstep(60.0, 15.0, over) * (1.0 - WOODS[k])
        wood = smoothstep(0.52, 0.62, belt) * smoothstep(g["treeline"] + 12.0, g["treeline"] - 22.0, alt) * (1.0 - smoothstep(0.7, 1.0, incline)) * (1.0 - pad)
        wet = smoothstep(9.0, 1.0, stream_d) * smoothstep(0.0, 0.8, stream_d)
        off = (1.0 - bare) * (1.0 - smoothstep(0.02, 0.2, gorge)) * smoothstep(0.0, 0.7, stream_d) * (1.0 - 0.75 * pad)
        grass = np.maximum(meadow * (0.30 + 0.70 * patchy) * (1.0 - 0.6 * wood), 0.95 * wet * holds) * off
        heath = heath * (0.35 + 0.65 * patchy) * off
        floor_ = wood * (1.0 - 0.6 * bare) * smoothstep(0.0, 1.5, stream_d)
        growth = np.stack([grass, floor_, heath], axis=-1)
        Image.fromarray((np.clip(growth, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(args.out, "growth.png"))
        print(f"growth: grass {(grass > 0.3).mean():.0%}, forest {(wood > 0.5).mean():.0%}, heather {(heath > 0.3).mean():.0%} of the map")
    water_out = []
    for line in lines:
        for wdef in line.water:
            c = wdef["index"]
            cp = line.p[c]
            level = float(line.surf_y[c] + wdef["depth"])
            # The pool fills the dip; a little wider than the track.
            rel = np.sqrt((gx - cp[0]) ** 2 + (gz - cp[2]) ** 2)
            pool = (h < level) & (rel < wdef["length"] * 1.2)
            mudmask = np.maximum(mudmask, ndimage.binary_dilation(pool, iterations=4) * 1.0)
            water_out.append({"center": [float(cp[0]), level, float(cp[2])], "radius": wdef["length"] * 1.2})

    splat = np.stack([road, mudmask, across, rockmask], axis=-1)
    Image.fromarray((np.clip(splat, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(args.out, "splat.png"))

    # Far map, with the carved fine terrain dropped in so the two agree where they overlap.
    far_coords = (np.arange(FAR) - (FAR - 1) / 2.0) * FAR_RES
    fx, fz = np.meshgrid(far_coords, far_coords)
    print("far terrain...")
    far = natural(fx, fz, seed, T)
    small = ndimage.zoom(h, 1.0 / FAR_RES, order=1)
    off = (FAR - small.shape[0]) // 2
    far[off:off + small.shape[0], off:off + small.shape[1]] = small

    h.astype("<f4").tofile(os.path.join(args.out, "height.bin"))
    far.astype("<f4").tofile(os.path.join(args.out, "far.bin"))

    # --- track.json ------------------------------------------------------------------
    track = {
        "id": spec.get("id", os.path.basename(os.path.normpath(args.out))),
        "name": spec["name"],
        "blurb": spec.get("blurb", ""),
        "order": spec.get("order", 99),
        "laps": spec.get("laps", 3),
        "length": round(float(length)),
        "step": STEP * OUT_STEP,
        "fine_size": FINE,
        "far_size": FAR,
        "far_res": FAR_RES,
        "env": spec.get("env", {}),
        "festival": dict(spec.get("festival", {}), index=int(fest["index"]) // OUT_STEP, length=fest["length"], depth=fest["depth"]) if fest else {},
        "main": main_line.export(),
        "branches": [],
        "water": water_out,
        "streams": streams,
        "bridges": [{key: b[key] for key in ("a", "b", "width", "depth", "natural")} for b in main_line.bridges],
    }
    # Marker posts where the ground falls away beside the road.
    stakes = []
    for line in lines:
        for side_sign, prof in ((-1.0, line.side_l), (1.0, line.side_r)):
            for i in range(0, line.n, 12):
                if prof[i] > -12.0 or any(abs(line.along(b["index"])[i]) < b["length"] / 2.0 + 4.0 for b in line.bridges):
                    continue
                q = line.p[i] + line.r[i] * side_sign * (line.w[i] / 2.0 + 1.6)
                i_, j_ = int(round(q[0] + (FINE - 1) / 2)), int(round(q[2] + (FINE - 1) / 2))
                if 4 < i_ < FINE - 4 and 4 < j_ < FINE - 4 and road[j_, i_] < 0.6 and abs(h[j_, i_] - line.surf_y[i]) < 3.0:
                    stakes.append([round(float(q[0]), 2), round(float(h[j_, i_]), 2), round(float(q[2]), 2)])
    if T.get("stakes", False):
        track["stakes"] = stakes
    for line in branches:
        track["branches"].append(line.export({
            "name": line.spec.get("name", "Branch"),
            "kind": line.spec.get("kind", line.spec.get("surface", "dirt")),
            "main_index": [int(v) // OUT_STEP for v in line.main_index[::OUT_STEP]],
            "from": int(line.main_from) // OUT_STEP,
            "to": int(line.main_to) // OUT_STEP,
        }))

    # Prop spots: boulders off the road, tyre stacks and banners on the outside of corners.
    rng = np.random.default_rng(seed)
    props = {"boulder": [], "banner": [], "tyres": [], "wreck": [], "deadtree": [], "scrapwall": []}
    for line in lines:
        for fd in line.fords:
            # Water to drive through: a row of circles along the stream, right across the trail.
            c = fd["index"]
            for a in np.arange(-line.w[c] / 2.0 - 2.0, line.w[c] / 2.0 + 2.1, 3.0):
                q = line.p[c] + line.r[c] * a
                water_out.append({"center": [float(q[0]), float(line.surf_y[c] + fd["depth"]), float(q[2])], "radius": fd["width"] * 0.55, "stream": True})
    slope_y, slope_x = np.gradient(h)
    slope = np.sqrt(slope_x ** 2 + slope_y ** 2)
    density = T.get("props", 1.0)
    for _ in range(int(9000 * density)):
        i, j = rng.integers(8, FINE - 8, size=2)
        if road[j, i] > 0.01 or over[j, i] < 9.0 or pad[j, i] > 0.02:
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
        elif o < 120 and rng.random() < 0.06 * T.get("deadtrees", 1.0):
            props["deadtree"].append([x, y, z, float(rng.uniform(0.8, 1.4)), float(rng.uniform(0, 6.283))])
        elif o < 60 and rng.random() < 0.012:
            props["wreck"].append([x, y, z, 1.0, float(rng.uniform(0, 6.283))])

    # Loose rock lying where it fell: thick on the ground beside a wild trail, small near it.
    if wild:
        for _ in range(int(3600 * wild)):
            line = lines[int(rng.integers(len(lines)))] if rng.random() < 0.25 else main_line
            i = int(rng.integers(line.n))
            off = line.w[i] / 2.0 * 0.8 + rng.exponential(11.0)
            q = line.p[i] + line.r[i] * off * (1.0 if rng.random() < 0.5 else -1.0)
            i_, j_ = int(round(q[0] + (FINE - 1) / 2)), int(round(q[2] + (FINE - 1) / 2))
            if not (8 < i_ < FINE - 8 and 8 < j_ < FINE - 8) or road[j_, i_] > 0.4 or pad[j_, i_] > 0.02 or gorge[j_, i_] > 0.02:
                continue
            o = float(over[j_, i_])
            if T.get("growth") and grass[j_, i_] + floor_[j_, i_] > 0.35 and rng.random() < 0.6:
                continue   # turf has grown over most of the loose rock down here
            size = rng.uniform(0.25, 0.8) if o < 3.0 else min(0.5 + rng.exponential(0.7), 0.35 + o * 0.22, 5.0)
            props["boulder"].append([round(float(q[0]), 2), round(float(h[j_, i_]), 2), round(float(q[2]), 2), round(float(size), 2), round(float(rng.uniform(0, 6.283)), 2)])

    # Pine forest (snow tracks): belts and clumps where a slow noise says so, thinning out
    # up the slopes and stopping at the treeline, never on a road or a cliff.
    forest = T.get("forest", 0.0)
    if forest > 0:
        props["pine"] = []
        n_try = int(60000 * forest)
        px_ = rng.uniform(-(FINE / 2 - 10), FINE / 2 - 10, n_try)
        pz_ = rng.uniform(-(FINE / 2 - 10), FINE / 2 - 10, n_try)
        belt = fbm(px_ / 210.0, pz_ / 210.0, seed + 55, 3) + 0.25 * fbm(px_ / 40.0, pz_ / 40.0, seed + 56, 2)
        treeline = T.get("treeline", 200.0)
        for x, z, b in zip(px_, pz_, belt):
            i, j = int(round(x + (FINE - 1) / 2)), int(round(z + (FINE - 1) / 2))
            # Clear of the road by more than a car's width: a run-off, not a wall of trunks.
            if road[j, i] > 0.01 or over[j, i] < T.get("tree_clearance", 14.0) or pad[j, i] > 0.02 or slope[j, i] > 0.75:
                continue
            y = float(h[j, i])
            thin = smoothstep(treeline - 40.0, treeline, y) + slope[j, i] * 0.6
            if b - thin * 0.4 < 0.62 - 0.08 * forest or rng.random() < 0.35:
                continue
            props["pine"].append([float(x), y, float(z), float(rng.uniform(0.7, 1.5)), float(rng.uniform(0, 6.283))])

    # The woods on a growing mountain: spruces wherever the forest floor is, close to the trail
    # where it runs through them, with fallen logs and stumps between.
    if T.get("growth"):
        props["pine"], props["log"], props["stump"] = [], [], []
        room = T.get("tree_clearance", 5.0)
        taken_t = set()
        for _ in range(int(110000 * T["growth"].get("trees", 1.0))):
            i, j = rng.integers(10, FINE - 10, size=2)
            if rng.random() > wood[j, i] or over[j, i] < room or gorge[j, i] > 0.02 or stream_d[j, i] < 2.0 or road[j, i] > 0.3:
                continue
            cell = (i // 4, j // 4)
            if cell in taken_t:
                continue
            taken_t.add(cell)
            spot = [round(float(coords[i]), 2), round(float(h[j, i]), 2), round(float(coords[j]), 2)]
            turn = round(float(rng.uniform(0, 6.283)), 3)
            roll = rng.random()
            if over[j, i] < 45.0 and roll < 0.05:
                props["log"].append(spot + [round(float(rng.uniform(0.75, 1.3)), 2), turn])
            elif over[j, i] < 45.0 and roll < 0.09:
                props["stump"].append(spot + [round(float(rng.uniform(0.7, 1.3)), 2), turn])
            else:
                small = smoothstep(T["growth"]["treeline"] - 60.0, T["growth"]["treeline"], h[j, i])
                props["pine"].append(spot + [round(float(rng.uniform(0.75, 1.4) * (1.0 - 0.45 * small)), 2), turn])

    def beside(line, i, off, reach=6.0):
        """A spot `off` metres to the right of sample i, if it's on the map and it and the
        `reach` metres either side of it along the road are off every road."""
        px = line.p[i, 0] + line.r[i, 0] * off
        pz = line.p[i, 2] + line.r[i, 2] * off
        j_, i_ = int(round(pz + (FINE - 1) / 2)), int(round(px + (FINE - 1) / 2))
        if not (12 <= i_ < FINE - 12 and 12 <= j_ < FINE - 12) or pad[j_, i_] > 0.02:
            return None
        for a in np.linspace(-reach, reach, 7):
            qi = int(round(i_ + line.t[i, 0] * a))
            qj = int(round(j_ + line.t[i, 2] * a))
            if road[qj - 1:qj + 2, qi - 1:qi + 2].max() > 0.01:
                return None
        return [float(px), float(h[j_, i_]), float(pz), 1.0, math.atan2(line.t[i, 0], line.t[i, 2])]

    m = main_line
    for i in range(0, 0 if wild else m.n, 3):
        cv = m.curv[i]
        if abs(cv) > 1 / 120.0 and rng.random() < 0.35:
            side_sign = -1.0 if cv > 0 else 1.0   # outside of the corner
            # No tyre wall at the foot of a cliff or on the lip of a drop.
            if (m.side_r[i] if side_sign > 0 else m.side_l[i]) != 0:
                continue
            spot = beside(m, i, (m.w[i] / 2 + 5.0) * side_sign)
            if spot:
                props["tyres"].append(spot)
    for i in range(0, m.n, 40):
        if rng.random() < (0.8 if wild else 0.5):
            continue
        side_sign = 1.0 if rng.random() < 0.5 else -1.0
        if (m.side_r[i] if side_sign > 0 else m.side_l[i]) > 0:
            continue
        spot = beside(m, i, (m.w[i] / 2 + 8.0) * side_sign)
        if spot:
            props["banner" if wild or rng.random() < 0.6 else "scrapwall"].append(spot)
    # Spectator spots: knots of people (and their noise) at the jumps, crests, splashes and the
    # tightest corners, on whichever side has no cliff, at least 160 m apart along the lap and
    # clear of the festival. Each: [x, y, z, side, yaw, road x, road z].
    spots = []
    for f in spec.get("features", []):
        if f["type"] in ("jump", "table", "drop", "crest", "water") and "at" in f:
            spots.append(m.index(f["at"]))
    by_corner = np.argsort(np.abs(m.curv))[::-1]
    spots += [int(i) for i in by_corner[:900:30]]
    spots += list(range(0, m.n, 97))   # and failing those, anywhere along the lap
    fest_i = fest["index"] if fest else -10 ** 6
    taken = []
    props["spectators"] = []
    for i in spots:
        if len(props["spectators"]) >= T.get("spectator_spots", 6):
            break
        gap = lambda a, b: min(abs(a - b), m.n - abs(a - b))
        if gap(i, fest_i) < 200 or any(gap(i, t) < 160 for t in taken):
            continue
        # Outside of a corner is where the cars run wide: prefer the inside there.
        first = 1.0 if m.curv[i] > 0 else -1.0
        placed = False
        for side_sign in (first, -first):
            if placed or (m.side_r[i] if side_sign > 0 else m.side_l[i]) != 0:
                continue
            for back in (12.0, 18.0):
                spot = beside(m, i, (m.w[i] / 2 + back) * side_sign, reach=10.0)
                if spot:
                    spot[3] = side_sign
                    props["spectators"].append(spot + [float(m.p[i, 0]), float(m.p[i, 2])])
                    taken.append(i)
                    placed = True
                    break
    track["props"] = props
    with open(os.path.join(args.out, "track.json"), "w") as f:
        json.dump(track, f, separators=(",", ":"))
    print("props:", {key: len(v) for key, v in props.items()})
    print(f"height range {h.min():.1f} .. {h.max():.1f}")

    # --- map -------------------------------------------------------------------------
    ys, xs = np.gradient(h)
    shade = np.clip(0.6 + (-xs * 0.7 - ys * 0.7) * 0.8, 0, 1)
    hn = (h - h.min()) / (h.max() - h.min())
    snow = spec.get("env", {}).get("snow", False)
    snowline = spec.get("env", {}).get("snowline")
    if snow:
        rgb = np.stack([0.35 * hn + 0.55, 0.33 * hn + 0.58, 0.3 * hn + 0.64], axis=-1) * (0.45 + 0.55 * shade[..., None])
        rgb = rgb * (1 - road[..., None] * 0.7) + road[..., None] * np.array([0.35, 0.42, 0.55]) * 0.7
        rgb = rgb * (1 - mudmask[..., None] * 0.7) + mudmask[..., None] * np.array([0.55, 0.8, 0.95]) * 0.7
        if "pine" in props:
            for x, _, z, _, _ in props["pine"]:
                i, j = int(round(x + (FINE - 1) / 2)), int(round(z + (FINE - 1) / 2))
                rgb[j - 2:j + 3, i - 2:i + 3] *= np.array([0.45, 0.6, 0.5])
    else:
        rgb = np.stack([0.75 * hn + 0.25, 0.55 * hn + 0.2, 0.35 * hn + 0.15], axis=-1) * shade[..., None]
        if snowline:
            cap = smoothstep(snowline - 25.0, snowline + 25.0, h)[..., None] * 0.75
            rgb = rgb * (1 - cap) + cap * np.array([0.92, 0.94, 1.0]) * (0.45 + 0.55 * shade[..., None])
        rgb = rgb * (1 - road[..., None] * 0.7) + road[..., None] * np.array([1.0, 0.62, 0.3]) * 0.7
        rgb = rgb * (1 - mudmask[..., None] * 0.6) + mudmask[..., None] * np.array([0.2, 0.15, 0.1]) * 0.6
    if T.get("growth"):
        for mask, tone in ((heath, (0.42, 0.36, 0.30)), (grass, (0.36, 0.46, 0.17)), (wood, (0.13, 0.24, 0.12))):
            m_ = (np.clip(mask, 0, 1) * 0.85 * (1.0 - 0.7 * road))[..., None]
            rgb = rgb * (1 - m_) + m_ * np.array(tone) * (0.55 + 0.75 * shade[..., None])
        wet_ = (stream_d < 0.6)[..., None]
        rgb = np.where(wet_, np.array([0.45, 0.62, 0.72]), rgb)
    for wdef in water_out:
        cx, _, cz = wdef["center"]
        pool = (np.sqrt((gx - cx) ** 2 + (gz - cz) ** 2) < wdef["radius"]) & (h < wdef["center"][1])
        rgb[pool] = rgb[pool] * 0.4 + np.array([0.25, 0.4, 0.5]) * 0.6
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB")
    # Start line marker.
    sx, sz = main_line.p[0, 0] + (FINE - 1) / 2, main_line.p[0, 2] + (FINE - 1) / 2
    from PIL import ImageDraw
    ImageDraw.Draw(img).ellipse([sx - 12, sz - 12, sx + 12, sz + 12], outline=(255, 255, 255), width=4)
    img.resize((768, 768), Image.BICUBIC).save(os.path.join(args.out, "map.png"))
    if args.preview:
        img.save(args.preview)
        print("preview:", args.preview)


if __name__ == "__main__":
    main()
