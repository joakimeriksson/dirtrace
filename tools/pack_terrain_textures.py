#!/usr/bin/env python3
"""Pack the terrain's Poly Haven textures into tall strips that Godot imports as
Texture2DArrays (one layer per material), one pair per texture set:

    python3 tools/pack_terrain_textures.py

  assets/terrain/<prefix>albedo_rough.png  RGB albedo, A roughness
  assets/terrain/<prefix>normal.png        RGB OpenGL normal map
The desert set has no prefix; the snow set is snow_*. A track picks its set with
"texture_set" in its env. Layer order matches shaders/terrain.gdshader:
  0 road, 1 ground, 2 cliffs, 3 rocky line, 4 mud (ice on snow tracks), 5 hollows.
"""
import os

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "assets", "textures")
DEST = os.path.join(HERE, "..", "assets", "terrain")
SETS = {
    "": ["red_sand", "sandy_gravel_02", "rock_boulder_cracked", "rocky_trail", "muddy_tracks", "aerial_sand"],
    "snow_": ["snow_03", "snow_02", "rock_face", "rocks_ground_04", "@ice", "snow_01"],
}
SIZE = 2048

IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=1
slices/vertical={n}
"""


def load(name):
    d = Image.open(os.path.join(SRC, name, "diff.jpg")).convert("RGB").resize((SIZE, SIZE), Image.BICUBIC)
    r = Image.open(os.path.join(SRC, name, "rough.jpg")).convert("L").resize((SIZE, SIZE), Image.BICUBIC)
    n = Image.open(os.path.join(SRC, name, "nor_gl.jpg")).convert("RGB").resize((SIZE, SIZE), Image.BICUBIC)
    return d, r, n


def ice():
    """Ice, made from the powder snow: smoothed and darkened to a grey-blue, with milky
    swirls, fine scratches from tyres and a few cracks; nearly flat and glossy."""
    d, _, n = load("snow_02")
    rng = np.random.default_rng(7)
    base = np.asarray(d.filter(ImageFilter.GaussianBlur(18)), dtype=np.float32) / 255.0
    lum = base.mean(axis=2, keepdims=True)
    tint = np.array([0.55, 0.68, 0.78], dtype=np.float32)
    col = tint * (0.55 + 0.6 * (lum - lum.mean())) + 0.06
    # Milky patches: low-frequency noise, upsampled and seamless enough at this scale.
    small = rng.random((16, 16)).astype(np.float32)
    milk = np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BICUBIC), dtype=np.float32)[..., None] / 255.0
    col = col * (1.0 - 0.35 * milk) + np.array([0.88, 0.92, 0.95]) * 0.35 * milk
    # Scratches: thin bright strokes, mostly along one direction (the way the cars go).
    scratch = Image.new("L", (SIZE, SIZE), 0)
    from PIL import ImageDraw
    draw = ImageDraw.Draw(scratch)
    for _ in range(900):
        x, y = rng.random(2) * SIZE
        length = rng.uniform(30, 260)
        ang = rng.normal(np.pi / 2, 0.25)
        draw.line([(x, y), (x + np.cos(ang) * length, y + np.sin(ang) * length)], fill=int(rng.uniform(40, 120)), width=1)
    # Cracks: a few long, jagged dark lines.
    cracks = Image.new("L", (SIZE, SIZE), 0)
    cdraw = ImageDraw.Draw(cracks)
    for _ in range(14):
        pts = [tuple(rng.random(2) * SIZE)]
        for _ in range(12):
            px, py = pts[-1]
            pts.append((px + rng.normal(0, 60), py + rng.normal(0, 60)))
        cdraw.line(pts, fill=200, width=2)
    s = np.asarray(scratch, dtype=np.float32)[..., None] / 255.0
    c = np.asarray(cracks.filter(ImageFilter.GaussianBlur(1)), dtype=np.float32)[..., None] / 255.0
    col = np.clip(col + 0.25 * s - 0.3 * c, 0, 1)
    albedo = Image.fromarray((col * 255).astype(np.uint8), "RGB")
    rough = Image.fromarray(np.clip((0.12 + 0.25 * s[..., 0] + 0.3 * c[..., 0]) * 255, 0, 255).astype(np.uint8), "L")
    # Nearly flat: a little of the snow's relief, so the light still catches the surface.
    nn = np.asarray(n, dtype=np.float32) / 255.0 * 2.0 - 1.0
    nn[..., :2] *= 0.15
    nn /= np.linalg.norm(nn, axis=2, keepdims=True)
    normal = Image.fromarray(((nn * 0.5 + 0.5) * 255).astype(np.uint8), "RGB")
    return albedo, rough, normal


def main():
    os.makedirs(DEST, exist_ok=True)
    for prefix, layers in SETS.items():
        alb = Image.new("RGBA", (SIZE, SIZE * len(layers)))
        nrm = Image.new("RGB", (SIZE, SIZE * len(layers)))
        for i, name in enumerate(layers):
            d, r, n = ice() if name == "@ice" else load(name)
            rgba = d.copy()
            rgba.putalpha(r)
            alb.paste(rgba, (0, SIZE * i))
            nrm.paste(n, (0, SIZE * i))
            print("packed", prefix or "desert", name)
        for f, img in ((prefix + "albedo_rough.png", alb), (prefix + "normal.png", nrm)):
            img.save(os.path.join(DEST, f))
            # Keep an existing import file: Godot has written the texture's uid into it.
            if not os.path.exists(os.path.join(DEST, f + ".import")):
                with open(os.path.join(DEST, f + ".import"), "w") as fh:
                    fh.write(IMPORT.format(n=len(layers)))


if __name__ == "__main__":
    main()
