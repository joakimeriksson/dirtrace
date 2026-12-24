class_name Debris
extends Node3D

## Keeps the wreckage of crashes: wheels, panels, riders and burnt-out husks, as rigid bodies.
## Pieces clatter when they hit something (rate-limited), burn for a while, and after their
## time is up sink into the ground and go. There is a cap on how many lie around at once;
## past it the oldest go first.

const MAX_PIECES := 110
const SOUNDS := {"wheel": "wheel_bounce", "part": "debris_hit", "rider": "body_thud", "husk": "body_slam", "shard": "debris_hit"}

var _pieces: Array = []      ## [{body, age, life, kind, quiet, sinking}]
var _sound_budget := 4.0


## The scene's debris holder, made on first use.
static func of(tree: SceneTree) -> Debris:
	var root := tree.current_scene
	var d := root.get_node_or_null("Debris") as Debris
	if d == null:
		d = Debris.new()
		d.name = "Debris"
		root.add_child(d)
	return d


## Take ownership of a piece: it goes into the scene at `xform`.
func add(body: RigidBody3D, xform: Transform3D, kind: String, life: float) -> void:
	add_child(body)
	body.global_transform = xform
	body.reset_physics_interpolation()
	body.add_to_group("debris")
	body.contact_monitor = true
	body.max_contacts_reported = 2
	var piece := {"body": body, "age": 0.0, "life": life, "kind": kind, "quiet": 0.3, "sinking": false}
	body.body_entered.connect(_on_piece_hit.bind(piece))
	_pieces.append(piece)
	if _pieces.size() > MAX_PIECES:
		for p in _pieces:
			if not p.sinking:
				p.life = 0.0
				break


## Flames and smoke on a piece for `seconds` (a burning husk, a fuel drum).
func add_fire(body: Node3D, seconds: float, size := 1.0) -> void:
	var fire := Blaze.new()
	fire.seconds = seconds
	fire.size = size
	body.add_child(fire)


func _physics_process(delta: float) -> void:
	_sound_budget = minf(_sound_budget + delta * 8.0, 4.0)
	for i in range(_pieces.size() - 1, -1, -1):
		var p: Dictionary = _pieces[i]
		if not is_instance_valid(p.body):
			_pieces.remove_at(i)
			continue
		p.age += delta
		p.quiet -= delta
		if p.age > p.life and not p.sinking:
			_sink(p)


## Into the ground and gone: pinned in place, then lowered out of sight.
func _sink(p: Dictionary) -> void:
	p.sinking = true
	var body: RigidBody3D = p.body
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(body, "global_position", body.global_position + Vector3.DOWN * 2.0, 3.0)
	tw.tween_callback(body.queue_free)


func _on_piece_hit(_other: Node, p: Dictionary) -> void:
	if p.quiet > 0.0 or _sound_budget < 1.0 or not is_instance_valid(p.body):
		return
	var body: RigidBody3D = p.body
	var speed := body.linear_velocity.length()
	if speed < 4.0:
		return
	p.quiet = 0.45
	_sound_budget -= 1.0
	var power := clampf(speed / 16.0, 0.15, 1.0)
	Sfx.play_at(SOUNDS.get(p.kind, "debris_hit"), body.global_position, randf_range(0.9, 1.15), -2.0 + power * 4.0, 10.0, power)


## Bits of flame shed by a burning lump as it flies.
static func ember_trail(size: float) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.15 * size
	m.direction = Vector3.UP
	m.spread = 60.0
	m.initial_velocity_max = 1.5
	m.gravity = Vector3(0, 2.0, 0)
	m.scale_min = 0.7
	m.scale_max = 1.4
	m.scale_curve = FxLib.grow_curve(1.0, 0.25)
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(0.7, 0.5, 0.3, 0.9), Color(0.7, 0.32, 0.1, 0.7), Color(0.12, 0.03, 0.01, 0.0)], [0.0, 0.4, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 26
	p.lifetime = 0.42
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(1.5 * size, "fire")
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Black smoke pouring off something that may be moving.
static func smoke_trail(size: float, amount := 46, life := 4.2) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.4 * size
	m.direction = Vector3.UP
	m.spread = 18.0
	m.initial_velocity_min = 1.2
	m.initial_velocity_max = 3.0
	m.gravity = Vector3(0.9, 1.2, 0.3)
	m.damping_min = 0.4
	m.damping_max = 0.9
	m.scale_min = 0.8
	m.scale_max = 1.4
	m.scale_curve = FxLib.grow_curve(0.8, 3.6)
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(0.05, 0.045, 0.04, 0.0), Color(0.06, 0.05, 0.045, 0.75), Color(0.2, 0.18, 0.16, 0.0)], [0.0, 0.12, 1.0])
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(1.7 * size, "dust")
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 90, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A small steady fire of soft tongues: torches, braziers, the ibex.
static func _fire_emitter(size: float) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.7 * size
	m.direction = Vector3.UP
	m.spread = 20.0
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 3.0
	m.gravity = Vector3(0, 3.0, 0)
	m.scale_min = 0.7
	m.scale_max = 1.3
	m.scale_curve = FxLib.grow_curve(1.0, 0.3)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.color_ramp = FxLib.ramp([Color(1, 0.9, 0.5, 0.9), Color(1, 0.45, 0.1, 0.7), Color(0.3, 0.08, 0.02, 0.0)], [0.0, 0.4, 1.0])
	var p := GPUParticles3D.new()
	p.amount = 36
	p.lifetime = 0.8
	p.process_material = m
	p.draw_pass_1 = FxLib.quad(1.4 * size, "fire")
	p.local_coords = false
	p.position = Vector3.UP * 0.6
	p.visibility_aabb = AABB(Vector3(-10, -5, -10), Vector3(20, 20, 20))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
