class_name Snowfall
extends GPUParticles3D

## Falling snow on a snow track: a box of flakes around the camera, pushed sideways by the wind
## and fluttering as they fall. The flakes live in the world, so driving fast sends them
## streaming past; new ones are spawned ahead of where the camera is going.

const WIND := Vector3(5.0, 0.0, 2.5)   ## m/s, the storm's drift

var _camera: Camera3D
var _last := Vector3.ZERO


func setup(camera: Camera3D, intensity: float) -> void:
	_camera = camera
	name = "Snowfall"
	amount = int(7000 * clampf(intensity, 0.1, 2.0))
	lifetime = 5.0
	preprocess = 5.0
	local_coords = false
	visibility_aabb = AABB(Vector3(-80, -40, -80), Vector3(160, 80, 160))
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(45.0, 14.0, 45.0)
	m.direction = Vector3(WIND.x, -3.0, WIND.z).normalized()
	m.spread = 12.0
	m.initial_velocity_min = 3.5
	m.initial_velocity_max = 6.5
	m.gravity = Vector3(0.0, -0.6, 0.0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.6
	m.turbulence_noise_scale = 3.0
	m.turbulence_influence_min = 0.05
	m.turbulence_influence_max = 0.15
	m.scale_min = 0.6
	m.scale_max = 1.4
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)], [0.0, 0.1, 0.85, 1.0])
	process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var mat := FxLib.billboard("dust").duplicate() as StandardMaterial3D
	mat.proximity_fade_enabled = false
	mat.albedo_color = Color(1.4, 1.45, 1.5)
	q.material = mat
	draw_pass_1 = q
	_last = camera.global_position


func _process(delta: float) -> void:
	if _camera == null:
		return
	var p := _camera.global_position
	# Lead the box by where the camera will be by the time the flakes fall to its height.
	var vel := (p - _last) / maxf(delta, 0.001)
	_last = p
	global_position = p + Vector3(vel.x, 0.0, vel.z).limit_length(40.0) * 1.2 + Vector3(-WIND.x, 10.0, -WIND.z)
