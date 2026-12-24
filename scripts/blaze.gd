class_name Blaze
extends Node3D

## A wreck on fire: simulated flames that stand upright whatever way up the wreck has come to
## rest, sparks rising out of them and light flickering on the ground. Burns for `seconds`, then
## dies down to nothing.

const RATE := 27.0     ## frames of the fire's film per second

var seconds := 7.0
var size := 1.0

var _cards: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _embers: GPUParticles3D
var _age := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = FxLib.sheet_quad("burn")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 6.0
		mi.set_instance_shader_parameter("mirror", 1.0 if i == 0 else -1.0)
		mi.set_instance_shader_parameter("thick", 2.4)
		mi.set_instance_shader_parameter("heat", 0.78)
		mi.set_meta("start", randf() * 64.0)
		add_child(mi)
		_cards.append(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.omni_range = 10.0 * size
	_light.position = Vector3.UP * 1.6
	add_child(_light)
	_embers = Tumble.sparks(26, 1.6, 0.03)
	var m := _embers.process_material as ParticleProcessMaterial
	m.gravity = Vector3(0.8, 2.5, 0.2)
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 4.0
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 2.0
	add_child(_embers)
	_follow()


func _follow() -> void:
	var on := get_parent() as Node3D
	global_transform = Transform3D(Basis(), on.global_position)


func _process(delta: float) -> void:
	_follow()
	_age += delta
	var left := seconds - _age
	if left < -2.0:
		queue_free()
		return
	var power := smoothstep(0.0, 0.5, _age) * smoothstep(-1.0, 2.5, left)
	for i in _cards.size():
		var c := _cards[i]
		var tall := (6.4 if i == 0 else 4.4) * size * (0.5 + 0.5 * power)
		c.scale = Vector3.ONE * tall
		c.position = Vector3(0.0, -0.35, 0.0) if i == 0 else Vector3(0.7, -0.3, 0.5) * size
		c.set_instance_shader_parameter("frame", float(c.get_meta("start")) + _age * RATE * (1.0 if i == 0 else 1.17))
		c.set_instance_shader_parameter("fade", power)
	_light.light_energy = power * size * (2.6 + 0.9 * sin(_age * 23.0) * sin(_age * 9.7) + randf_range(-0.3, 0.3))
	_embers.emitting = left > 0.0
