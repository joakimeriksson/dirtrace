# Dirtrace

Mad-Max-style off-road racing in the desert mountains, in the spirit of Motorstorm: buggies,
rally cars, quads, dirt bikes, mud pluggers and big diesel rigs in one pack, on a wide dirt track with a canyon, a gully jump,
a split route and a mud crossing. Godot 4.7, GDScript.

## Run

```sh
godot --path .                          # title -> track select -> garage -> race
DR_TRACK=thunderhead godot --path . res://scenes/race.tscn   # rustback, thunderhead, sludge, frostbite, skyfire
godot --path . res://scenes/race.tscn   # straight into a race (buggy)
DR_VEHICLE=bike godot --path . res://scenes/race.tscn
```

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake (reverse) | W / S, arrows | R2 / L2 |
| Steer | A / D, arrows | left stick |
| Boost (overheats!) | Shift / N | ✕ / A |
| Handbrake | Space | □ / X |
| Pitch in the air | I / K | right stick up/down |
| Reset to track | R | △ / Y |
| Look back / camera | C / V | L1 / Select |
| Pause | Esc | Start |

Boost heats the engine. Past 80% the gauge flashes; at 100% it blows. Mud and water cool it faster.

Difficulty (Easy, Normal, Hard) is on the track screen (↑ ↓) and in Settings. It sets how hard
the rivals corner, their top speed, how close to blowing up they run the boost, and how much
they ease off when far ahead of you (Easy most, Hard not at all). The table is
`Game.DIFFICULTIES` in `scripts/game.gd`.

## Multiplayer

On the same network: MULTIPLAYER on the title screen, or `godot --path . -- --host` straight into a lobby. One player
hosts and picks track, laps and AI; the others see the game listed or type the host's address (UDP 24575, search on
24576). Up to eight vehicles, AI in the empty places. Someone who joins during a race waits in the lobby; the host can
press Esc and start again with them. Every computer needs the same version of the game (`Net.PROTOCOL`).

**From a browser:** if `build/web` is there, hosting lets in anyone on the network with just a browser. They open the
address the lobby shows (`http://<host>:8062`, which sends them on to https on 8063), accept the certificate warning and
choose JOIN THE GAME. Browsers have only Rustback Ridge, so a race with one is run there, with six vehicles unless
there are more players. A browser tab has to stay visible.

- `scripts/net.gd` (autoload `Net`): lobby, start, shared clock, all messages. `net_menu.gd` is the menu and lobby.
- Each machine drives its own vehicle and settles its crashes, laps and finish time; the host also drives the AI and
  sends the final order. `net_state.gd` is one vehicle's state, 82 bytes, 30 times a second.
- `scripts/remote_driver.gd` steers a vehicle that another machine drives: here it is still a full physics body.
- `scripts/web_door.gd` serves the web version and the game's WebSocket on one https port, with a certificate it makes
  itself: browsers give a game sound only on a secure page. `tools/web_join.mjs` joins with a real, invisible Chrome.
- `python3 tools/net_test.py [scenario ...]` races copies on this computer without graphics and compares what they say.

## In a browser

    tools/web_build.sh                     # -> build/web, one track; build again after every change to the game
    python3 tools/serve_web.py             # solo, on this computer: http://127.0.0.1:8060

- `scripts/lite.gd`: the lighter picture. Draw calls are what a browser is short of (9,400 a frame before, about 560 now):
  fewer rivals, one shadow for each part, scenery that ends sooner.
- `tools/bake_light.gd` joins each vehicle mesh into one surface with half the triangles; `shaders/vehicle_light.gdshader`
  draws them, with the materials' numbers from `VehicleMaterials.light`. A new material must be added to `ROLES` there.
- `tools/web_smoke.mjs` races in an invisible Chrome and reports frame rate, errors and pictures (`CALLS=1` counts draw calls,
  `PROFILE=1` shows where the time goes). `tools/draw_census.tscn` lists what the scene is made of.
- `assets/fonts/Symbols.ttf`: arrows and controller buttons, drawn by `tools/make_symbols_font.py`.

## Layout

- `scripts/vehicle.gd`: raycast-suspension rigid body with a friction circle per tyre, traction
  control, boost heat, crashes and wrecks, bike lean controller. Classes are in `vehicle_defs.gd`.
- `scripts/race.gd`: grid, countdown, laps (quarter checkpoints), positions, results.
  `track.gd` holds the racing lines (main loop + branch), `terrain.gd` the heightmap collider,
  the GPU terrain mesh and surface queries, `scenery.gd` the props.
- `scripts/ai_driver.gd`: follows the line, brakes by corner radius, boosts on straights,
  picks the branch, recovers from spins and getting lost.
- `scripts/engine_audio.gd`, `sfx.gd`, `ambience.gd`: sound, from the brusverk (formerly
  gamesynth) GDExtension (`addons/gamesynth`, built from `~/work/gamesynth`), plus two model files in `audio/models/`.
