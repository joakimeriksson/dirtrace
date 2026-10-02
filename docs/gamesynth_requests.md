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
