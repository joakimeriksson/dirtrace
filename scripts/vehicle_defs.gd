class_name VehicleDefs
extends RefCounted

## Vehicle classes. Wheel mounts are the top of each suspension strut in the body's frame
## (forward is -Z). When the class's model has `wheel_*` nodes, their positions win, so the
## Blender script and the physics never disagree; the numbers here drive the grey-box.

const BUGGY := {
	"id": "buggy",
	"name": "SANDCAT",
	"class": "Buggy",
	"blurb": "Light tube-frame buggy. Long-travel suspension, eats bumps, flies far.",
	"model": "res://models/vehicles/buggy.glb",
	"mass": 900.0,
	"box": Vector3(1.7, 0.75, 3.5),   ## chassis collider
	"box_y": 0.35,
	"com_y": -0.35,
	"wheels": [
		{"name": "wheel_fl", "pos": Vector3(-0.95, 0.0, -1.35), "steer": true, "drive": false},
		{"name": "wheel_fr", "pos": Vector3(0.95, 0.0, -1.35), "steer": true, "drive": false},
		{"name": "wheel_rl", "pos": Vector3(-1.0, 0.0, 1.25), "steer": false, "drive": true},
		{"name": "wheel_rr", "pos": Vector3(1.0, 0.0, 1.25), "steer": false, "drive": true},
	],
	"wheel_radius": 0.42,
	"wheel_up": Vector2(0.2, 0.11),   ## metres a front and a rear wheel can rise before the body goes with it
	"rest": 0.6,            ## suspension travel at rest length, metres
	"spring": 15000.0,      ## N/m per wheel
	"damper": 1500.0,
	"top_speed": 47.0,      ## m/s
	"drive_force": 9000.0,  ## N at standstill
	"brake_force": 9000.0,
	"grip": 1.2,            ## friction coefficient on packed dirt
	"lateral_stiffness": 9.0,
	"steer_max": 0.55,      ## radians at walking pace
	"steer_fast": 0.16,     ## radians at top speed
	"air_control": 1.6,
	"crash_dv": 26.0,       ## a velocity change past this in one hit wrecks it
	## Engine sound: gamesynth generator, preset, param overrides on top of the preset, and a
	## level trim in dB. `piston` is gamesynth's physical engine model (firing order into two
	## exhaust banks, pipes as resonators); the trims match each preset to the loudness of the
	## `combustion` preset it replaced.
	"engine": ["piston", "Blown V8", {"engine/closed_quiet_db": 6.0}, -1.0],   # blown drag V8; quieter off the throttle, so flat out hits harder
	"gears": 5,
	"paint": Color(0.06, 0.34, 0.62),
}

const RIG := {
	"id": "rig",
	"name": "DUNE HAULER",
	"class": "Big Rig",
	"blurb": "Big-diesel desert-race truck. Slow off the line, unstoppable once rolling. Shoves everything.",
	"model": "res://models/vehicles/rig.glb",
	"mass": 2600.0,
	"box": Vector3(2.3, 1.3, 4.9),
	"box_y": 0.55,
	"com_y": -0.4,
	"wheels": [
		{"name": "wheel_fl", "pos": Vector3(-1.2, 0.0, -1.85), "steer": true, "drive": true},
		{"name": "wheel_fr", "pos": Vector3(1.2, 0.0, -1.85), "steer": true, "drive": true},
		{"name": "wheel_rl", "pos": Vector3(-1.25, 0.0, 1.75), "steer": false, "drive": true},
		{"name": "wheel_rr", "pos": Vector3(1.25, 0.0, 1.75), "steer": false, "drive": true},
	],
	"wheel_radius": 0.62,
	"wheel_up": Vector2(0.15, 0.14),   ## metres a front and a rear wheel can rise before the body goes with it
	"rest": 0.65,
	"spring": 42000.0,
	"damper": 4800.0,
	"top_speed": 43.0,
	"drive_force": 19500.0,
	"brake_force": 24000.0,
	"grip": 1.05,
	## Snow chains: it keeps going on ice; heavy, so it sinks in powder.
	"surface_grip": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.1, 1.0, 1.25],
	"surface_drag": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.25, 1.0],
	"lateral_stiffness": 7.0,
	"steer_max": 0.5,
	"steer_fast": 0.12,
	"air_control": 0.8,
	"crash_dv": 32.0,
	"engine": ["piston", "War rig V8", {"turbo/level": 0.45, "turbo/hz": 5500.0, "turbo/blowoff": 0.9}, 4.5],   # a huge diesel V8 on open stacks, engine brake; turbo whistle pitched up above the clatter
	"gears": 6,
	"paint": Color(0.85, 0.36, 0.08),
}

