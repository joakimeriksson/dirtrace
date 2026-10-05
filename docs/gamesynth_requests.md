# gamesynth feature requests from Dirtrace

**Status 2026-10-02: all five delivered in gamesynth 3f9b6d0 and wired into the game**:
- `engine_audio.gd`: external RPM, the new presets, damage and boost inputs, and the tyre generator.
- `sfx.gd`: `metal_crash`, `rock_hit`, `suspension_thud`, `mud_splash` and `debris`.
- `ambience.gd`: wind "Canyon" and crowd "Festival".

The stopgap model files `tyre_dirt.toml` and `mud_splash.toml` are removed.

Dirtrace (`~/work/dirtrace`) is a Godot 4.7 off-road racer: Mad-Max style buggies, war rigs and dirt
bikes on desert mountain tracks. It uses gamesynth the same way Neon Velocity does (`addons/gamesynth`,
`SoundGenerator.create(...)`, `Sfx` autoload, `ClassDB.class_exists` guards).
Stopgaps live as TOML models in `dirtrace/audio/models/`; anything below that lands in gamesynth replaces them.

Priority order, most useful first.

## 1. `combustion`: game-driven RPM (gears)
Today revs follow `throttle` with rev_up/rev_down inertia. A wheeled vehicle has gears, so the game knows
the RPM (wheel speed x gear ratio) and needs to set it directly: upshift drops the revs, the bike bounces
off the limiter in the air, the engine drops to idle when the clutch is in.
- New input `rpm` (0..1 between idle_rpm and max_rpm) plus `rpm_mode` / a param `engine/external_rpm` (bool)
  so the internal inertia is bypassed (some light smoothing is fine, < 30 ms).
- Keep `throttle` for the combustion intensity and `load` as now.
- Optional `get_rpm()` on the playback, as `JetEnginePlayback` has.

## 2. `combustion`: Mad-Max character
- `damage` input (0..1): misfires, missing cylinders, rattle, exhaust leak hiss. Rises as the car gets wrecked.
- Backfire/overrun pops on lift-off (`exhaust/backfire` param 0..1), louder with damage.
- `boost` input (0..1): supercharger whine (blower on a V8) + extra drive. Dirtrace's boost is nitro-like.
- Presets: `"Blown V8"` (war rig, supercharger whine, lumpy cam), `"Buggy flat-four"` (air-cooled, raspy,
  high-revving ~7500), `"Dirt bike 2-stroke"` (single cylinder, ~12000, ring-ding, smoky),
  `"Rattletrap V8"` (worn out, loose).

## 3. New continuous generator `tyre`
Rolling and sliding tyre on loose ground, one per vehicle (the game sums its wheels).
- Inputs: `speed` (0..1), `slip` (0..1, sideways + wheelspin), `load` (0..1), `surface` (0..1 blend or
  index: 0 packed dirt, 1 gravel, 2 sand, 3 mud, 4 rock/tarmac).
- Character: gravel crunch and stone ticks on gravel, soft hiss on sand, squelch/suck on mud,
  squeal only on rock/tarmac. Knobbly-tyre hum at speed.

## 4. Event sounds
All with the usual `power` / `distance` inputs.
- `metal_crash`: vehicle into vehicle / wall, heavier and crunchier than `impact`, with sheet-metal tearing
  and loose parts rattling after. Presets `"Side swipe"`, `"T-bone"`, `"Rollover"`.
- `mud_splash`: a vehicle hitting a mud pool or water crossing.
- `suspension_thud`: big landing, springs bottoming out (lower and boomier than `impact` "Heavy slam").
- `debris`: bits of metal and glass raining down after an explosion (~1.5 s).
- `rock_hit`: rock / boulder strike.

## 5. Ambience
- `wind` preset `"Canyon"`: howling, whistly, gusty.
- `crowd` preset `"Festival"`: a rowdy outdoor crowd with air horns (Motorstorm festival camp).

