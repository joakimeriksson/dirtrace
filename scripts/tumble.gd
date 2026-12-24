class_name Tumble
extends Node3D

## A wrecked vehicle on its way to a stop: rides on the husk, strikes sparks and ploughs up dust
## wherever it touches the ground, thumps when it comes down, trails smoke, and when the fuel
## catches it blows up (`blew_up`). Without a fuse it just burns.

signal blew_up(at: Vector3, going: Vector3)

var husk: RigidBody3D
var fuse := -1.0              ## seconds to the bang; below zero it never comes
var dust_color := Color(0.75, 0.55, 0.38)
var fire_seconds := 7.0
var fire_size := 1.0
var watched := false

var _age := 0.0
var _prev := Vector3.ZERO
var _slam_quiet := 0.1
var _sparks: GPUParticles3D
var _dust: GPUParticles3D
var _smoke: GPUParticles3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	global_transform = Transform3D(Basis(), husk.global_position)
	husk.max_contacts_reported = 6
	_prev = husk.linear_velocity
	_sparks = Tumble.sparks(110, 0.75)
	_sparks.emitting = false
	add_child(_sparks)
	_dust = _plough()
	add_child(_dust)
	_smoke = Debris.smoke_trail(1.2 * fire_size)
	add_child(_smoke)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(husk) or husk.freeze:
		queue_free()
		return
	_age += delta
	_slam_quiet -= delta
	global_position = husk.global_position
	var vel := husk.linear_velocity
	var state := PhysicsServer3D.body_get_direct_state(husk.get_rid())
	var touching := state != null and state.get_contact_count() > 0
	# Whatever the pile-up does, wrecks stay near the ground.
	if vel.y > 13.0:
		vel.y = 13.0
		husk.linear_velocity = vel
	var speed := vel.length()
	var knock := (vel - _prev).length()
	_prev = vel
	if touching:
		var at := state.get_contact_local_position(0)
		if at.distance_squared_to(husk.global_position) > 100.0:
			at = husk.global_position
		_sparks.global_position = at + Vector3.UP * 0.1
		_dust.global_position = at + Vector3.UP * 0.2
		var m := _sparks.process_material as ParticleProcessMaterial
		m.direction = (vel * 0.6 + Vector3.UP * 5.0).normalized()
		m.initial_velocity_min = 3.0 + speed * 0.25
		m.initial_velocity_max = 6.0 + speed * 0.75
		if knock > 5.0 and _slam_quiet <= 0.0:
			_slam(at, knock)
	_sparks.emitting = touching and speed > 5.0
	_sparks.amount_ratio = clampf(speed / 22.0, 0.15, 1.0)
	_dust.emitting = touching and speed > 2.5
	_dust.amount_ratio = clampf(speed / 18.0, 0.2, 1.0)
	_smoke.emitting = _age < fire_seconds + 3.0
	if fuse >= 0.0 and (_age >= fuse):
		_blow()


## Comes down hard: a burst of dirt, a bang, the odd bit of trim, and maybe the tank goes.
func _slam(at: Vector3, knock: float) -> void:
	_slam_quiet = 0.22
	var k := clampf(knock / 16.0, 0.3, 1.3)
	var burst := _burst(k)
	add_child(burst)
	burst.top_level = true
	burst.global_position = at + Vector3.UP * 0.2
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
	Sfx.play_at("body_slam", at, randf_range(0.85, 1.1), -4.0 + 5.0 * k, 16.0, clampf(k, 0.2, 1.0), watched)
	var cam := get_viewport().get_camera_3d()
	if cam and cam.has_method("shake"):
		cam.shake(clampf(1.0 - cam.global_position.distance_to(at) / 30.0, 0.0, 1.0) * k)
	if fuse >= 0.0 and _age > fuse * 0.55 and knock > 7.0:
		_blow()


func _blow() -> void:
	fuse = -1.0
	Wreckage.blow_off(husk)
	Debris.of(get_tree()).add_fire(husk, fire_seconds, fire_size)
	blew_up.emit(husk.global_position, husk.linear_velocity)


## Dust in the air is paler and greyer than the same dust caked on a door.
static func airborne(caked: Color) -> Color:
	return caked.lerp(Color(0.72, 0.65, 0.6), 0.55)


## Glowing metal flung off in streaks that bounce once and die.
static func sparks(amount: int, life: float, width := 0.035) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 32.0
	m.initial_velocity_min = 4.0
	m.initial_velocity_max = 14.0
	m.gravity = Vector3(0, -13, 0)
	m.damping_min = 0.3
	m.damping_max = 1.4
	m.scale_min = 0.5
	m.scale_max = 1.2
	m.scale_curve = FxLib.grow_curve(1.0, 0.2)
	m.color_ramp = FxLib.ramp([Color(1, 0.95, 0.8, 1), Color(1, 0.55, 0.15, 1), Color(0.8, 0.12, 0.0, 0.0)], [0.0, 0.45, 1.0])
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.randomness = 0.6
	p.process_material = m
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var q := QuadMesh.new()
	q.size = Vector2(width, width * 16.0)
	q.material = FxLib.billboard("streak")
	p.draw_pass_1 = q
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-40, -15, -40), Vector3(80, 60, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _plough() -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.9
	m.direction = Vector3.UP
	m.spread = 55.0
	m.initial_velocity_min = 1.5
	m.initial_velocity_max = 5.0
	m.gravity = Vector3(0, -0.6, 0)
	m.damping_min = 1.0
	m.damping_max = 2.5
	m.scale_min = 0.8
	m.scale_max = 1.8
	m.scale_curve = FxLib.grow_curve(0.5, 2.8)
	m.angle_max = 360.0
	m.color = dust_color
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)], [0.0, 0.06, 0.45, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.6
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(2.3, "dust")
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-50, -15, -50), Vector3(100, 60, 100))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A fountain of clods where it hits.
func _burst(k: float) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.7
	m.direction = Vector3.UP
	m.spread = 60.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 13.0 * k
	m.gravity = Vector3(0, -14, 0)
	m.scale_min = 0.4
	m.scale_max = 2.2
	m.angle_max = 360.0
	m.color = dust_color.darkened(0.3)
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.0)], [0.7, 1.0])
	var p := GPUParticles3D.new()
	p.amount = int(70 * k) + 10
	p.lifetime = 1.3
	p.one_shot = true
	p.explosiveness = 1.0
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(0.2, "splash")
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 30, 40))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
