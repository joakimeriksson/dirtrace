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
	"engine": ["piston", "Blown V8", {}, -1.0],
	"gears": 5,
	"paint": Color(0.1, 0.3, 0.45),
}

const RIG := {
	"id": "rig",
	"name": "IRON MAW",
	"class": "War Rig",
	"blurb": "Armoured blown-V8 truck. Slow off the line, unstoppable once rolling. Shoves everything.",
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
	"engine": ["piston", "War rig V8", {}, 5.0],   # a huge diesel V8 on open stacks, turbo and engine brake
	"gears": 6,
	"paint": Color(0.27, 0.3, 0.17),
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
	"engine": ["piston", "Thumper", {"engine/rev_limiter": 1.0}, 5.5],   # a big four-stroke single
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
	"engine": ["piston", "V-twin", {}, 4.3],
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
	"engine": ["piston", "Boxer rumble", {}, 2.2],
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
	"engine": ["piston", "Muscle V8", {}, 1.5],
	"gears": 4,
	"paint": Color(0.3, 0.42, 0.22),
	"surface_grip": [1.0, 1.0, 1.2, 1.45, 0.95, 1.4, 1.05, 1.35, 0.95],
	"surface_drag": [1.0, 1.0, 0.5, 0.3, 1.0, 0.4, 1.0, 0.35, 1.0],
}

const ALL := [BUGGY, RALLY, ATV, BIKE, PLUGGER, RIG]


static func by_id(id: String) -> Dictionary:
	for d in ALL:
		if d.id == id:
			return d
	return BUGGY