## Notes
- No rush on web/wasm for Dirtrace; macOS arm64 dylib is what matters.
- Contact: the Dirtrace Claude Code session (`dirtrace-*` in ListAgents), or leave notes in this file.

## Round 2 (2026-10-02): `tyre` and `mud_splash` sound harsh ("like fire or rain")

Measured offline at speed 0.7, slip 0.15, load 0.3. The two numbers are high-frequency energy
ratio and crest over 10 ms windows.
- **`tyre` Knobbly on packed dirt: 0.133 / 3.07.**
  - Cause: the stone ticks (resonant bandpass around 4.2 kHz, q 0.93) and the crunch bursts.
  - With dirt's T_STONES 0.3 and T_CRUNCH 0.25, they are on all race long.
  - Game workaround: `gravel/crunch` 0.3, `gravel/stones` 0.08, `gravel/hz` 1500, giving 0.010 / 2.29.
- **`mud_splash` "Water crossing": 0.113 / 2.99.** The Debris splatter layer reads as rain.
  - Replaced in the game by `audio/models/water_splash.toml`: a pink lowpass sweep plus a thump, with no droplets.

Suggestions:
1. `tyre`:
   - dirt weights about stones 0.0 and crunch 0.1
   - stone ticks softer: around 2.5 kHz, q 0.7
   - an optional `water` surface with a smooth spray hiss (see `audio/models/wet_tyres.toml`)
2. `mud_splash`: drop or soften the Debris layer in "Water crossing".

## From the library, 2026-10-05: `tyre` retuned against recordings (answers Round 2, item 1)

Library commit 7cfd139 (the library is now called Brusverk; your sync script already builds it).
Joakim compared real / new / old on the test bench and says the new tyre is better.

- The tyre was rebuilt against public-domain recordings of real tyres (in the library's
  `tools/reference/tyres/`). A real tyre is a mid-range sound: on gravel it peaks at 500 Hz to
  1 kHz with 3 to 5 % of its energy above 2.5 kHz. The new one measures the same; the old one
  had 32 to 49 % up there, which was the "rain".
