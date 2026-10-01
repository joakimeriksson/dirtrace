#!/usr/bin/env python3
"""Pack the terrain's Poly Haven textures into two tall strips that Godot imports as
Texture2DArrays (one layer per material):

    python3 tools/pack_terrain_textures.py

  assets/terrain/albedo_rough.png  RGB albedo, A roughness
  assets/terrain/normal.png        RGB OpenGL normal map
Layer order matches shaders/terrain.gdshader.
"""
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "assets", "textures")
DEST = os.path.join(HERE, "..", "assets", "terrain")
LAYERS = ["red_sand", "sandy_gravel_02", "rock_boulder_cracked", "rocky_trail", "muddy_tracks", "aerial_sand"]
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


def main():
    os.makedirs(DEST, exist_ok=True)
    alb = Image.new("RGBA", (SIZE, SIZE * len(LAYERS)))
    nrm = Image.new("RGB", (SIZE, SIZE * len(LAYERS)))
    for i, name in enumerate(LAYERS):
        d = Image.open(os.path.join(SRC, name, "diff.jpg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        r = Image.open(os.path.join(SRC, name, "rough.jpg")).convert("L").resize((SIZE, SIZE), Image.LANCZOS)
        n = Image.open(os.path.join(SRC, name, "nor_gl.jpg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        rgba = d.copy()
        rgba.putalpha(r)
        alb.paste(rgba, (0, SIZE * i))
        nrm.paste(n, (0, SIZE * i))
        print("packed", name)
    alb.save(os.path.join(DEST, "albedo_rough.png"))
    nrm.save(os.path.join(DEST, "normal.png"))
    for f in ["albedo_rough.png", "normal.png"]:
        with open(os.path.join(DEST, f + ".import"), "w") as fh:
            fh.write(IMPORT.format(n=len(LAYERS)))


if __name__ == "__main__":
    main()