const BIKE := {
	"id": "bike",
	"name": "BONESHAKER",
	"class": "Dirt Bike",
	"blurb": "Big-single dirt bike. Quickest off the line and in the air. One bad landing and you're off.",
	"model": "res://models/vehicles/bike.glb",
	"mass": 240.0,
	"box": Vector3(0.55, 1.0, 1.9),
	"box_y": 0.45,
	"com_y": -0.3,
	## Physics runs the bike on a narrow pair of contacts per wheel (an arcade trick: it can't
	## fall over by itself); the lean you see is applied to the model only.
	"wheels": [
		{"name": "wheel_f", "x": -0.4, "pos": Vector3(0.0, 0.0, -0.78), "steer": true, "drive": false},
		{"name": "wheel_f", "x": 0.4, "pos": Vector3(0.0, 0.0, -0.78), "steer": true, "drive": false},
		{"name": "wheel_r", "x": -0.4, "pos": Vector3(0.0, 0.0, 0.72), "steer": false, "drive": true},
		{"name": "wheel_r", "x": 0.4, "pos": Vector3(0.0, 0.0, 0.72), "steer": false, "drive": true},
	],
	"wheel_radius": 0.36,
	"rest": 0.5,
	"spring": 4500.0,
	"damper": 560.0,
	"bump_travel": 0.07,   ## metres past ride height where the bump stops start to bite
	"top_speed": 49.0,
	"drive_force": 3400.0,
	"brake_force": 3000.0,
	"grip": 1.5,
	## Two narrow tyres: ice is treacherous, powder bogs it down.
	"surface_grip": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.9, 0.8],
	"surface_drag": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.3, 1.0],
	"lateral_stiffness": 8.0,
	"steer_max": 0.38,
	"steer_fast": 0.06,
	## Rider aids, on the player's bike only: full input is capped at this share of the tightest
	## turn the tyres can hold, it takes `steer_time` seconds to wind on, the turn rate follows
	## the steering (`yaw_follow`), and `steer_expo` softens the stick near the centre. Without
	## them the short, light bike swung about at the slightest touch.
	"steer_assist": 0.95,
	"steer_time": 0.22,
	"steer_expo": 1.4,
	"yaw_follow": 8.0,   ## how firmly the turn rate follows the steering (1/s)
	"air_control": 2.6,
	"air_yaw": 0.3,      ## spinning in the air: less than the cars (0.7)
	"crash_dv": 19.0,
	"bike": true,
	## Rotational inertia as if the bike were a box this big. Its real shape (narrow, 240 kg)
	## spins up from every bump; a bike and rider resist that far more than a thin box does.
	"inertia_box": Vector3(1.6, 1.2, 2.4),
	"lean_max": 0.75,    ## radians of lean in a fast turn
	# A two-stroke MX single (fitted by eye to a Honda CR85 recording): fires every turn, a short
	# ringing expansion-chamber pipe, no valvetrain, pops on the overrun.
	"engine": ["piston", "Thumper", {
		"engine/cycle": 1.0, "engine/idle_rpm": 1000.0, "engine/max_rpm": 11000.0, "engine/rev_limiter": 0.6, "engine/roughness": 0.6,
		"pulse/degrees": 40.0, "pulse/turbulence": 1.0, "pulse/steepening": 0.5,
		"exhaust/header_m": 0.25, "exhaust/length_m": 0.6, "exhaust/resonance": 0.85, "exhaust/muffling": 0.12, "exhaust/drive": 0.5, "exhaust/overrun_burble": 0.6,
		"intake/level": 0.5, "intake/hz": 900.0, "mechanical/valvetrain": 0.0, "mechanical/block": 0.2,
	}, -5.1],
	"gears": 5,
	"paint": Color(0.7, 0.1, 0.08),
}

