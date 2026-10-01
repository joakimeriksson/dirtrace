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
	"engine": ["combustion", "V8 muscle", {"engine/cylinders": 4.0, "engine/idle_rpm": 1000.0, "engine/max_rpm": 7600.0, "exhaust/hz": 170.0, "engine/roughness": 0.35, "exhaust/drive": 0.55}],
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
	"lateral_stiffness": 7.0,
	"steer_max": 0.5,
	"steer_fast": 0.12,
	"air_control": 0.8,
	"crash_dv": 32.0,
	"engine": ["combustion", "V8 muscle", {"engine/idle_rpm": 650.0, "engine/max_rpm": 5600.0, "exhaust/hz": 80.0, "engine/roughness": 0.55, "exhaust/drive": 0.75}],
	"gears": 6,
	"paint": Color(0.27, 0.3, 0.17),
}

const BIKE := {
	"id": "bike",
	"name": "BONESHAKER",
	"class": "Dirt Bike",
	"blurb": "Two-stroke dirt bike. Quickest off the line and in the air. One bad landing and you're off.",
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
	"lateral_stiffness": 8.0,
	"steer_max": 0.42,
	"steer_fast": 0.06,
	"air_control": 2.6,
	"crash_dv": 19.0,
	"bike": true,
	"lean_max": 0.75,    ## radians of lean in a fast turn
	"engine": ["combustion", "Motorbike", {"engine/cylinders": 1.0, "engine/idle_rpm": 1500.0, "engine/max_rpm": 11500.0, "exhaust/hz": 260.0, "engine/roughness": 0.5}],
	"gears": 5,
	"paint": Color(0.7, 0.1, 0.08),
}

const ALL := [BUGGY, RIG, BIKE]


static func by_id(id: String) -> Dictionary:
	for d in ALL:
		if d.id == id:
			return d
	return BUGGY
