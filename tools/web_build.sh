#!/bin/zsh
# A light version for browsers: one track, smaller textures, less music.
#   tools/web_build.sh            -> build/web/index.html (open it with tools/serve_web.py)
# It works on a copy in build/web_src, so the project itself keeps its full textures.
# TEX=<n>: longest side of a texture, 512 unless given.
set -e
cd "${0:h}/.."
SRC=build/web_src
TEX=${TEX:-512}
mkdir -p $SRC build/web
rsync -a --delete --exclude .git --exclude /out --exclude /build --exclude /docs --exclude /tools --exclude /.godot \
  --exclude '/tracks/thunderhead' --exclude '/tracks/sludge' --exclude '/tracks/frostbite' --exclude '/tracks/skyfire' \
  --exclude '/assets/terrain/*.png' --exclude '/assets/terrain/snow_*' --exclude '/export_presets.cfg' --exclude '/models/vehicles_light' \
  --exclude 'race_dnb2*' --exclude 'race_dnb3*' --exclude 'race_dnb4*' --exclude 'race_rust1*' --exclude 'race_rust2*' --exclude 'race_rust3*' \
  ./ $SRC/
for f in albedo_rough normal; do
  [ $SRC/assets/terrain/$f.png -nt assets/terrain/$f.png ] || magick assets/terrain/$f.png -resize 50% $SRC/assets/terrain/$f.png
done
# Compressed for graphics cards, and no larger than TEX.
for f in $SRC/assets/textures/*/*.import $SRC/assets/fx/*.import; do
  sed -i '' -e "s#^process/size_limit=.*#process/size_limit=$TEX#" $f
done
sed -i '' 's#^process/size_limit=.*#process/size_limit=2048#' $SRC/assets/fx/*.import
for f in $SRC/assets/textures/*/*.import; do sed -i '' 's#^compress/mode=.*#compress/mode=2#' $f; done
sed -i '' 's#^const TRACKS := .*#const TRACKS := ["rustback"]#' $SRC/scripts/game.gd
cp ~/work/godotgame/addons/gamesynth/bin/brusverk_godot.wasm $SRC/addons/gamesynth/bin/
cp tools/web_export_presets.cfg $SRC/export_presets.cfg
mkdir -p $SRC/build && touch $SRC/build/.gdignore
godot --headless --path $SRC --import 2>&1 | grep -E 'SCRIPT ERROR|Parse Error' || true
mkdir -p $SRC/tools && cp tools/bake_light.gd $SRC/tools/
[ -n "$(find models/vehicles tools/bake_light.gd -newer $SRC/models/vehicles_light/rig.scn 2>/dev/null; [ -f $SRC/models/vehicles_light/rig.scn ] || echo new)" ] && godot --headless --path $SRC -s tools/bake_light.gd 2>&1 | grep -E '^light|SCRIPT ERROR|at:.*bake'
rm -rf build/web && mkdir -p build/web
godot --headless --path $SRC --export-release Web $PWD/build/web/index.html 2>&1 | grep -E 'ERROR|WARNING' | sort | uniq -c || true
ls -la build/web