const ATV := {
	"id": "atv",
	"name": "RATTLER",
	"class": "ATV",
	"blurb": "Four-wheel-drive scrapyard quad. Nimble, quick off the line, at home on the narrow lines. Light enough to get thrown around.",
	"model": "res://models/vehicles/atv.glb",
	"mass": 330.0,
	"box": Vector3(1.1, 0.8, 1.9),
	"box_y": 0.45,
	"com_y": -0.25,
	"wheels": [
		{"name": "wheel_fl", "pos": Vector3(-0.5, 0.0, -0.64), "steer": true, "drive": true},
		{"name": "wheel_fr", "pos": Vector3(0.5, 0.0, -0.64), "steer": true, "drive": true},
		{"name": "wheel_rl", "pos": Vector3(-0.52, 0.0, 0.6), "steer": false, "drive": true},
		{"name": "wheel_rr", "pos": Vector3(0.52, 0.0, 0.6), "steer": false, "drive": true},
	],
	"wheel_radius": 0.32,
	"wheel_up": Vector2(0.11, 0.09),   ## metres a front and a rear wheel can rise before the body goes with it
	"rest": 0.4,
	"spring": 9500.0,
	"damper": 760.0,
	"top_speed": 48.0,
	"drive_force": 4000.0,
	"brake_force": 3900.0,
	"grip": 1.35,
	"lateral_stiffness": 9.0,
	"steer_max": 0.55,
	"steer_fast": 0.1,
	"air_control": 2.2,
	"crash_dv": 21.0,
	## Rotational inertia as if it were a box this big: a rider and a short wheelbase on a
	## 330 kg body would otherwise spin round from every slide.
	"inertia_box": Vector3(1.7, 1.3, 2.7),
	# A sport-quad V-twin: the twin's uneven beat, revving higher, open and raspy, pops on the lift.
	"engine": ["piston", "V-twin", {
		"engine/idle_rpm": 1100.0, "engine/max_rpm": 8000.0, "engine/rev_limiter": 0.7,
		"exhaust/muffling": 0.04, "exhaust/drive": 0.5, "exhaust/overrun_burble": 0.8, "exhaust/backfire": 0.5,
		"pulse/steepening": 0.6, "pulse/turbulence": 0.9, "intake/level": 0.7, "intake/hz": 420.0,
	}, 3.0],
	"gears": 5,
	"paint": Color(0.85, 0.62, 0.12),
	## Grip and rolling drag per surface (dirt, gravel, sand, mud, rock, water, snow, powder,
	## ice), times the usual; surfaces left off the end are 1.0.
	"surface_grip": [1.0, 1.0, 1.05, 0.95, 1.0, 1.0, 1.05, 1.1, 0.95],
}

const RALLY := {
	"id": "rally",
	"name": "SANDSTORM",
	"class": "Rally Car",
	"blurb": "Stripped rally hatchback. Fastest thing on hard dirt and gravel, low and twitchy over the rough, hates the mud.",
	"model": "res://models/vehicles/rally.glb",
	"mass": 1150.0,
	"box": Vector3(1.75, 1.1, 3.9),
	"box_y": 0.75,
	"com_y": -0.35,
	"wheels": [
		{"name": "wheel_fl", "pos": Vector3(-0.8, 0.0, -1.3), "steer": true, "drive": true},
		{"name": "wheel_fr", "pos": Vector3(0.8, 0.0, -1.3), "steer": true, "drive": true},
		{"name": "wheel_rl", "pos": Vector3(-0.8, 0.0, 1.22), "steer": false, "drive": true},
		{"name": "wheel_rr", "pos": Vector3(0.8, 0.0, 1.22), "steer": false, "drive": true},
	],
	"wheel_radius": 0.36,
	"wheel_up": Vector2(0.13, 0.13),   ## metres a front and a rear wheel can rise before the body goes with it
	"rest": 0.38,
	"spring": 26000.0,
	"damper": 2300.0,
	"top_speed": 52.0,
	"drive_force": 11500.0,
	"brake_force": 13000.0,
	"grip": 1.28,
	"lateral_stiffness": 9.5,
	"steer_max": 0.5,
	"steer_fast": 0.12,
	"air_control": 1.1,
	"crash_dv": 24.0,
	# Turbo boxer rally car: the boxer burble, a turbo whistle up high (out of the 2-5 kHz band)
	# with blow-off, and anti-lag crackle and bangs on the lift.
	"engine": ["piston", "Boxer rumble", {
		"turbo/level": 0.5, "turbo/hz": 7500.0, "turbo/lag_s": 0.6, "turbo/blowoff": 0.9,
		"exhaust/backfire": 1.0, "exhaust/overrun_burble": 1.0, "exhaust/muffling": 0.2, "exhaust/drive": 0.5,
	}, 0.3],
	"gears": 6,
	"paint": Color(0.88, 0.85, 0.78),
	## Studded rally tyres bite on snow and ice; low, so it ploughs in powder.
	"surface_grip": [1.08, 1.1, 0.85, 0.72, 1.08, 0.75, 1.12, 0.85, 1.3],
	"surface_drag": [1.0, 1.0, 1.4, 1.5, 1.0, 1.3, 1.0, 1.4, 1.0],
}

