class_name VehicleFx
extends Node3D

## Per-vehicle effects: dust plumes behind the wheels (tan on dirt and sand, dark sprays of
## mud, white splashes in water, clouds of snow and thrown clumps of powder), a flame out of the exhausts while boosting, brake lights, and smoke from a cooked engine.

var _wheel_fx: Array = []     ## [{dust, mud, wheel}]
var _flames: Array[MeshInstance3D] = []
var _flame_light: OmniLight3D
var _haze: MeshInstance3D
var _lamps: StandardMaterial3D
var _sun: DirectionalLight3D
var _sun_wait := randf() * 0.25
var _sunlit := 1.0
var _sunshine := 1.0
## The track's own cast on the dust, and how damp its roads are (damp ground hardly dusts).
var dust_tint := Color.WHITE
var damp := 0.0
var terrain: Terrain   ## set by the race where things grow: turf throws clods and grass, not dust
var _power := 0.0   ## how far the boost flame is lit, 0..1
var _smoke: GPUParticles3D
@onready var vehicle: Vehicle = get_parent()

const DUST_COLORS := {
	Vehicle.Surface.DIRT: Color(0.66, 0.53, 0.42),
	Vehicle.Surface.GRAVEL: Color(0.64, 0.57, 0.49),
	Vehicle.Surface.SAND: Color(0.8, 0.69, 0.55),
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
	_build_flames()
	_find_brake_lamps()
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
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.28), Color(1, 1, 1, 0.0)], [0.0, 0.08, 0.5, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 60 if vehicle.is_player else 44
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
	m.initial_velocity_min = 3.5
	m.initial_velocity_max = 11.0
	m.gravity = Vector3(0, -14, 0)
	m.scale_min = 0.25
	m.scale_max = 1.6
	m.scale_curve = FxLib.grow_curve(1.0, 0.7)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0)], [0.6, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 170 if vehicle.is_player else 100
	p.lifetime = 1.0
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(0.085, "splash")
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 30, 40))
	add_child(p)
	return p


## The pipes' mouths, as marked in the model (exhaust() in tools/blender/common.py): Y points out
## of the pipe and the scale is its radius.
func _pipes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in ["fx_exhaust", "fx_exhaust_l"]:
		var mouth := vehicle.find_child(n, true, false) as Node3D
		if mouth:
			out.append(mouth)
	return out


## The boost flame: a tongue and a glow in the mouth of each pipe, a light on the ground, and,
## for the player, the air shivering over it. All of it hangs on the model's own pipe, so it
## goes wherever the body leans, squats and sways.
func _build_flames() -> void:
	var pipes := _pipes()
	if pipes.is_empty():
		return
	for mouth in pipes:
		var radius := mouth.transform.basis.y.length()
		# Out of the pipe's scale, so everything below is in metres.
		var root := Node3D.new()
		root.scale = Vector3.ONE / radius
		mouth.add_child(root)
		var reach := 0.65 + radius * 7.0
		var cone := CylinderMesh.new()
		cone.bottom_radius = radius * 0.95
		cone.top_radius = radius * 0.5
		cone.height = reach
		cone.radial_segments = 16
		cone.rings = 14
		cone.cap_top = false
		cone.cap_bottom = false
		cone.material = FxLib.shader("res://shaders/exhaust_flame.gdshader")
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.position = Vector3.UP * (reach * 0.5 - radius * 0.4)   # rooted just inside the pipe
		mi.extra_cull_margin = 1.0
		mi.set_instance_shader_parameter("reach", reach)
		_add_flame(root, mi)
		var glow := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * radius * 6.5
		q.material = FxLib.shader("res://shaders/exhaust_glow.gdshader")
		glow.mesh = q
		glow.position = Vector3.UP * radius * 0.8
		_add_flame(root, glow)
	var first: Node3D = _flames[0].get_parent()
	_flame_light = OmniLight3D.new()
	_flame_light.light_color = Color(1.0, 0.55, 0.22)
	_flame_light.omni_range = 7.0
	_flame_light.light_energy = 0.0
	_flame_light.visible = false
	_flame_light.position = Vector3.UP * 0.7
	first.add_child(_flame_light)
	if vehicle.is_player:
		_haze = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.1, 0.9)
		q.material = FxLib.shader("res://shaders/heat_haze.gdshader")
		_haze.mesh = q
		_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_haze.position = Vector3.UP * 1.0
		first.add_child(_haze)


