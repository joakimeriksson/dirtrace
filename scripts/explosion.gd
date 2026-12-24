extends Node3D

## A fuel tank going up: a flash, a rolling fireball that turns to black smoke (simulated, see
## tools/fx/bake_fire.py), smaller bursts out of its sides, streaks of sparks, burning lumps
## trailing smoke, a pressure wave that bends the picture, dust racing out along the ground and a
## scorched patch left behind. It shoves nearby wreckage and rivals. `size` 1 is a crash, 1.5 a
## blown engine, 0.7 a rollover. Frees itself when done (the wreckage lives on in Debris).

const LIFE := 9.0
const SCORCH_LIFE := 26.0
const BALL := 11.0            ## metres the main fireball's card is tall, at size 1

var size := 1.0
var dust_color := Color(0.75, 0.55, 0.38)

var _cards: Array[Dictionary] = []    ## [{node, wait, age, life, heat}]
var _lumps: Array[Dictionary] = []    ## [{node, vel, age, life, smoke, fire}]
var _light: OmniLight3D
var _age := 0.0
## The fireball carries on the way the vehicle was going, slowing down.
var drift := Vector3.ZERO


## Draws one of everything out of sight, so the first real crash doesn't stop to load it.
static func rehearse(parent: Node, at: Vector3) -> void:
	var e := new()
	e.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(e)
	e.global_position = at
	e.size = 0.3
	e._flash()
	e._fireball()
	e._smoke()
	e._streaks()
	e._throw_lumps()
	e._wave()
	e._dust_ring()
	var fire := Blaze.new()
	fire.seconds = 1.0
	fire.size = 0.3
	e.add_child(fire)
	e._emitter(4, 1.0, FxLib.quad(0.2, "splash"), ParticleProcessMaterial.new())
	VehicleMaterials.role("rust")
	e.get_tree().create_timer(2.0).timeout.connect(e.queue_free)


func burst(at: Vector3, p_size: float) -> void:
	size = p_size
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = at
	_flash()
	_fireball()
	_smoke()
	_streaks()
	_throw_lumps()
	_wave()
	_dust_ring()
	_scorch(at)
	_push(at)
	var cam := get_viewport().get_camera_3d()
	if cam and cam.has_method("shake"):
		var d := cam.global_position.distance_to(at)
		cam.shake(clampf(1.9 - d / 40.0, 0.0, 1.7) * size)
	get_tree().create_timer(LIFE).timeout.connect(queue_free)


func _process(delta: float) -> void:
	_age += delta
	drift *= exp(-2.2 * delta)
	position += drift * delta
	for c in _cards:
		c.wait -= delta
		if c.wait > 0.0 or not is_instance_valid(c.node):
			continue
		c.age += delta
		var x: float = c.age / c.life
		var node: MeshInstance3D = c.node
		if x >= 1.0:
			node.queue_free()
			continue
		node.visible = true
		# Bursts open fast, then rolls on slower and slower.
		node.set_instance_shader_parameter("frame", 1.0 + 62.0 * pow(x, 0.66))
		node.set_instance_shader_parameter("fade", smoothstep(1.0, 0.55, x))
		node.scale = Vector3.ONE * float(c.tall) * (0.72 + 0.4 * sqrt(x))
		node.position.y = float(c.y) + 1.6 * x * size
	if _light:
		# Firelight: a glare, then a flicker that dies with the flames.
		var glow := 26.0 * exp(-_age * 9.0) + 7.0 * smoothstep(1.5, 0.1, _age) * (0.8 + 0.2 * sin(_age * 61.0) * sin(_age * 37.0))
		_light.light_energy = glow * size
		if _age > 1.5:
			_light.queue_free()
			_light = null
	for l in _lumps:
		if not is_instance_valid(l.node):
			continue
		l.age += delta
		if l.age > l.life:
			(l.smoke as GPUParticles3D).emitting = false
			(l.fire as GPUParticles3D).emitting = false
			continue
		l.vel += Vector3.DOWN * 12.0 * delta
		l.node.position += l.vel * delta
		if l.node.position.y < -0.6 and l.vel.y < 0.0:
			l.vel = Vector3(l.vel.x * 0.4, absf(l.vel.y) * 0.25, l.vel.z * 0.4)
			l.node.position.y = -0.6


func _flash() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.light_energy = 26.0 * size
	_light.omni_range = 38.0 * size
	_light.position = Vector3.UP * 2.5
	_light.shadow_enabled = true
	add_child(_light)
	var core := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 7.0 * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = FxLib.puff_texture()
	m.albedo_color = Color(1.6, 1.0, 0.5, 0.5)
	q.material = m
	core.mesh = q
	core.position = Vector3.UP * 1.5
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.14)
	tw.tween_callback(core.queue_free)


func _fireball() -> void:
	_card(Vector3(0, -0.9, 0) * size, BALL * size, 0.0, 3.6, 0.95)
	var turn := randf() * TAU
	for i in 4:
		var a := turn + i * TAU / 4.0 + randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0.0, sin(a)) * randf_range(1.2, 2.6)
		_card((out + Vector3.UP * randf_range(-0.6, 1.0)) * size, BALL * size * randf_range(0.42, 0.68), randf_range(0.0, 0.16) + 0.05 * i, randf_range(2.0, 3.0), 0.9)