const PLUGGER := {
	"id": "plugger",
	"name": "MUDHOG",
	"class": "Mud Plugger",
	"blurb": "Pickup on tractor tyres. Slow to wind up, rolls over anything, and the mud is where it eats everyone else.",
	"model": "res://models/vehicles/plugger.glb",
	"mass": 2800.0,
	"box": Vector3(2.3, 1.4, 4.6),
	"box_y": 1.9,
	"com_y": -0.7,
	"wheels": [
		{"name": "wheel_fl", "pos": Vector3(-1.22, 0.0, -1.65), "steer": true, "drive": true},
		{"name": "wheel_fr", "pos": Vector3(1.22, 0.0, -1.65), "steer": true, "drive": true},
		{"name": "wheel_rl", "pos": Vector3(-1.22, 0.0, 1.55), "steer": false, "drive": true},
		{"name": "wheel_rr", "pos": Vector3(1.22, 0.0, 1.55), "steer": false, "drive": true},
	],
	"wheel_radius": 0.82,
	"wheel_up": Vector2(0.08, 0.11),   ## metres a front and a rear wheel can rise before the body goes with it
	"rest": 0.75,
	"spring": 30000.0,
	"damper": 4600.0,
	"top_speed": 41.0,
	"drive_force": 21000.0,
	"brake_force": 26000.0,
	"grip": 1.12,
	"lateral_stiffness": 6.5,
	"steer_max": 0.48,
	"steer_fast": 0.12,
	"air_control": 0.7,
	"crash_dv": 34.0,
	"engine": ["piston", "Muscle V8", {"engine/closed_quiet_db": 6.0, "exhaust/closed_dark": 0.3}, 1.8],   # big-cam V8; quieter and darker off the throttle, like a real one
	"gears": 4,
	"paint": Color(0.42, 0.66, 0.1),
	"surface_grip": [1.0, 1.0, 1.2, 1.45, 0.95, 1.4, 1.05, 1.35, 0.95],
	"surface_drag": [1.0, 1.0, 0.5, 0.3, 1.0, 0.4, 1.0, 0.35, 1.0],
}

## The other motorbikes ride on the BONESHAKER's running gear (see tools/blender/build_bike.py):
## a heavy rally-raid twin, fast and steady but slow to turn and to fly...
static var BIKE_RAID: Dictionary = BIKE.merged({
	"id": "bike_raid",
	"name": "DUNE WOLF",
	"class": "Rally-Raid Bike",
	"blurb": "Big desert twin. The fastest bike, and the steadiest. Heavy in the air, slow to change its mind.",
	"model": "res://models/vehicles/bike_raid.glb",
	"mass": 290.0,
	"spring": 5450.0,
	"damper": 690.0,
	"top_speed": 51.5,
	"drive_force": 3700.0,
	"brake_force": 3500.0,
	"grip": 1.42,
	"surface_drag": [1.0, 1.0, 0.92, 1.0, 1.0, 1.0, 1.0, 1.35, 1.0],
	"steer_time": 0.27,
	"air_control": 2.0,
	"crash_dv": 22.0,
	"lean_max": 0.68,
	"engine": ["piston", "V-twin", {}, -1.6],
	"gears": 6,
	"paint": Color(0.06, 0.2, 0.42),
}, true)

## ...and an old air-cooled scrambler: slower, but it pulls from nothing and grips like a tractor.
static var BIKE_SCRAMBLER: Dictionary = BIKE.merged({
	"id": "bike_scrambler",
	"name": "RUST SAINT",
	"class": "Scrambler",
	"blurb": "Old twin with a tractor's pull. Hangs on in mud and on ice where the others slide. Runs out of breath early.",
	"model": "res://models/vehicles/bike_scrambler.glb",
	"mass": 255.0,
	"spring": 4800.0,
	"damper": 600.0,
	"top_speed": 46.5,
	"drive_force": 3750.0,
	"grip": 1.55,
	"surface_grip": [1.0, 1.0, 1.0, 1.1, 1.0, 1.05, 1.05, 1.0, 0.95],
	"steer_time": 0.2,
	"air_control": 2.3,
	"crash_dv": 21.0,
	"engine": ["piston", "Thumper", {}, -1.4],
	"gears": 4,
	"paint": Color(0.1, 0.22, 0.13),
}, true)

static var ALL: Array = [BUGGY, RALLY, ATV, BIKE, BIKE_RAID, BIKE_SCRAMBLER, PLUGGER, RIG]


## The kind of machine, for things every motorbike shares: its class id, or "bike".
static func kind(d: Dictionary) -> String:
	return "bike" if d.get("bike", false) else String(d.id)


static func by_id(id: String) -> Dictionary:
	for d in ALL:
		if d.id == id:
			return d
	return BUGGY