- `scripts/vehicle_fx.gd`, `tyre_marks.gd`, `roadside.gd`, `grit.gd`: dust, clods, boost flames and
  brake lights; the tracks wheels leave; grass, scrub, stones and dust devils; sand on the wind.
- `shaders/`: terrain, sky, vehicle paint and dirt overlay, dust and fire puffs, flames, plants,
  banner, water.

Look settings in a track's `env`: sky and light colours, `cumulus`, `band_pale`/`band_deep` (cliff
layers), `wetness` (mud and puddles on the road), `dust_tint`, `plants`, `dust_devils`,
`tone_shadow`. They live in `tools/track/<name>.json` and are copied into `tracks/<id>/track.json`
by the baker.

### Damage, crashes and explosions

- **Dents.** `add_dents()` in `tools/blender/common.py` gives every body and bolt-on part five shape keys
  (`dent_front`, `_rear`, `_left`, `_right`, `_roof`). `Vehicle` mixes them by where the knocks land.
- **Loose parts.** `loose_parts.gd`: a knock works panels loose; they hang from one end, flap and bang, and the worst
  tear off after a while. The aerial and mud flaps always swing.
- **Wrecks.** `wreckage.gd` throws off some wheels and parts and turns the rest into a crumpled husk; `tumble.gd` rides
  on it (sparks, dust, thumps) and lights the fuse: the tank blows half a second or so after the hit, or when the husk
  comes down hard. How likely, by kind of wreck, is in `Wreckage.SEVERITY`.
- **Fire.** The fireball and the flames are real gas simulations baked to 8x8 sheets by `tools/fx/bake_fire.py`
  (`assets/fx/`, a few minutes each) and lit by the track's sun in `shaders/fire_sheet.gdshader`.
- **Look at it:** `DR_SHOTS=<dir> godot --path . res://tools/crash_view.tscn` (every dent, then one crash;
  `DR_ONLY=dents|boom`, `DR_VEHICLE=`, `DR_SPEED=`).

Riders and drivers are built in `tools/blender/people.py` (lofted bodies, kit, helmets) and dressed
by `vehicle_materials.gd`: `kit_cloth` for fabric, `race_plastic` for helmets, boots and moulded
bodywork. `rider_rig.gd` moves them; `vehicle.gd` `_sway` rolls and dives the bodies (looks only, the
physics doesn't change); `lens_dirt.gd` spatters the camera.

After pulling new models or textures, run `godot --headless --path . --import` (or open the
editor once): running the game alone keeps showing the old imported ones.

## The festival

Each track has a festival at its start line (`scripts/festival.gd`): a crowd along the fences
and on scaffold grandstands, a truss stage with searchlights, a camp of tents and parked
trucks, flags, fires, a tethered balloon, and fireworks at the start and the finish. The
baker flattens the ground for it; the track's JSON gives it a theme (`"festival"`: name,
colours, balloon, fires, searchlight strength, which side the stage is on).

## Snow track

Frostbite Pass (`"snow": true` in its env) is a mountain pass in a snowstorm: an alpine landscape
style, the snow texture set, pine forest (`"forest"`, `"treeline"`, `"tree_clearance"` in its
terrain), falling snow, the Blizzard wind and grey snow-capped rock. Under the tyres the road
is packed snow, off it is deep powder, and the splat map's mud channel is ice (an `ice` feature).
Each vehicle class has its own grip on these: studded rally tyres and the rig's chains hold on
ice, the plugger floats on powder, and a bike slides about. The AI slows for ice ahead.

## Mountain track

Skyfire Summit climbs over 200 m round the outside of a mountain, over the top above the clouds,
and back down. What makes it a mountain is in its JSON and works for any track:

- terrain `"style": "massif"`: the ground between the roads is filled in as one mountain, and
  falls away outside them. `"stakes"` puts marker posts along the long drops.
- `"wild": 1` in both terrain and env: an untouched mountain with a trail worn into it, not a
  road. No walls start at the trail's edge: the hillside leans and bumps on through it, with
  loose rock beside it and a broken rim along the drops. The driveable strip is wider than the
  trail that shows. The AI corners more carefully there.
- a `bridge` feature: the baker carves a gorge under the road, and `scripts/mountain.gd` spans it
  with a timber trestle or, with `"natural": true`, a rock arch, each with its own collider. The
  terrain is a heightmap with nothing under it, so `Terrain.deck_at()` knows about the decks.
- env `"snowline"` (snow above this height), `"cloud_sea"` (height of the clouds in the valleys)
  and `"fall"` (this far below the road counts as a wreck; you go back to where you left it).
- festival `"effigy": true`: the burning timber ibex.
- terrain `"growth": {"meadow_top", "heath_top", "treeline", "trees"}`: things grow. The baker
  works out from height, slope and wear where there is grass, forest floor and heather
  (`growth.png`), where the trees, logs and stumps stand, and narrows the trail to wheel tracks
  through the turf. `scripts/meadow.gd` grows the grass around the camera in three rings
  (`shaders/meadow_grass.gdshader` stands every blade on the height map), and vehicles press it
  down. `scripts/woods.gd` has the trees. Turf throws soil and grass instead of dust.