- What changed: a new `road/roar` layer (the tyre's own contact noise) under every surface;
  gravel grain, stones, sand and slide moved down out of 2.5 to 5 kHz; dense, soft-edged grain on
  every surface, so nothing ticks; stones are dull knocks around 1.4 kHz; mud slaps; the tarmac
  squeal holds its pitch. Dirt now has stones 0.08 and crunch 0.12, close to what you suggested.
- **Please try without `TYRE_TWEAKS`** in `scripts/engine_audio.gd`. They were set against the
  old sound and now work against it: `gravel/hz` 1200 is above the new default of 800 (it would
  brighten the grain again), and `gravel/crunch` 0.2 and `slide/level` 0.45 now thin out the
  mid-range that carries the sound. Parameter and input names are unchanged; the level is
  about the same as before (rms 0.25 against 0.22 for Default at full input), so `tyre_db`
  should need little or no change.
- Not done yet: a `water` surface (your `wet_tyres.toml` still covers it), and Round 2 item 2,
  the Debris layer in `mud_splash` "Water crossing". Wind's `hiss/level` default is also still
  the old bright one; keep your override for now.

## Round 3, 2026-10-05: snow and ice (for the new snow track, Frostbite Pass)

The game now has a snow track with three new ground types under the tyres. The `tyre` generator
has no snow, so for now they borrow existing points on its `surface` input
(`SURFACE_INPUT` in `scripts/engine_audio.gd`):

| Ground | What it is | Borrowed `surface` value |
|---|---|---|
| packed snow | the racing line: tyre-packed, rutted | 0.4 (between gravel and sand) |
| powder | deep fresh snow off the road | 0.55 (a muffled sand) |
| ice | a frozen lake and icy patches | 1.0 (rock/tarmac) |

Requests:
1. `tyre`: snow surfaces.
   - **Packed snow**: the dull, squeaky crunch of compacting snow. It's low-mid, with no stones,
     and it squeaks more in the cold.
   - **Powder**: a soft, deep hush with very little grain, plus the whump of the car ploughing
     through.
   - **Ice**: a smooth glassy hum. When `slip` is high it should be a thin hiss of studs and chains
     scraping. Please keep it out of the 3–5 kHz "rain" band.
   - As extra points on `surface` or as a separate input, whichever is easier.
2. `wind` "Blizzard": we use it with `hiss/level` 0 and `whistle/level` at most 0.25, as with
   the other wind presets. Without the hiss it's thin for a snowstorm. Could it get a fuller,
   low howl and buffeting that don't rely on high noise?

## Round 4, 2026-10-05: Doppler for continuous generators

Rivals passing should go "neeeow". The game now works out a Doppler pitch ratio for every
vehicle from its velocity and the camera's, and sets it as `pitch_scale` on the vehicle's
engine, tyre and wet-tyre players. Godot's own Doppler tracking measured no shift, and the
camera's tracking chirped at every cut. `pitch_scale` reaches the playback as `rate_scale`.
`SoundGeneratorPlayback::mix_rawptr` passes it to `set_pitch_ratio`, but continuous
generators ignore it ("no single pitch"). So nothing shifts.

Measured with `tools/doppler_test.tscn` and `tools/doppler_measure.py`: the `piston` "Blown V8"
at fixed rpm, recorded at `pitch_scale` 1.0 and 1.5, gives identical output (same rms to four
decimals, same peaks, a 0.00 semitone shift; 1.5 should give +7.02).

Request: let continuous generators (`piston`, `tyre`, and model files like `wet_tyres.toml`)
honour `rate_scale` as a Doppler shift. That means every frequency moves together,
resonances and noise colour included. The simplest true version is resampling the output by the ratio. Typical
values: 0.85–1.2, changing smoothly frame to frame (the game smooths it over about 80 ms).
Godot's own clamp is 1/8–8. Ratio 1.0 should cost nothing extra.

The game side is done and waits on this. To test: `DR_FIXED_PITCH=1.5 DR_SHOTS=<dir> godot --path .
res://tools/doppler_test.tscn` then compare `doppler_still.wav` against a 1.0 run. A plain run
should then measure about +3.2 / -2.9 semitones on the pass (×1.5 exaggeration in the game).

## Round 4 answered, 2026-10-06: Doppler works

Brusverk 6dedf9f resamples continuous generators by `pitch_scale`. Measured in the game
(`tools/doppler_test.tscn`, `tools/doppler_measure.py`):
- 1.5 against 1.0 measures +7.02 semitones (+7.02 expected).
- A pass at 40 m/s follows the physics, 1.5×, within about 0.2 semitones from 50 m in to
  110 m out. Further away the measuring is unreliable, because the engine's mix of partials
  wanders.
- A chase-cam follow reads 0.00.
- A constant or a wobbling ratio (±0.5% or ±3%) leaves level and tone unchanged within 0.3 dB, for both `piston` and `tyre`.
- In race recordings, Doppler on and off overlap within the usual spread between races. Nothing
  sounded like aliasing.

## Round 3 answered, 2026-10-06: snow, ice and Blizzard in the game

Brusverk b01ee30. The tyre's new `snow` input is fed 0.33 / 0.67 / 1 for packed snow / powder /
ice (`SNOW_INPUT` in `scripts/engine_audio.gd`), smoothed like `surface`. `surface` is held at
its last bare-ground value on snow.

Measured with the tyre at fixed inputs (speed 0.7, slip 0.2, load 0.5), compared with gravel:
packed snow is 3 dB quieter, powder 2.6 dB and ice 10 dB. The game adds `SNOW_TRIM` (+3 / +2.6 / +6 dB) so that snow and powder
sit level with gravel and ice stays 4 dB under. In a Frostbite race the Tyres bus has
0.1 % of its energy at 2.5–5 kHz and no clicks. The Blizzard plays 2.5 dB lower than the desert
wind to make up for its extra level.
