#!/usr/bin/env bash
# Build the sound engine (brusverk, formerly gamesynth; checkout at ../gamesynth) in release mode
# and copy its GDExtension binary into addons/gamesynth/bin.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYNTH="${GAMESYNTH_DIR:-$HERE/../gamesynth}"
(cd "$SYNTH" && cargo build -p brusverk-godot --release)
BIN="$HERE/addons/gamesynth/bin"
mkdir -p "$BIN"
# Remove before copying: a new file rather than an overwrite, so a game that is running with
# the old library keeps its mapping (overwriting a loaded dylib in place crashes it on macOS).
for f in libbrusverk_godot.dylib libbrusverk_godot.so brusverk_godot.dll; do
  if [ -f "$SYNTH/target/release/$f" ]; then
    rm -f "$BIN/$f"
    cp "$SYNTH/target/release/$f" "$BIN/"
  fi
done
# Web build too (needs emsdk + pinned nightly, see gamesynth/tools/build-wasm.sh); skipped if it fails.
# Web build skipped for Dirtrace (desktop only for now).
# The crates gamesynth is built from, with their licences, for the in-game Licences page.
(cd "$SYNTH" && cargo tree -p brusverk-godot --edges normal --prefix none --format "{p} | {l}" | sed -E 's/ \(.*\)//' | sort -u) > "$HERE/addons/gamesynth/THIRD_PARTY.txt"
ls -la "$HERE/addons/gamesynth/bin"
