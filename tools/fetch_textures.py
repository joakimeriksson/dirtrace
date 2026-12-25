#!/usr/bin/env python3
"""Download the CC0 Poly Haven textures Dirtrace uses into assets/textures/<id>/.

    python3 tools/fetch_textures.py

Albedo, OpenGL-convention normal map and roughness, as JPG. Re-running skips files that exist.
All Poly Haven assets are CC0 (https://polyhaven.com/license); credits go in assets/textures/CREDITS.txt.
"""
import json
import os
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
DEST = os.path.join(HERE, "..", "assets", "textures")

# id -> resolution
TEXTURES = {
    # Terrain
    "red_sand": "2k",             # the racing surface: dusty, tyre-tracked
    "sandy_gravel_02": "2k",      # desert floor around the track
    "rock_boulder_cracked": "2k", # canyon walls and mesas
    "rocky_trail": "2k",          # the high rocky line
    "muddy_tracks": "2k",         # the mud crossing
    "aerial_sand": "2k",          # dunes in the distance
    # Snow track
    "snow_02": "2k",              # fresh powder off the road
    "snow_03": "2k",              # trampled, tyre-tracked snow: the racing surface
    "snow_01": "2k",              # a snowy trail with footprints, in hollows
    "rock_face": "2k",            # grey alpine cliffs
    "rocks_ground_04": "2k",      # the rocky line
    # Mountain meadows and woods
    "aerial_grass_rock": "2k",    # thin alpine turf over stones
    "forrest_ground_01": "2k",    # needles, moss and twigs under the spruces
    "mossy_rock": "2k",           # boulders below the snow
    # Vehicles and props
    "rusty_metal_02": "1k",
    "rusty_painted_metal": "1k",
    "rust_coarse_01": "1k",
    "metal_plate": "1k",
    "rusty_corrugated_iron": "1k",
}
MAPS = {"Diffuse": "diff", "nor_gl": "nor_gl", "Rough": "rough"}


UA = {"User-Agent": "dirtrace-texture-fetch/1.0"}


def get_json(url):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA)))


def download(url, path):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA)) as r, open(path, "wb") as f:
        f.write(r.read())


def main():
    os.makedirs(DEST, exist_ok=True)
    credits = []
    for asset, res in TEXTURES.items():
        info = get_json(f"https://api.polyhaven.com/info/{asset}")
        files = get_json(f"https://api.polyhaven.com/files/{asset}")
        out_dir = os.path.join(DEST, asset)
        os.makedirs(out_dir, exist_ok=True)
        for key, short in MAPS.items():
            entry = files.get(key, {}).get(res, {}).get("jpg") or files.get(key, {}).get(res, {}).get("png")
            if not entry:
                print(f"  {asset}: no {key} at {res}")
                continue
            ext = entry["url"].rsplit(".", 1)[-1]
            path = os.path.join(out_dir, f"{short}.{ext}")
            if not os.path.exists(path):
                print(f"  {asset}/{short}.{ext}")
                download(entry["url"], path)
        authors = ", ".join(info.get("authors", {}).keys())
        credits.append(f"{asset}: \"{info.get('name', asset)}\" by {authors}, Poly Haven, CC0")
    with open(os.path.join(DEST, "CREDITS.txt"), "w") as f:
        f.write("Textures from Poly Haven (https://polyhaven.com), CC0 licence.\n\n")
        f.write("\n".join(credits) + "\n")
    print("done")


if __name__ == "__main__":
    main()
