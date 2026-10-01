extends Node3D

## A wreck: fireball, black smoke, a shower of sparks and a few chunks of metal flung out,
## with a flash of light. Frees itself when done.

const LIFE := 7.0


func burst(vehicle: Vehicle, big: bool) -> void:
	var scale_k := 1.6 if big else 1.0
	_fireball(scale_k)
	_smoke(scale_k)
	_sparks(scale_k)
	_debris(vehicle, 6 if big else 4)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 14.0 * scale_k
	light.omni_range = 30.0 * scale_k
	light.position = Vector3.UP * 1.5
	add_child(light)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.9)
	get_tree().create_timer(LIFE).timeout.connect(queue_free)


func _emitter(amount: int, life: float, mesh: Mesh, mat: ParticleProcessMaterial) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.process_material = mat
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 60, 60))
	add_child(p)
	p.emitting = true
	return p


func _fireball(k: float) -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 1.2 * k
	m.direction = Vector3.UP
	m.spread = 80.0
	m.initial_velocity_min = 3.0 * k
	m.initial_velocity_max = 9.0 * k
	m.gravity = Vector3(0, 2.0, 0)
	m.damping_min = 4.0
	m.damping_max = 6.0
	m.scale_min = 1.0
	m.scale_max = 2.0
	m.scale_curve = FxLib.grow_curve(0.6, 1.8)
	m.color_ramp = FxLib.ramp([Color(1, 0.95, 0.7, 1), Color(1, 0.55, 0.15, 0.9), Color(0.5, 0.12, 0.03, 0.5), Color(0.1, 0.05, 0.03, 0.0)], [0.0, 0.25, 0.6, 1.0])
	_emitter(int(40 * k), 1.1, FxLib.quad(3.2 * k, "fire"), m)


func _smoke(k: float) -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 1.5 * k
	m.direction = Vector3.UP
	m.spread = 35.0
	m.initial_velocity_min = 2.0
	m.initial_velocity_max = 6.0 * k
	m.gravity = Vector3(0.6, 1.5, 0)
	m.damping_min = 1.0
	m.damping_max = 2.0
	m.scale_min = 1.0
	m.scale_max = 1.6
	m.scale_curve = FxLib.grow_curve(0.5, 2.6)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(0.08, 0.07, 0.06, 0.0), Color(0.1, 0.09, 0.08, 0.85), Color(0.25, 0.22, 0.2, 0.0)], [0.0, 0.15, 1.0])
	var p := _emitter(int(36 * k), 4.5, FxLib.quad(4.0 * k, "dust"), m)
	p.explosiveness = 0.6


func _sparks(k: float) -> void:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 110.0
	m.initial_velocity_min = 8.0
	m.initial_velocity_max = 22.0
	m.gravity = Vector3(0, -14, 0)
	m.scale_min = 0.5
	m.scale_max = 1.0
	m.color_ramp = FxLib.ramp([Color(1, 0.9, 0.5, 1), Color(1, 0.4, 0.1, 0.0)], [0.0, 1.0])
	_emitter(int(60 * k), 1.4, FxLib.quad(0.25, "spark"), m)


func _debris(vehicle: Vehicle, count: int) -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = vehicle.paint.darkened(0.4)
	metal.metallic = 0.6
	metal.roughness = 0.7
	for i in count:
		var b := RigidBody3D.new()
		b.collision_layer = 0
		b.collision_mask = 1
		b.mass = 20.0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(randf_range(0.3, 0.9), randf_range(0.08, 0.3), randf_range(0.3, 1.1))
		cs.shape = box
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		mi.mesh = bm
		mi.material_override = metal
		b.add_child(mi)
		add_child(b)
		b.global_position = vehicle.global_position + Vector3(randf_range(-1, 1), 1.0, randf_range(-1, 1))
		b.linear_velocity = vehicle.linear_velocity * 0.5 + Vector3(randf_range(-7, 7), randf_range(6, 14), randf_range(-7, 7))
		b.angular_velocity = Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10))