- a `woods` feature brings the forest in close on both sides; a `ford` puts a stream across the
  trail, which the baker traces up to a spring and down the way water would run
  (`scripts/streams.gd`: the water, the mist over the falls and their sound).
- `scripts/wildlife.gd`: herds of ibex that bolt when a vehicle comes near, and eagles. The ibex
  is built by `tools/blender/build_ibex.py -- models/wildlife/ibex.glb`; its legs move in
  `shaders/ibex.gdshader`.

## Rebuilding generated content

```sh
python3 tools/track/bake_track.py tools/track/rustback_ridge.json tracks/rustback
python3 tools/track/bake_track.py tools/track/thunderhead_mesa.json tracks/thunderhead
python3 tools/track/bake_track.py tools/track/sludge_basin.json tracks/sludge
python3 tools/track/bake_track.py tools/track/frostbite_pass.json tracks/frostbite
python3 tools/track/bake_track.py tools/track/skyfire_summit.json tracks/skyfire
python3 tools/fetch_textures.py           # CC0 textures from Poly Haven -> assets/textures/
python3 tools/pack_terrain_textures.py    # -> assets/terrain/*.png and snow_*.png (git-ignored, needed to run)
for v in buggy rally atv bike plugger rig; do
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/build_$v.py -- models/vehicles/$v.glb
done
tools/sync_gamesynth.sh                   # rebuild and copy the sound engine
```

Music: ACE-Step 1.5 XL on the DGX Spark. The spec is `tools/music/grunge15.json`. Generate with
`generate15.py --spec ../grunge15.json --out ../out_dirtrace` on the Spark, then
`SPARK_OUT=music-gen/out_dirtrace tools/music/fetch.sh` to master the takes into `audio/music/`.
Files named `race_*` play during races and on the title screen.

## Test hooks

- `DR_AUTOPILOT=1`: the AI drives your vehicle.
- `DR_QUIT_AFTER=<s>`: quit after that much race time.
- `DR_WATCH=<name>`: trace one racer's physics.
- `DR_SHOTS=<dir>` and `DR_SHOT_EVERY=<s>`: save screenshots.
- `DR_NO_MUSIC=1`: no music.
- `DR_GARAGE=1`: open straight into the garage.
- `DR_DIFFICULTY=easy|normal|hard`: override the difficulty setting.
- `DR_DOPPLER_LOG=1`: print each vehicle's lowest and highest Doppler shift at exit; `DR_NO_DOPPLER=1` turns Doppler off (A/B recordings).
- `DR_ENGINE_SOLO=player|rivals`: hear only your engine or only the rivals' (for measuring the mix). `tools/mix_test.tscn` + `tools/mix_measure.py` measure a rival's level against yours by distance.
- `DR_SFX_LOG=1` also prints when roadside sounds (crowds, generators) switch on and off.
- `DR_PLAYER_SKILL=<0..1>`: with `DR_AUTOPILOT`, how fast the autopilot drives (a stand-in for a human; prints where it finished).
- `godot --headless --path . res://tools/drive_test.tscn`: physics on flat ground.
- `DR_SHOTS=<dir> godot --path . res://tools/still_test.tscn` then `python3 tools/still_diff.py <dir>`: what moves when nothing should (creeping vehicles, swimming terrain).
- `DR_AUTOPILOT=1 [DR_VEHICLE=bike] godot --path . res://tools/motion_audit.tscn`: camera judder and body shake numbers.
- `DR_CRASH_LOG=1`: print why each crash happened.
- `DR_ROUTE_LOG=1`: print each AI's route plan and when racers take or leave a branch.
- `godot --headless --path . res://tools/settings_test.tscn`: drives the settings page like a keyboard and checks values change and save (restores yours afterwards).
- `[DR_ONLY=bike|compare] godot --headless --path . res://tools/steer_test.tscn`: steering response per class (turn rate, how fast it gets there, overshoot, wobble, what a short tap does).
- `godot --headless --path . res://tools/air_test.tscn`: holding the throttle must not pitch the player's vehicle in the air.
- `DR_SHOTS=<dir> godot --path . res://tools/model_view.tscn`: turntable renders of the models.
- `DR_TRACK=<id> DR_SHOTS=<dir> godot --path . res://tools/festival_view.tscn`: six views of a track's festival.
- `DR_AUTOPILOT=1 DR_SHOTS=<dir> godot --path . res://tools/audio_capture.tscn`: records what each audio bus (tyres, engines, effects) actually plays during a race, to WAV files, with the speakers silent.

## Credits

Textures: Poly Haven, CC0 (`assets/textures/CREDITS.txt`). Fonts: Black Ops One and Oswald,
SIL OFL (`assets/fonts/`). Music: ACE-Step 1.5 XL. Sound: brusverk.