func _add_flame(root: Node3D, mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	root.add_child(mi)
	_flames.append(mi)


## Brake lights that work: this vehicle's own copy of the tail lamp glass.
func _find_brake_lamps() -> void:
	var glass := VehicleMaterials.role("taillamp")
	for mi in vehicle.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			if m.get_surface_override_material(i) == glass:
				if _lamps == null:
					_lamps = glass.duplicate()
				m.set_surface_override_material(i, _lamps)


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


## Is the vehicle in the shade of a cliff? Its dust would glow there otherwise: puffs don't
## read the shadow map (too many of them overlap), so one ray toward the sun stands in for it.
func _look_for_sun(delta: float) -> void:
	_sun_wait -= delta
	if _sun_wait <= 0.0:
		_sun_wait = 0.25
		if _sun == null:
			_sun = vehicle.get_parent().find_child("Sun", false, false) as DirectionalLight3D
		if _sun:
			var from := vehicle.global_position + Vector3.UP * 2.0
			var q := PhysicsRayQueryParameters3D.create(from, from + _sun.global_basis.z * 350.0, 1)
			_sunlit = 1.0 if vehicle.get_world_3d().direct_space_state.intersect_ray(q).is_empty() else 0.0
	_sunshine = move_toward(_sunshine, _sunlit, delta * 2.5)


func _process(delta: float) -> void:
	var v := vehicle
	_look_for_sun(delta)
	var shade := lerpf(0.36, 1.0, _sunshine)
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
		var turf := 0.0
		if terrain and on and not wet:
			var g := terrain.growth_at(w.point.x, w.point.z)
			turf = clampf((g.r + g.g + g.b) * 1.6, 0.0, 1.0)
		dust.amount_ratio = clampf(intensity * DUST_AMOUNT.get(surf, 1.0) * (1.0 - 0.75 * damp) * (1.0 - 0.8 * turf), 0.0, 1.0)
		if dust.emitting:
			var c: Color = DUST_COLORS.get(surf, Color(0.85, 0.85, 0.82))
			if surf == Vehicle.Surface.WATER:
				c = Color(0.85, 0.82, 0.75) if terrain == null else Color(0.88, 0.92, 0.95)
			c *= dust_tint
			(dust.process_material as ParticleProcessMaterial).color = Color(c.r * shade, c.g * shade, c.b * shade * lerpf(1.15, 1.0, _sunshine))
		# Dry ground throws some grit and small stones too, most of it when the tyre slips.
		var stony := surf == Vehicle.Surface.DIRT or surf == Vehicle.Surface.GRAVEL or surf == Vehicle.Surface.SAND
		mud.emitting = on and (clumps or stony) and speed > 4.0
		mud.amount_ratio = intensity if clumps else intensity * clampf(0.4 + 0.6 * float(w.slip) + 0.5 * maxf(damp, turf), 0.0, 1.0)
		if mud.emitting:
			var clump := Color(0.55, 0.45, 0.35)
			if surf == Vehicle.Surface.MUD:
				clump = Color(0.36, 0.29, 0.23)
			elif surf == Vehicle.Surface.POWDER:
				clump = Color(0.92, 0.95, 1.0)
			elif stony:
				clump = Color(0.66, 0.55, 0.47).lerp(Color(0.42, 0.37, 0.31), damp)
				if turf > 0.0:
					# Dark soil one moment, torn grass the next.
					clump = clump.lerp(Color(0.40, 0.46, 0.18) if fposmod(Time.get_ticks_msec() * 0.011, 1.0) < 0.55 else Color(0.30, 0.23, 0.16), turf)
			elif surf == Vehicle.Surface.WATER and terrain:
				clump = Color(0.82, 0.88, 0.92)
			var dim := lerpf(0.72, 1.0, _sunshine)
			clump = Color(clump.r * dim, clump.g * dim, clump.b * dim)
			(mud.process_material as ParticleProcessMaterial).color = clump
	_power = move_toward(_power, 1.0 if v.boosting and not v.is_wrecked else 0.0, delta * 7.0)
	# The wind of the vehicle's own speed drags the flames' tails back.
	var wind := (-v.linear_velocity * 0.011).limit_length(0.5)
	for f in _flames:
		f.visible = _power > 0.01
		if f.visible:
			f.set_instance_shader_parameter("power", _power)
			f.set_instance_shader_parameter("wind", wind)
	if _flame_light:
		_flame_light.visible = _power > 0.01
		_flame_light.light_energy = _power * randf_range(0.8, 1.2)
	if _haze:
		_haze.visible = _power > 0.01
		_haze.set_instance_shader_parameter("strength", _power * 0.5)
	if _lamps:
		_lamps.emission_energy_multiplier = lerpf(_lamps.emission_energy_multiplier, 9.0 if v.brake_in > 0.1 or v.handbrake_in else 1.6, minf(delta * 18.0, 1.0))
	_smoke.emitting = v.heat > 0.7 or v.damage > 0.75
	if _smoke.emitting:
		_smoke.global_position = v.global_position + v.global_basis.y * 1.0
