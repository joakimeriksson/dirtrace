extends Node3D

## The bang when a vehicle wrecks: a white flash, a fireball rolling up into black smoke, a
## shockwave ring and a ground-hugging ring of dust, embers raining down, and a push that
## shoves nearby wreckage and rivals. `size` 1 is a crash, 1.6 a blown engine, 0.6 a rollover.
## Frees itself when done (the wreckage lives on in Debris).

const LIFE := 9.0

var size := 1.0


func burst(at: Vector3, p_size: float) -> void:
	size = p_size
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = at
	_flash()
	_fireball()
	_smoke()
	_embers()
	_shockwave()
	_dust_ring()
	_push(at)
	var cam := get_viewport().get_camera_3d()
	if cam and cam.has_method("shake"):
		var d := cam.global_position.distance_to(at)
		cam.shake(clampf(1.4 - d / 45.0, 0.0, 1.4) * size)
	get_tree().create_timer(LIFE).timeout.connect(queue_free)


func _flash() -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 18.0 * size
	light.omni_range = 34.0 * size
	light.position = Vector3.UP * 2.0
	light.shadow_enabled = true
	add_child(light)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 4.0 * size, 0.15)
	tw.tween_property(light, "light_energy", 0.0, 1.2)
	# The white-hot core, one frame of glare.
	var core := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 4.5 * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = FxLib.puff_texture()
	m.albedo_color = Color(2.2, 1.8, 1.3, 0.7)
	q.material = m
	core.mesh = q
	core.position = Vector3.UP * 1.5
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	var tw2 := create_tween()
	tw2.tween_property(m, "albedo_color:a", 0.0, 0.12)
	tw2.tween_callback(core.queue_free)


func _emitter(amount: int, life: float, mesh: Mesh, mat: ParticleProcessMaterial, explosiveness := 0.92) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = explosiveness
	p.process_material = mat
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 70, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	return p


func _fireball() -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 1.4 * size
	m.direction = Vector3.UP
	m.spread = 75.0
	m.initial_velocity_min = 3.0 * size
	m.initial_velocity_max = 10.0 * size
	m.gravity = Vector3(0, 4.0, 0)
	m.damping_min = 4.0
	m.damping_max = 7.0
	m.scale_min = 1.0
	m.scale_max = 2.2
	m.scale_curve = FxLib.grow_curve(0.5, 2.0)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(1, 0.95, 0.75, 1), Color(1, 0.6, 0.18, 0.95), Color(0.6, 0.15, 0.03, 0.6), Color(0.08, 0.04, 0.03, 0.0)], [0.0, 0.2, 0.55, 1.0])
	_emitter(int(56 * size), 1.3, FxLib.quad(3.4 * size, "fire"), m)


func _smoke() -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 1.8 * size
	m.direction = Vector3.UP
	m.spread = 30.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 8.0 * size
	m.gravity = Vector3(0.8, 1.8, 0.2)
	m.damping_min = 1.0
	m.damping_max = 2.0
	m.scale_min = 1.0
	m.scale_max = 1.8
	m.scale_curve = FxLib.grow_curve(0.5, 3.2)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(0.06, 0.05, 0.04, 0.0), Color(0.07, 0.06, 0.05, 0.9), Color(0.16, 0.14, 0.12, 0.6), Color(0.3, 0.27, 0.24, 0.0)], [0.0, 0.12, 0.5, 1.0])
	_emitter(int(48 * size), 6.0, FxLib.quad(4.5 * size, "dust"), m, 0.55)


func _embers() -> void:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 100.0
	m.initial_velocity_min = 8.0
	m.initial_velocity_max = 24.0 * size
	m.gravity = Vector3(0, -9, 0)
	m.damping_min = 0.4
	m.damping_max = 1.0
	m.scale_min = 0.4
	m.scale_max = 1.0
	m.color_ramp = FxLib.ramp([Color(1, 0.9, 0.5, 1), Color(1, 0.45, 0.1, 0.8), Color(0.6, 0.1, 0.0, 0.0)], [0.0, 0.5, 1.0])
	_emitter(int(90 * size), 2.2, FxLib.quad(0.22, "spark"), m)


## A thin bright ring racing out across the ground.
func _shockwave() -> void:
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.96
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 6
	ring.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.8, 0.55, 0.3)
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3.UP * 0.6
	ring.scale = Vector3(1.0, 0.4, 1.0)
	add_child(ring)
	var tw := create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(16.0, 1.0, 16.0) * size, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(ring.queue_free)


## Dust thrown out low along the ground by the blast.
func _dust_ring() -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_radius = 1.5
	m.emission_ring_inner_radius = 1.0
	m.emission_ring_height = 0.3
	m.direction = Vector3.UP
	m.spread = 10.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 2.0
	m.radial_velocity_min = 12.0 * size
	m.radial_velocity_max = 20.0 * size
	m.damping_min = 7.0
	m.damping_max = 10.0
	m.gravity = Vector3(0, 0.4, 0)
	m.scale_curve = FxLib.grow_curve(0.8, 3.0)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color = Color(0.75, 0.55, 0.38)
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)], [0.0, 0.1, 1.0])
	var p := _emitter(int(44 * size), 3.0, FxLib.quad(3.0 * size, "dust"), m, 1.0)
	p.position = Vector3.UP * 0.4


## Shove what's close: loose wreckage flies, rivals get rocked.
func _push(at: Vector3) -> void:
	var radius := 14.0 * size
	for n in get_tree().get_nodes_in_group("debris") + get_tree().get_nodes_in_group("vehicles"):
		var b := n as RigidBody3D
		if b == null or b.freeze:
			continue
		var d := b.global_position - at
		var dist := d.length()
		if dist > radius or dist < 0.01:
			continue
		var falloff := 1.0 - dist / radius
		var dv := (d / dist + Vector3.UP * 0.6).normalized() * falloff * (5.0 if b is Vehicle else 12.0) * size
		b.apply_central_impulse(dv * b.mass)
		if not b is Vehicle:
			b.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * b.mass * falloff * 2.0)
