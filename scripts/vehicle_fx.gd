class_name VehicleFx
extends Node3D

## Per-vehicle effects: dust plumes behind the wheels (tan on dirt and sand, dark sprays of
## mud, white splashes in water, clouds of snow and thrown clumps of powder), exhaust flame while boosting, and smoke from a cooked engine.

var _wheel_fx: Array = []     ## [{dust, mud, wheel}]
var _flame: GPUParticles3D
var _smoke: GPUParticles3D
@onready var vehicle: Vehicle = get_parent()

const DUST_COLORS := {
	Vehicle.Surface.DIRT: Color(0.72, 0.5, 0.34),
	Vehicle.Surface.GRAVEL: Color(0.66, 0.56, 0.45),
	Vehicle.Surface.SAND: Color(0.86, 0.7, 0.52),
	Vehicle.Surface.ROCK: Color(0.6, 0.52, 0.45),
	Vehicle.Surface.SNOW: Color(0.9, 0.93, 0.97),
	Vehicle.Surface.POWDER: Color(0.95, 0.97, 1.0),
	Vehicle.Surface.ICE: Color(0.82, 0.88, 0.94),
}
## How much of a plume each surface throws up: ice only gives a little frost when sliding.
const DUST_AMOUNT := {Vehicle.Surface.SNOW: 0.55, Vehicle.Surface.POWDER: 0.75, Vehicle.Surface.ICE: 0.25}


func _ready() -> void:
	# The emitters jump from contact point to contact point: nothing here should be eased.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Rear wheels kick up the dust (and all of them on a bike, there are only two).
	for w in vehicle.wheels:
		if w.drive or vehicle.def.get("bike", false):
			_wheel_fx.append({"wheel": w, "dust": _dust_emitter(), "mud": _mud_emitter()})
	_flame = _flame_emitter()
	_smoke = _engine_smoke()


func _dust_emitter() -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, 0)
	m.spread = 40.0
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 3.5
	m.gravity = Vector3(0, 0.25, 0)
	m.damping_min = 0.8
	m.damping_max = 1.6
	m.scale_min = 0.8
	m.scale_max = 1.6
	m.scale_curve = FxLib.grow_curve(0.4, 3.2)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0.0)], [0.0, 0.12, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 70
	p.lifetime = 2.6
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(2.2, "dust")
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 40, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _mud_emitter() -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, 1)
	m.spread = 25.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 8.0
	m.gravity = Vector3(0, -14, 0)
	m.scale_min = 0.3
	m.scale_max = 0.8
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0)], [0.6, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 0.9
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(0.5, "dust")
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 30, 40))
	add_child(p)
	return p


func _flame_emitter() -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 0.2, 1)
	m.spread = 8.0
	m.initial_velocity_min = 6.0
	m.initial_velocity_max = 9.0
	m.gravity = Vector3.ZERO
	m.scale_curve = FxLib.grow_curve(1.0, 0.2)
	m.color_ramp = FxLib.ramp([Color(0.6, 0.7, 1.0, 1), Color(1, 0.6, 0.2, 0.9), Color(1, 0.3, 0.05, 0.0)], [0.0, 0.3, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.18
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(0.35, "fire")
	p.local_coords = true
	p.emitting = false
	var anchor := vehicle.find_child("fx_exhaust", true, false) as Node3D
	var pos := Vector3(0.0, 0.6, vehicle.def.box.z * 0.5)
	if anchor:
		pos = vehicle.to_local(anchor.global_position)
	p.position = pos
	vehicle.add_child.call_deferred(p)
	return p


func _engine_smoke() -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 20.0
	m.initial_velocity_min = 1.5
	m.initial_velocity_max = 3.0
	m.gravity = Vector3(0, 1.0, 0)
	m.scale_curve = FxLib.grow_curve(0.5, 2.5)
	m.color_ramp = FxLib.ramp([Color(0.1, 0.1, 0.1, 0.0), Color(0.12, 0.11, 0.1, 0.6), Color(0.3, 0.3, 0.3, 0.0)], [0.0, 0.2, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 30
	p.lifetime = 2.5
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(1.5, "dust")
	p.local_coords = false
	p.emitting = false
	add_child(p)
	return p


func _process(_delta: float) -> void:
	var v := vehicle
	var speed := absf(v.speed)
	for fx in _wheel_fx:
		var w: Dictionary = fx.wheel
		var dust: GPUParticles3D = fx.dust
		var mud: GPUParticles3D = fx.mud
		var on := bool(w.contact) and not v.is_wrecked and (speed > 3.0 or float(w.slip) > 0.3)
		var surf: int = w.surface
		var wet := surf == Vehicle.Surface.MUD or surf == Vehicle.Surface.WATER
		# Clumps: mud and water spray, and powder snow thrown off the tyres.
		var clumps := wet or surf == Vehicle.Surface.POWDER
		if on:
			dust.global_position = w.point + Vector3.UP * 0.3
			mud.global_position = w.point + Vector3.UP * 0.2
			# Mud spray flies back off the tyre.
			mud.global_basis = v.global_basis
		var intensity := clampf(speed / 30.0 + float(w.slip) * 0.8, 0.0, 1.0)
		dust.emitting = on and (not wet or surf == Vehicle.Surface.WATER)
		dust.amount_ratio = clampf(intensity * DUST_AMOUNT.get(surf, 1.0), 0.0, 1.0)
		if dust.emitting:
			var c: Color = DUST_COLORS.get(surf, Color(0.85, 0.85, 0.82))
			if surf == Vehicle.Surface.WATER:
				c = Color(0.85, 0.82, 0.75)
			(dust.process_material as ParticleProcessMaterial).color = c
		mud.emitting = on and clumps and speed > 4.0
		mud.amount_ratio = intensity
		if mud.emitting:
			var clump := Color(0.55, 0.45, 0.35)
			if surf == Vehicle.Surface.MUD:
				clump = Color(0.2, 0.14, 0.09)
			elif surf == Vehicle.Surface.POWDER:
				clump = Color(0.92, 0.95, 1.0)
			(mud.process_material as ParticleProcessMaterial).color = clump
	_flame.emitting = v.boosting and not v.is_wrecked
	_smoke.emitting = v.heat > 0.7 or v.damage > 0.75
	if _smoke.emitting:
		_smoke.global_position = v.global_position + v.global_basis.y * 1.0
