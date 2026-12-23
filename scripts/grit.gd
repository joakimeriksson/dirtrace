class_name Grit
extends GPUParticles3D

## Sand on the wind around the camera on the dry tracks: specks that catch the sun and streak
## past at speed.

const WIND := Vector3(6.0, 0.0, 2.0)

var _camera: Camera3D
var _last := Vector3.ZERO


func setup(camera: Camera3D) -> void:
	_camera = camera
	name = "Grit"
	amount = 900
	lifetime = 3.0
	preprocess = 3.0
	local_coords = false
	visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(26.0, 5.0, 26.0)
	m.direction = WIND.normalized()
	m.spread = 18.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 9.0
	m.gravity = Vector3(0.0, -0.3, 0.0)
	m.scale_min = 0.5
	m.scale_max = 1.5
	m.color_ramp = FxLib.ramp([Color(1, 0.85, 0.62, 0.0), Color(1, 0.85, 0.62, 0.5), Color(1, 0.85, 0.62, 0.0)], [0.0, 0.3, 1.0])
	process_material = m
	draw_pass_1 = FxLib.quad(0.035, "flake")
	_last = camera.global_position


func _process(delta: float) -> void:
	if _camera == null:
		return
	var p := _camera.global_position
	var vel := (p - _last) / maxf(delta, 0.001)
	_last = p
	global_position = p + Vector3(vel.x, 0.0, vel.z).limit_length(45.0) * 0.8
