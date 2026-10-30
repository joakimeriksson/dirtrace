# Dirtrace: plan

Mad-Max-style off-road racing in desert mountains, in the spirit of Motorstorm. Cars and dirt
bikes race in one pack. This file holds the goal, the decisions made so far, the state of each
part, and what comes next. Keep it current as work lands.

## Goal for the demo

One polished, playable race:
- three vehicle classes with good-looking models
- one demo track, "Rustback Ridge"
- seven AI rivals
- boost and wrecks
- mud and dust effects
- a grunge soundtrack
- keyboard and gamepad controls

## Decisions

| Area | Choice | Why |
|---|---|---|
| Engine | Godot 4.7.2, Forward+, GDScript, Jolt physics | Matches Neon Velocity; code is shared by copying |
| Vehicle models | Blender Python scripts in `tools/blender/`, exported as glb | Your choice; models are rebuilt from code and easy to change |
| Textures | CC0 scans from Poly Haven (`tools/fetch_textures.py`) | Real-looking rust, paint, rock and sand, free to use |
| Track | Baked offline by `tools/track/bake_track.py` from a JSON spec | Big terrain with the track carved in, and fast to load |
| Music | ACE-Step 1.5 XL on the DGX Spark | Your choice; same pipeline as Neon Velocity |
| Sound effects | gamesynth GDExtension (`~/work/gamesynth`) | Your choice; engines, impacts and wind come from code |
| Sound engine changes | Written to `docs/gamesynth_requests.md` for the gamesynth agent | You OK'd sending requests; I don't edit gamesynth myself |

## Where things stand (2026-10-02)

Done and checked by headless autopilot races, screenshots and model renders:

- **Vehicle physics** (`scripts/vehicle.gd`)
  - Raycast suspension with a per-tyre grip limit, traction control and stability control.
  - Grip changes with the surface: dirt, gravel, sand, mud, rock and water.
  - Boost heats the engine and blows it at the top; mud and water cool it.
  - Crashes and rollovers wreck the vehicle, then it respawns.
  - Bikes are an arcade trick: two pairs of wide contacts that can't tip over, with the lean drawn on the model only.
- **Vehicles**: SANDCAT (buggy), DUNE HAULER (big diesel rig) and BONESHAKER (dirt bike with a rider).
  - Built by Blender scripts and painted with the game's own rusty paint shader.
  - Dust and mud build up on the bodies during a race.
- **Track**: Rustback Ridge is a 2.9 km loop.
  - Sections: a canyon, a gully jump, whoops (rolling bumps), and a split into a high rocky line or a low muddy line with a water crossing.
  - Terrain runs out to mountains on the horizon.
  - Props: boulders, dead trees, tyre walls, banners, scrap walls, wrecks and a start gantry.
- **Race**
  - 8 racers on a grid, a countdown and 3 laps, with positions counted.
  - Results screen and pause menu.
  - Title and garage (vehicle select) screen.
- **AI** (`scripts/ai_driver.gd`)
  - Follows the racing line and brakes for the corner radius ahead.
  - Boosts while the engine is cool enough and sometimes takes the branch.
  - Recovers when spun, stuck or lost.
- **Effects**: dust plumes, mud spray, boost flame, engine smoke, explosions with debris.
- **Sound**: engines, tyres, impacts, explosions and desert wind come from gamesynth.
  - Two stopgap sound models of my own: `audio/models/tyre_dirt.toml` and `mud_splash.toml`.
- **Music**: four takes of one grunge song are mastered in `audio/music/`.
  - Previews are in `tools/music/previews/`.
- **Performance**: about 60–70 fps at 1080p on the M1 Pro in a windowed race.

Not yet tested:
- **Handling feel**: only the AI has driven it, never a person with a keyboard or pad.
- **Audio mix**: only checked by reading the code, not by listening.

## Known issues

1. **AI crash corner**: AI racers often wreck at the corner after the mud and water section (main samples ~890–960).
2. **Bike crash rate**: bikes lead the pack but crash a lot more than the other classes.
3. ~~Engine revs~~: fixed. The engine now gets the geared RPM from gamesynth's external RPM input.
4. ~~Tyre sound~~: fixed. The built-in `tyre` generator replaces the stopgap model.
5. **Fresh checkout**: needs `python3 tools/pack_terrain_textures.py` before the first launch, because the packed terrain textures are git-ignored.
7. ~~Distant mountains swim~~ as the camera moves: fixed. Each terrain vertex now reads a pre-filtered height that matches its spacing, which cuts the measured shift about 5×.
6. **Untuned**: the wreck threshold, boost timing and camera distances have never been tuned by a human player.

## Next phase

In priority order. Each step ends with a headless race plus screenshots, and with you playing it
where feel matters.

### 1. Play and tune (needs you)
- [ ] You drive each class and report how it feels.
- [ ] I tune grip, steering, suspension, air control, wreck thresholds and camera per class.
- [ ] Add an in-game tuning overlay, so changes can be made while driving instead of by editing code (F4, dev builds only).

### 2. AI and race quality
- [ ] Fix the crash corner after the water crossing:
  - adjust the line and corner speeds there, or
  - widen and flatten the track in the baker.
- [ ] Lower the bike crash rate:
  - softer landings
  - AI lifts off the throttle before crests
- [ ] Rubber-banding so the pack stays close: the AI near the player speeds up or slows down a little.
- [ ] Rival personalities:
  - rigs that shove other racers
  - bikes that pick the rocky line
  - cautious drivers and reckless ones
- [ ] Takedowns: ramming a rival into a wreck shows on the HUD and counts in the results.