func _card(at: Vector3, tall: float, wait: float, life: float, heat: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = FxLib.sheet_quad("blast")
	mi.position = at
	mi.scale = Vector3.ONE * tall
	mi.visible = false
	mi.extra_cull_margin = tall
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("mirror", 1.0 if randf() < 0.5 else -1.0)
	mi.set_instance_shader_parameter("heat", heat)
	mi.set_instance_shader_parameter("thick", 2.6)
	add_child(mi)
	_cards.append({"node": mi, "wait": wait, "age": 0.0, "life": life, "tall": tall, "y": at.y})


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


## What hangs in the air afterwards and drifts off on the wind.
func _smoke() -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 2.0 * size
	m.direction = Vector3.UP
	m.spread = 28.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 8.5 * size
	m.gravity = Vector3(1.0, 1.6, 0.3)
	m.damping_min = 1.0
	m.damping_max = 2.0
	m.scale_min = 0.9
	m.scale_max = 1.8
	m.scale_curve = FxLib.grow_curve(0.5, 3.4)
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(0.05, 0.045, 0.04, 0.0), Color(0.06, 0.05, 0.045, 0.8), Color(0.15, 0.135, 0.12, 0.5), Color(0.3, 0.27, 0.24, 0.0)], [0.0, 0.16, 0.5, 1.0])
	_emitter(int(30 * size), 6.5, FxLib.quad(4.0 * size, "dust"), m, 0.35)


func _streaks() -> void:
	var p := Tumble.sparks(int(130 * size), 1.5, 0.05)
	var m := p.process_material as ParticleProcessMaterial
	m.spread = 95.0
	m.initial_velocity_min = 9.0
	m.initial_velocity_max = 34.0 * size
	p.one_shot = true
	p.explosiveness = 0.97
	p.position = Vector3.UP * 0.8
	add_child(p)
	p.emitting = true


## Burning lumps of it, arcing out with a tail of fire and smoke.
func _throw_lumps() -> void:
	var turn := randf() * TAU
	for i in int(5 * size) + 1:
		var a := turn + i * 2.4
		var node := Node3D.new()
		node.position = Vector3.UP * 0.8
		add_child(node)
		var smoke := Debris.smoke_trail(0.62, 44, 1.7)
		var fire := Debris.ember_trail(0.5)
		node.add_child(smoke)
		node.add_child(fire)
		var out := randf_range(6.0, 15.0)
		_lumps.append({"node": node, "vel": Vector3(cos(a) * out, randf_range(8.0, 17.0), sin(a) * out) * sqrt(size), "age": 0.0, "life": randf_range(1.2, 2.2), "smoke": smoke, "fire": fire})


func _wave() -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/blast_wave.gdshader")
	q.material = m
	mi.mesh = q
	mi.position = Vector3.UP * 1.0
	mi.scale = Vector3.ONE * 34.0 * size
	mi.extra_cull_margin = 20.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(x: float): mi.set_instance_shader_parameter("life", x), 0.0, 1.0, 0.42)
	tw.tween_callback(mi.queue_free)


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
	m.radial_velocity_max = 22.0 * size
	m.damping_min = 7.0
	m.damping_max = 10.0
	m.gravity = Vector3(0, 0.4, 0)
	m.scale_curve = FxLib.grow_curve(0.8, 3.0)
	m.angle_max = 360.0
	m.color = dust_color
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)], [0.0, 0.1, 1.0])
	var p := _emitter(int(48 * size), 3.0, FxLib.quad(3.0 * size, "dust"), m, 1.0)
	p.position = Vector3.UP * 0.4


## Burnt ground, left behind when the rest has blown away.
func _scorch(at: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 5.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var d := Decal.new()
	d.texture_albedo = FxLib.scorch_texture()
	var wide := randf_range(8.5, 11.0) * size
	d.size = Vector3(wide, 3.0, wide)
	d.cull_mask = 1
	d.upper_fade = 0.6
	d.lower_fade = 0.6
	d.distance_fade_enabled = true
	d.distance_fade_begin = 140.0
	d.distance_fade_length = 40.0
	get_parent().add_child(d)
	var n: Vector3 = hit.normal
	var x := n.cross(Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)).normalized()
	d.global_transform = Transform3D(Basis(x, n, x.cross(n)), hit.position)
	var tw := d.create_tween()
	tw.tween_interval(SCORCH_LIFE)
	tw.tween_property(d, "modulate:a", 0.0, 4.0)
	tw.tween_callback(d.queue_free)


## Shove what's close: loose wreckage flies, rivals get rocked.
func _push(at: Vector3) -> void:
	var radius := 14.0 * size
	for n in get_tree().get_nodes_in_group("debris") + get_tree().get_nodes_in_group("vehicles"):
		var b := n as RigidBody3D
		if b == null or b.freeze:
			continue
		var d := b.global_position - at
		var dist := d.length()
		if dist > radius or dist < 0.3:
			continue
		var falloff := 1.0 - dist / radius
		var dv := (d / dist + Vector3.UP * 0.6).normalized() * falloff * (5.0 if b is Vehicle else 12.0) * size
		b.apply_central_impulse(dv * b.mass)
		if b is Vehicle:
			(b as Vehicle).rattle(b.global_basis.inverse() * -d / dist, falloff * 0.6)
		else:
			b.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * b.mass * falloff * 2.0)