### 3. Sound
- [x] gamesynth requests delivered (3f9b6d0) and wired in:
  - geared RPM and the new engine presets
  - the tyre generator
  - metal-crash, rock, landing-thud, splash and debris sounds
  - canyon wind and the festival crowd at the start line
- [ ] A listening pass on the mix: engine levels, the music ducking under the player's own engine, the rivals' Doppler as they pass.

### 4. Look and feel
- [ ] Tyre tracks and skid marks in the dirt.
- [ ] Heat haze on boost.
- [ ] Damage states on the models: loose panels, smoke, missing parts.
- [ ] The bike rider is thrown off on a wreck (simple ragdoll).
- [ ] Festival camp at the start line: tents, flags, trucks, a crowd.
- [ ] Model detail pass:
  - race numbers and painted decals
  - dents
  - a dashboard on the rig
  - a level-of-detail model for distant rivals
- [ ] Faster lap feel: wind lines at speed and stronger camera shake on landings.

### 5. Wrap-up for the demo
- [ ] You pick one music take; the rest are removed or moved to the title screen.
- [ ] Settings menu: volumes, quality and controls help.
- [ ] Generate terrain textures on first run, so a fresh clone just works.
- [ ] macOS export preset and a playable build.

### Later (beyond the demo)
- A second track (a night or sandstorm variant).
- More classes: an ATV and a big truck.
- Split-screen.
- Time trial with a ghost.

## Open questions for you

1. Music: round 2 has four grunge × drum'n'bass takes at 170–176 bpm (`race_dnb*`). Which take stays?
2. Which session should get the gamesynth requests?
3. Is the order of the next phase right, or should looks come before AI and race quality?

## Update 2026-10-04: analysis, air control and route fixes

Fixed and verified (`tools/air_test.tscn`, full AI races on all three tracks):
- **Player air control.** Holding the throttle over a jump pitched the player's vehicle onto its nose (AI cars were unaffected). Pitch now comes only from the lean input, which moved from the steering stick to the right stick.
- **AI route-taking.** The AI turned back to the main line the moment it passed a fork, so it spent 1–11% of a race on the alternative routes. It now spends 3–32%, following each class's tastes.
- **Forks and merges.** Branches left the main road with a heading kink of 27–75° and, where a climbing branch overlapped the main road, an accidental ramp. They are now arcs tangent to the main road (19–69° turns at 44–110 m radius) that share the main road's height until the two part.
- Wrecks per full race: 1, 4 and 1 (Rustback, Thunderhead, Sludge), from 6, 5 and 6.

Still open from the analysis, in suggested order:
1. Class balance and rubber-banding: bikes still win two of three tracks.
2. Track readability: road edges, signs at forks, a minimap.
3. Frame rate: 45–64 fps uncapped; terrain (4.5 ms) and sun shadows (3 ms) are the biggest costs.
4. Bikes still wreck at the Thunderhead canyon entrance (main samples 640–680).
5. Takedowns, rival personalities, saved best laps.
6. Look: Sludge Basin landmarks and water, exhaust flame, start-line camp, brighter canyon floor.

### Later on 2026-10-04
- **Festival at every start line**, modelled on pictures of MotorStorm's Monument Valley festival: about 950 animated spectators, three grandstands, a stage, a camp of about 110 tents and 80 parked trucks, flags, bunting, fires, a balloon, fireworks at the start and finish. Each track has its own theme (Rust Carnival, Mesa Burn, Mudfest).
- **Engines switched to gamesynth's new physical `piston` engine**: buggy "Blown V8", rig "War rig V8" (diesel V8, turbo, engine brake), bike "Thumper". Levels matched to the old presets by measurement; not yet judged by ear.

### Later on 2026-10-04 (2)
- **Settings page** from the title and pause menus: audio levels, video (quality, shadows, v-sync, fullscreen, fps counter), gameplay (units, camera, shake, rumble, hints).
- **Three new classes**: RATTLER (4WD quad with rider), SANDSTORM (rally car, best on hard ground, worst in mud), MUDHOG (mud plugger, best in mud and water). Per-class surface grip and drag. The rival field now has one of each plus two bikes.
- **Crowd**: shaped figures with faces, hair, caps and sunglasses, bent limbs, shoes, cans; colours vary per person.
- **Dark shadows fixed**: the sky gave shadows almost no light (a dark sky in linear light), so shadowed ground rendered black on Thunderhead. Half the ambient light is now a warm bounce colour, plus a soft fill light from the sky side.
- **"Rain" sound**: recorded every audio bus in a race. Tyres were a clean low rumble; the hiss came from the desert wind's 3.5 kHz hiss layer (removed) and rivals' boost whooshes from all over the field (now only within 35 m).

## Update 2026-10-05: snow track, Frostbite Pass

- Fourth track: 2.8 km over a mountain pass. A climb through pines, a jump and moguls, a gorge
  through the peaks, ice on the summit, a knife-edge ridge, then down past a frozen lake.
  Routes: Avalanche Chute (two jumps) and Frozen Lake (a sheet of ice across the inside).
  Festival: "Frostfire".
- New surfaces: packed snow, powder and ice, with per-class grip. AI corner speeds and braking
  read the surface ahead.
- Look: snow texture set (Poly Haven snow_01-03, rock_face, rocks_ground_04, ice made from
  snow_02), pines in culled 192 m tiles with trunk colliders, falling snow, white wheel plumes.
- AI: a backstop that resets a driver after 10 s without progress. It was shuffling between
  trees forever.
- Tests: autopilot races give 1 wreck with the buggy and 0 with the bike, and 53 fps against
  59 on Rustback.
- Sound: borrowed tyre surfaces for now; snow and ice requested from Brusverk (Round 3).
