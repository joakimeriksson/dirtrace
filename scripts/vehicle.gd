class_name Vehicle
extends RigidBody3D

## A wheeled racer: a rigid body on raycast suspension, one ray per wheel. Each wheel pushes
## the body up with a spring and damper and grips the ground with a friction circle: drive,
## brake and cornering forces share what the surface can give, and anything beyond that
## spins or slides the wheel. Bikes are the same with two wheels and a lean controller.
##
## Driven through `throttle_in`, `brake_in`, `steer_in` (+1 right), `handbrake_in`,
## `boost_in` and `lean_in` (+1 nose down) by a PlayerDriver or AIDriver child.

signal wrecked(reason: String)
signal respawned
signal landed(impact: float)
signal hit(strength: float)
signal overheat_warning

## SNOW is packed and rutted (the racing line on a snow track), POWDER is the deep stuff off
## it, ICE is frozen water: almost no grip, no drag.
enum Surface { DIRT, GRAVEL, SAND, MUD, ROCK, WATER, SNOW, POWDER, ICE }
const SURFACE_NAMES := ["dirt", "gravel", "sand", "mud", "rock", "water", "snow", "powder", "ice"]
const SURFACE_GRIP := [1.0, 0.86, 0.78, 0.66, 1.08, 0.6, 0.8, 0.68, 0.42]
## Rolling drag per surface, as a fraction of the wheel's speed per second.
const SURFACE_DRAG := [0.0, 0.03, 0.10, 0.22, 0.0, 0.35, 0.02, 0.16, 0.0]

const BOOST_TIME := 4.0        ## seconds of boost from cold to bang
const COOL_RATE := 0.16        ## heat lost per second off the boost
const WET_COOL_RATE := 0.6     ## ...when the engine is splashed through mud or water
const RESPAWN_DELAY := 3.0
const RAY_HEADROOM := 0.8
const GHOST_LAYER := 16
const REMOTE_LAYER := 32       ## vehicles that other machines drive: they bump into ours, not each other

@export var def: Dictionary = VehicleDefs.BUGGY
var is_player := false
## A human is steering (set by PlayerDriver): the class's rider aids apply.
var assisted := false
## Another machine is really driving this one (see RemoteDriver): it says when it wrecks and
## where it comes back.
var remote := false
var places := 0                ## times it was put somewhere: respawns and resets
var wreck_reason := ""
var racer_name := "Racer"
var paint := Color.WHITE

# Driver inputs.
var throttle_in := 0.0
var brake_in := 0.0
var steer_in := 0.0
var handbrake_in := false
var boost_in := false
var lean_in := 0.0
var controls_locked := true    ## held on the grid until the countdown ends

# State, read by the camera, HUD, audio and effects.
var speed := 0.0               ## forward speed, m/s, negative reversing
var max_speed := 45.0
var rpm := 0.0                 ## 0..1 between idle and redline
var gear := 1
var grounded := false
var wheels_on_ground := 0
var airtime := 0.0
var heat := 0.0                ## boost heat 0..1, 1 = engine blows
var boosting := false
var damage := 0.0              ## 0..1, cosmetic and sound
var is_wrecked := false
var surface := Surface.DIRT    ## under most of the wheels
var slip := 0.0                ## 0..1 across the wheels: wheelspin plus sliding
var dirt := 0.0                ## 0..1 dust and mud caked on the body
var mud := 0.0                 ## 0..1 of that which is wet mud
## What this track's dust looks like caked on (Color), and whether it is snow.
var dust_color := Color(0.58, 0.47, 0.35)
var snow_caked := false
var frame_hint := 0            ## nearest track frame, kept by the race
## What the last hit was against: "vehicle", "rock", "metal", "rubber", "wood" or "ground". Scenery
## bodies say which with a "sound" meta; anything else counts as ground.
var hit_kind := "ground"
var progress := 0.0            ## laps done + fraction, kept by the race
var wheels: Array = []         ## per-wheel state, see _make_wheel

## func(world_pos: Vector3) -> int, a Surface. Set by the race; dirt everywhere without it.
var surface_query: Callable
## func(vehicle) -> Transform3D, where to put a wrecked vehicle back. Set by the race.
var respawn_query: Callable
## func(vehicle) -> Transform3D, where a manual reset puts it: on the road where it is now.
var reset_query: Callable
## The class's own grip and rolling drag per surface, times the usual (a mud plugger's tyres
## bite in mud, a rally car's slick-ish ones don't).
var _surface_grip: Array = []
var _wheelbase := 2.5
var _surface_drag: Array = []
var _anchor := Vector3.INF   ## where it's parked (see _hold_still), INF when rolling
var _ghost := 0.0
var _tyre_drag := 0.0
var _last_air := 0.0   ## how long the last flight was; counts down once landed
var _reset_quiet := 0.0

var _visual: Node3D
## Bolt-on pieces of the model that can come off (`part_*` nodes), and the bike's rider.
var parts: Array[Node3D] = []
var rider: Node3D
## What's left of the vehicle after a wreck, burning where it stopped. The crash camera
## watches it.
var husk: RigidBody3D
var _hidden: Array[Node3D] = []
## How it was moving just before the last hard hit.
var impact_velocity := Vector3.ZERO
## How crushed each side is, 0..1 (the models' dent_* shapes, see add_dents in common.py).
var dents := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0, "roof": 0.0}
var _bendable: Array[MeshInstance3D] = []
var _loose: LooseParts
var _layers := Vector2i(2, 1 | 2)
var _visual_base := Transform3D.IDENTITY
var _lean := 0.0   ## bikes: visual lean angle, + to the right
var _yaw_rate := 0.0
# The body on its springs, for the eye only: roll, pitch and heave, each [value, velocity].
var _sway_roll := Vector2.ZERO
var _sway_pitch := Vector2.ZERO
var _sway_heave := Vector2.ZERO
var _sway_vel := Vector3.ZERO
var _sway_accel := Vector3.ZERO
var _steer := 0.0
var _prev_vel := Vector3.ZERO
var _flip_time := 0.0
var _wreck_time := 0.0
var _hit_quiet := 0.0
var _boost_quiet := 0.0
var _warned := false
var _static_comp := 0.0
var _gravity := 14.0
var _dirt_meshes: Array[GeometryInstance3D] = []
var _light: ShaderMaterial        ## the whole vehicle's, in a browser


func _ready() -> void:
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity", 14.0)
	_surface_grip = _per_surface(def.get("surface_grip", []))
	var front := INF
	var rear := -INF
	for spec in def.wheels:
		front = minf(front, spec.pos.z)
		rear = maxf(rear, spec.pos.z)
	_wheelbase = maxf(rear - front, 0.5)
	_surface_drag = _per_surface(def.get("surface_drag", []))
	mass = def.mass
	max_speed = def.top_speed
	can_sleep = false
	set_remote(remote)
	add_to_group("vehicles")
	contact_monitor = true
	max_contacts_reported = 4
	# Our own drag below; the project's default damping would cap top speed far too early.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.6
	var mat := PhysicsMaterial.new()
	mat.friction = 0.35
	mat.bounce = 0.05
	physics_material_override = mat
	continuous_cd = true
	_static_comp = mass * _gravity / (def.wheels.size() * def.spring)
	_build_visual()
	if def.has("inertia_box"):
		var ib: Vector3 = def.inertia_box
		inertia = Vector3(ib.y * ib.y + ib.z * ib.z, ib.x * ib.x + ib.z * ib.z, ib.x * ib.x + ib.y * ib.y) * mass / 12.0
	_bike = BikeRig.attach(self)
	RiderRig.attach(self)
	_loose = LooseParts.new(self)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, _mount_height() + def.com_y, 0.0)
	body_entered.connect(_on_body_entered)


## Model if there is one, else a grey-box; then the wheels and the chassis collider from it.
func _build_visual() -> void:
	var path: String = def.get("model", "")
	if Lite.on and ResourceLoader.exists(Lite.model(path)):
		path = Lite.model(path)
	if path != "" and ResourceLoader.exists(path):
		_visual = (load(path) as PackedScene).instantiate()
		VehicleMaterials.apply(_visual, paint)
		_light = _visual.get_meta("light", null)
		if _light:
			_light.set_shader_parameter("dust_color", dust_color)
	else:
		_visual = _greybox()
	_visual.name = "Visual"
	add_child(_visual)
	for spec in def.wheels:
		var node := _visual.find_child(spec.name, true, false) as Node3D
		var center: Vector3
		var side := Vector3(spec.get("x", 0.0), 0.0, 0.0)
		if node:
			center = _visual.transform * _local_to_visual(node, Vector3.ZERO) + side
		else:
			center = spec.pos + side - Vector3.UP * (def.rest - _static_comp)
		wheels.append(_make_wheel(spec, node, center))
	for i in wheels.size():
		wheels[i].twin = i
		for j in wheels.size():
			if j != i and wheels[j].node and wheels[j].node == wheels[i].node:
				wheels[i].twin = j   # a bike's wheel stands on two contacts
	_visual_base = _visual.transform
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var body_aabb := _body_aabb()
	if body_aabb.size != Vector3.ZERO:
		# Shrunk a little: spikes and mirrors shouldn't snag. The bottom stays above the hubs:
		# the wheels do the ground contact, a dragging belly pan would be a hidden brake.
		var lowest := 1e9
		for w in wheels:
			lowest = minf(lowest, w.mount.y - def.rest + _static_comp)
		var bottom := maxf(body_aabb.position.y, lowest + 0.05)
		var top := body_aabb.end.y - body_aabb.size.y * 0.1
		box.size = Vector3(body_aabb.size.x * 0.88, maxf(top - bottom, 0.3), body_aabb.size.z * 0.92)
		shape.position = Vector3(body_aabb.get_center().x, (top + bottom) * 0.5, body_aabb.get_center().z)
	else:
		box.size = def.box
		shape.position = Vector3(0.0, def.box_y, 0.0)
	shape.shape = box
	add_child(shape)
	_collect_dirt_meshes(_visual)
	for n in _visual.find_children("part_*", "Node3D", true, false):
		parts.append(n)
	rider = _visual.find_child("rider", true, false) as Node3D
	for mi in _visual.find_children("*", "MeshInstance3D", true, false):
		if mi.get_blend_shape_count() > 0:
			_bendable.append(mi)


func _local_to_visual(node: Node3D, p: Vector3) -> Vector3:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n and n != _visual:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t * p


## Bounds of everything in the model that isn't a wheel, in the body's frame.
func _body_aabb() -> AABB:
	var out := AABB()
	var first := true
	for mi in _visual.find_children("*", "MeshInstance3D", true, false):
		var skip := false
		var n: Node = mi
		while n and n != _visual:
			if String(n.name).begins_with("wheel") or String(n.name).begins_with("rider") or String(n.name).begins_with("fx_"):
				skip = true
			n = n.get_parent()
		if skip:
			continue
		var m := mi as MeshInstance3D
		if m.mesh == null or m.mesh.get_aabb().size == Vector3.ZERO:
			continue
		var t := _visual.transform * _xform_to_visual(m)
		var box := t * m.mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


func _xform_to_visual(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n and n != _visual:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _make_wheel(spec: Dictionary, node: Node3D, center: Vector3) -> Dictionary:
	var radius: float = def.wheel_radius
	var width := radius * 0.62
	if node:
		var mi := node if node is MeshInstance3D else node.find_child("*", true, false) as MeshInstance3D
		if mi is MeshInstance3D and (mi as MeshInstance3D).mesh:
			var aabb := (mi as MeshInstance3D).mesh.get_aabb()
			var size := aabb.size
			if maxf(size.y, size.z) > 0.1:
				radius = maxf(size.y, size.z) * 0.5 * node.scale.y
				# The tread, without the shoulders. The narrower side: a sprocket or hub may stick out.
				width = 2.0 * minf(-aabb.position.x, aabb.end.x) * 0.85
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return {
		"name": spec.name,
		"x": float(spec.get("x", 0.0)),
		"node": node,
		"base": node.transform if node else Transform3D.IDENTITY,
		"mount": center + Vector3.UP * (def.rest - _static_comp),
		"radius": radius,
		"width": clampf(width, 0.1, radius * 1.1),
		"steer": spec.steer,
		"drive": spec.drive,
		"query": q,
		"contact": false,
		"point": Vector3.ZERO,
		"normal": Vector3.UP,
		"length": def.rest - _static_comp,   # sitting at ride height until the first ray says otherwise
		"comp": 0.0,
		"load": 0.0,
		"slip": 0.0,
		"surface": Surface.DIRT,
		"spin": 0.0,
		"spin_speed": 0.0,
	}


func _mount_height() -> float:
	var y := 0.0
	for w in wheels:
		y += w.mount.y
	return y / maxf(wheels.size(), 1)


func _physics_process(delta: float) -> void:
	var b := global_transform.basis
	var up := b.y
	var fwd := -b.z
	var vel := linear_velocity
	speed = vel.dot(fwd)
	_check_crash(vel, delta)
	_prev_vel = vel
	_tick_ghost(delta)
	if _tyre_drag > 0.0:
		_tyre_drag -= delta
		linear_velocity *= exp(-1.6 * delta)
	if is_wrecked:
		_wreck_time -= delta
		if _wreck_time <= 0.0 and not remote:
			respawn()
		return

	var throttle := 0.0 if controls_locked else throttle_in
	var brake := 1.0 if controls_locked else brake_in
	var steer := 0.0 if controls_locked else steer_in
	var speed_ratio := clampf(absf(speed) / def.top_speed, 0.0, 1.0)
	var steer_limit := lerpf(def.steer_max, def.steer_fast, sqrt(speed_ratio))
	# Rider aids, for a human at the controls (AI drivers steer precisely and were tuned without).
	if def.has("steer_assist") and assisted:
		# Full input asks for the tightest turn the tyres can hold at this speed, not more:
		# beyond that a short machine just scrubs speed and swings about.
		var hold: float = atan(def.steer_assist * def.grip * _gravity * _wheelbase / maxf(speed * speed, 1.0))
		steer_limit = minf(steer_limit, hold)
	# From centre to full lock in `steer_time` seconds, whatever the lock is at this speed.
	var rate: float = steer_limit / def.steer_time if def.has("steer_time") and assisted else 3.0
	_steer = move_toward(_steer, steer * steer_limit, delta * rate)

	_update_boost(delta, throttle)
	var top: float = def.top_speed * (1.22 if boosting else 1.0)
	max_speed = def.top_speed
	var reversing := brake > 0.1 and speed < 2.0 and throttle < 0.1 and not controls_locked
	var drive := 0.0
	if reversing:
		drive = -brake * def.drive_force * 0.45 * clampf(1.0 - absf(speed) / 12.0, 0.0, 1.0)
		brake = 0.0
	elif throttle > 0.0:
		var over := clampf(maxf(speed, 0.0) / top, 0.0, 1.0)
		drive = throttle * def.drive_force * (1.0 - over * over)
		if boosting:
			drive += def.drive_force * 0.7 * (1.0 - over)
	_update_engine(throttle, drive, delta)
	_suspension(delta, drive, brake, handbrake_in and not controls_locked)
	if not remote:
		_hold_still(delta, throttle, reversing)

	apply_central_force(-linear_velocity * linear_velocity.length() * mass * 0.0003)
	if grounded:
		# A touch of downforce keeps fast vehicles planted over crests.
		apply_central_force(-up * mass * 0.0035 * speed * speed)
	else:
		_air_control(delta, b, steer)
	if def.get("bike", false):
		_bike_balance(delta, b, steer)
	else:
		_self_right(delta, b)
	_stability(delta, b, steer)
	_track_flip(delta, up)
	_accumulate_dirt(delta, speed_ratio)
	_update_wheel_visuals(delta)
	_loose.step(delta)


## The four (or two) struts: spring, damper, and the tyre's friction circle.
func _suspension(delta: float, drive: float, brake: float, handbrake: bool) -> void:
	var b := global_transform.basis
	var up := b.y
	var fwd := -b.z
	var space := get_world_3d().direct_space_state
	var n_wheels := wheels.size()
	var n_driven := 0
	for w in wheels:
		if w.drive:
			n_driven += 1
	var m_share := mass / n_wheels
	var was_grounded := grounded
	wheels_on_ground = 0
	var slip_sum := 0.0
	var surf_count := []
	surf_count.resize(Surface.size())
	surf_count.fill(0)
	for w in wheels:
		var mount: Vector3 = global_transform * w.mount
		var reach: float = def.rest + w.radius
		# Cast from well inside the body: after a hard landing the strut top can end up
		# below the ground surface, and a ray starting inside the ground sees nothing.
		var q: PhysicsRayQueryParameters3D = w.query
		q.from = mount + up * RAY_HEADROOM
		q.to = mount - up * reach
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			w.contact = false
			w.load = 0.0
			w.slip = 0.0
			w.length = move_toward(w.length, def.rest, delta * 3.0)
			w.comp = def.rest - w.length
			w.spin_speed *= exp(-0.8 * delta)
			continue
		var point: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var length := maxf((mount + up * RAY_HEADROOM).distance_to(point) - RAY_HEADROOM - w.radius, -RAY_HEADROOM)
		var comp: float = def.rest - length
		# Compression rate from the body's own motion at the strut, not from frame-to-frame
		# differences: no damper spike on the frame a wheel first touches down.
		var v_mount := linear_velocity + angular_velocity.cross(mount - global_position)
		var comp_vel := -v_mount.dot(up)
		w.comp = comp
		w.length = length
		var damping: float = def.damper * (1.0 if comp_vel > 0.0 else 1.6)   # stiffer rebound: no pogo
		var spring: float = def.spring * comp + damping * comp_vel
		if _bike:
			# Bump stop: a rubber, so it gives back less than it takes. One wheel has one of them,
			# whichever of its pair of contacts a turn leans on.
			var both: float = (comp + wheels[w.twin].comp) * 0.5 - _static_comp - def.bump_travel
			if both > 0.0:
				spring += def.spring * 8.0 * both * (1.0 if comp_vel > 0.0 else 0.4)
		elif comp > def.rest * 0.85:
			spring += def.spring * 8.0 * (comp - def.rest * 0.85)   # bump stop
		spring = clampf(spring, 0.0, mass * _gravity * 14.0 / n_wheels)
		var surf := _surface_at(point)
		surf_count[surf] += 1
		w.surface = surf
		w.contact = true
		w.point = point
		w.normal = normal
		wheels_on_ground += 1

		var r := point - global_position
		var v_pt := linear_velocity + angular_velocity.cross(r)
		var wf := fwd
		if w.steer:
			wf = fwd.rotated(up, -_steer)
		wf = (wf - normal * wf.dot(normal)).normalized()
		var ws := wf.cross(normal)
		var v_long := v_pt.dot(wf)
		var v_lat := v_pt.dot(ws)
		var mu: float = def.grip * SURFACE_GRIP[surf] * _surface_grip[surf]
		var load := minf(spring, mass * _gravity * 2.0 / n_wheels)
		w.load = load / (mass * _gravity / n_wheels)

		var lat_grip := 1.0
		var f_long := 0.0
		if w.drive and n_driven > 0:
			# Traction control: a little wheelspin for show, not enough to lose the back end.
			var tc: float = mu * load * (1.15 if not boosting else 1.35)
			f_long += clampf(drive / n_driven, -tc, tc)
		if brake > 0.0:
			f_long -= signf(v_long) * minf(brake * def.brake_force / n_wheels, absf(v_long) * m_share / delta)
		if handbrake and not w.steer:
			f_long -= signf(v_long) * minf(mu * load * 0.7, absf(v_long) * m_share / delta)
			lat_grip = 0.35
		f_long -= v_long * m_share * SURFACE_DRAG[surf] * _surface_drag[surf]
		var f_lat: float = -v_lat * m_share * def.lateral_stiffness * lat_grip
		var limit := mu * load * (lat_grip if handbrake and not w.steer else 1.0)
		var total := Vector2(f_long, f_lat)
		var wslip := 0.0
		if total.length() > limit:
			wslip = clampf((total.length() / maxf(limit, 1.0) - 1.0) * 1.5, 0.0, 1.0)
			# Past the limit the tyre slides: a little less than peak grip.
			total = total.normalized() * limit * (1.0 - 0.15 * wslip)
		wslip = maxf(wslip, clampf((absf(v_lat) - 2.0) / 8.0, 0.0, 1.0))
		w.slip = wslip
		slip_sum += wslip
		# Wheel spin for the visuals: rolling speed plus wheelspin under power.
		var spin_target: float = v_long / w.radius
		if w.drive and wslip > 0.2 and drive > 0.0:
			spin_target += wslip * 25.0
		w.spin_speed = spin_target
		# Tyre forces act up at the hub rather than at the contact patch: arcade stability,
		# fewer barrel rolls from a hard turn.
		var at: Vector3 = point + up * (w.radius + length * 0.5) - global_position
		apply_force(normal * spring, point - global_position)
		apply_force(wf * total.x + ws * total.y, at)

	grounded = wheels_on_ground > 0
	slip = slip_sum / n_wheels
	var best := 0
	for i in surf_count.size():
		if surf_count[i] > surf_count[best]:
			best = i
	if grounded:
		surface = best
	if grounded and not was_grounded and airtime > 0.25:
		landed.emit(maxf(-_prev_vel.y, 0.0))
	if not grounded:
		_last_air = airtime + delta
	elif airtime == 0.0:
		_last_air = maxf(_last_air - delta, 0.0) if _last_air < 0.3 else _last_air - delta
	airtime = 0.0 if grounded else airtime + delta


## Standing still should mean still. Tyre grip here only resists sliding speed, which on its
## own lets a parked vehicle creep downhill for ever; so a vehicle that has come to rest with no
## throttle is pinned to the spot by a spring, like static friction, until it is driven or
## shoved off it.
func _hold_still(delta: float, throttle: float, reversing: bool) -> void:
	var want := wheels_on_ground >= wheels.size() - 1 and throttle < 0.05 and not reversing
	if not want:
		_anchor = Vector3.INF
		return
	if _anchor == Vector3.INF:
		if linear_velocity.length() > 0.6:
			return
		_anchor = global_position
	var up := Vector3.ZERO
	for w in wheels:
		if w.contact:
			up += w.normal
	up = up.normalized()
	var off := _anchor - global_position
	off -= up * off.dot(up)
	var v := linear_velocity - up * linear_velocity.dot(up)
	# Spring back to the spot, and carry the part of gravity that pulls along the slope.
	var pull := Vector3.DOWN * _gravity
	pull -= up * pull.dot(up)
	var force := (off * 120.0 - v * 22.0 - pull) * mass
	if off.length() > 0.5 or force.length() > mass * _gravity * def.grip * 1.1:
		_anchor = Vector3.INF   # too steep, or knocked away: it slides
		return
	apply_central_force(force)
	angular_velocity -= up * angular_velocity.dot(up) * minf(delta * 10.0, 1.0)


## How well this vehicle grips a surface, against packed dirt.
func grip_on(surf: int) -> float:
	return SURFACE_GRIP[surf] * _surface_grip[surf]


## A class's per-surface factors, with 1.0 for every surface it doesn't list.
static func _per_surface(factors: Array) -> Array:
	var out := factors.duplicate()
	while out.size() < Surface.size():
		out.append(1.0)
	return out


func _surface_at(p: Vector3) -> int:
	if surface_query.is_valid():
		return surface_query.call(p)
	return Surface.DIRT


func _update_boost(delta: float, throttle: float) -> void:
	var was := boosting
	boosting = boost_in and throttle > 0.05 and not controls_locked
	if boosting:
		heat += delta / BOOST_TIME
		if heat > 0.8 and not _warned:
			_warned = true
			overheat_warning.emit()
		if heat >= 1.0:
			wreck("overheat")
			return
	else:
		var wet := surface == Surface.WATER or surface == Surface.MUD
		heat = maxf(heat - delta * (WET_COOL_RATE if wet and grounded else COOL_RATE), 0.0)
		if heat < 0.7:
			_warned = false
	_boost_quiet -= delta
	if boosting and not was and _boost_quiet <= 0.0:
		_boost_quiet = 1.5   # one whoosh per burst, however the driver feathers the button
		if is_player:
			Sfx.play("boost", 1.0, -2.0)
		else:
			# Rivals boost all the time; their whooshes, all over the field, add up to a hiss
			# like rain. Only the ones right beside you are heard.
			var cam := get_viewport().get_camera_3d()
			if cam and cam.global_position.distance_to(global_position) < 35.0:
				Sfx.play_at("boost", global_position, 1.0, -6.0, 10.0)


## Gearbox for the engine sound: revs climb through each gear and drop on the shift.
func _update_engine(throttle: float, drive: float, delta: float) -> void:
	var n: int = def.gears
	var s := clampf(absf(speed) / (def.top_speed * 1.05), 0.0, 1.0)
	var target_rpm: float
	if controls_locked:
		# On the grid: free revving, blip the throttle and the engine answers.
		target_rpm = 0.12 + 0.75 * throttle_in
	elif not grounded or slip > 0.5:
		# In the air or spinning up: the engine is free to rev.
		target_rpm = 0.25 + 0.75 * throttle
	else:
		var g := clampi(int(s * n) + 1, 1, n)
		gear = g
		var in_gear := s * n - (g - 1)
		target_rpm = 0.3 + 0.7 * in_gear if g > 1 else 0.2 + 0.8 * in_gear
		target_rpm = maxf(target_rpm, 0.15 + 0.2 * throttle)
	rpm = lerpf(rpm, target_rpm, clampf(delta * (14.0 if target_rpm > rpm else 8.0), 0.0, 1.0))


func _air_control(delta: float, b: Basis, steer: float) -> void:
	var k: float = def.air_control
	# Pitch only from the lean input (right stick or I/K). Throttle must not pitch the vehicle:
	# everyone holds the gas over a jump, and that used to put the player on their nose.
	var lean := lean_in
	angular_velocity += (b.x * -lean * 2.2 + b.y * -steer * float(def.get("air_yaw", 0.7))) * k * delta
	if absf(lean) < 0.1:
		# Hands off: the nose drifts toward the direction of flight, so a jump lands on the
		# wheels unless the driver deliberately pitches it.
		var dir := linear_velocity.normalized()
		var pitch_err := (-b.z).cross(dir).dot(b.x)
		angular_velocity += b.x * (pitch_err * 4.0 - angular_velocity.dot(b.x) * 1.2) * delta
	if not def.get("bike", false):
		# Gentle roll levelling so a car doesn't land on its roof from a sideways kick.
		var roll_err := b.y.cross(Vector3.UP).dot(-b.z)
		angular_velocity += -b.z * roll_err * 2.5 * delta


## Arcade stability control. On the ground, a slide past ~25 degrees gets yaw pushed back
## toward the direction of travel (less for the handbrake, which wants the slide). In the
## air, the heading drifts toward the flight path, so a jump lands pointing the right way.
func _stability(delta: float, b: Basis, steer: float) -> void:
	var flat_v := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var v := flat_v.length()
	if v < 5.0 or speed < 0.0:
		return
	var fwd := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	var dir := flat_v / v
	var slip_angle := asin(clampf(fwd.cross(dir).y, -1.0, 1.0))   # + = sliding to the left
	var bike: bool = def.get("bike", false)
	if grounded:
		var allowed := 0.45 if not handbrake_in else 0.9
		var excess := signf(slip_angle) * maxf(absf(slip_angle) - allowed, 0.0)
		var k := (6.0 if bike else 3.5) * clampf(v / 20.0, 0.3, 1.0)
		angular_velocity.y += excess * k * delta * 10.0
		if bike:
			# A bike pointing one way and travelling another falls over: keep them together.
			angular_velocity.y += slip_angle * 2.5 * delta * 10.0 * clampf(v / 25.0, 0.2, 1.0) * 0.4
	elif absf(steer) < 0.1:
		angular_velocity.y += slip_angle * (3.0 if bike else 1.5) * delta * 4.0
		angular_velocity.y *= exp(-(2.0 if bike else 0.8) * delta)


## Cars: a light hand that keeps the body square to the ground it's on.
func _self_right(delta: float, b: Basis) -> void:
	if not grounded:
		return
	var n := Vector3.ZERO
	for w in wheels:
		if w.contact:
			n += w.normal
	n = n.normalized()
	var err := b.y.cross(n)
	angular_velocity += err * 3.0 * delta


## Bikes: the physics body stays square to the ground (it rides on two pairs of contacts), and
## the lean is computed from how hard it's turning and shown on the model in _process.
func _bike_balance(delta: float, b: Basis, steer: float) -> void:
	var target := 0.0
	if grounded:
		# From the turn rate, eased: the raw rate twitches with every bump and steering dab.
		_yaw_rate = lerpf(_yaw_rate, angular_velocity.dot(b.y), clampf(delta * 5.0, 0.0, 1.0))
		target = atan(-speed * _yaw_rate / _gravity) * 0.9 + _steer * 0.25 * clampf(absf(speed) / 10.0, 0.0, 1.0)
		target = clampf(target, -def.lean_max, def.lean_max)
	elif absf(speed) > 6.0:
		target = clampf(_steer * 1.1, -0.45, 0.45)   # laid over in the air
	_lean = lerpf(_lean, target, clampf(delta * 5.0, 0.0, 1.0))
	var fwd := -b.z
	var ground_up := Vector3.UP
	if grounded:
		ground_up = Vector3.ZERO
		for w in wheels:
			if w.contact:
				ground_up += w.normal
		ground_up = ground_up.normalized()
	# The springs keep it mostly square on the ground, with a hand from a mild roll hold; in the
	# air the hold levels it so it lands on both pairs.
	var err := b.y.cross(ground_up).dot(fwd)
	var roll_rate := angular_velocity.dot(fwd)
	angular_velocity += fwd * (err * 14.0 - roll_rate * 9.0) * delta
	if grounded and absf(speed) > 3.0 and def.has("yaw_follow") and assisted:
		# Turn at the rate the steering asks for (a bicycle's: speed x tan(steer) / wheelbase),
		# no more and no less. The tyres alone overshoot it on such a short, light machine and
		# swing back, which reads as twitchy.
		var want := -speed * tan(_steer) / _wheelbase
		var have := angular_velocity.dot(b.y)
		angular_velocity += b.y * (want - have) * minf(float(def.yaw_follow) * delta, 1.0)


func _track_flip(delta: float, up: Vector3) -> void:
	var upright := up.dot(Vector3.UP)
	var limit := 0.4 if def.get("bike", false) else 0.15
	if upright < limit and (absf(speed) < 4.0 or get_contact_count() > 0):
		_flip_time += delta
	else:
		_flip_time = 0.0
	if _flip_time > (0.6 if def.get("bike", false) else 2.0):
		wreck("flipped")


## A hard velocity change in one step is a crash. Landings count for less: the
## suspension soaks most of a vertical hit.
func _check_crash(vel: Vector3, delta: float) -> void:
	_hit_quiet -= delta
	var dv := vel - _prev_vel - Vector3.DOWN * _gravity * delta
	var eff := Vector2(dv.x, dv.z).length() + absf(dv.y) * 0.35
	if eff > 4.0 and _hit_quiet <= 0.0 and get_contact_count() > 0:
		_hit_quiet = 0.25
		impact_velocity = _prev_vel
		hit_kind = _contact_kind()
		var strength := clampf(eff / def.crash_dv, 0.0, 1.0)
		hit.emit(strength)
		# The side that took it: the hit pushed the body away from it.
		var from := (global_basis.inverse() * -dv).normalized()
		_dent(from, strength * randf_range(0.5, 0.8), 0.7)
		if strength > 0.12 and eff <= def.crash_dv:
			rattle(from, strength)
		if strength > 0.45 and eff <= def.crash_dv:
			Wreckage.knock_off(self, from, strength)
		damage = minf(damage + eff / def.crash_dv * 0.25, 1.0)
	var soft := _contact_kind() == "rubber"
	if soft and eff > 2.0:
		# Ploughing through tyres: scrub off speed, but it's a soft landing, not a wreck.
		_tyre_drag = 0.6
	if not is_wrecked and eff > def.crash_dv and not soft:
		if OS.has_environment("DR_CRASH_LOG"):
			print("  CRASH %s %s dv=(%.0f %.0f %.0f) eff=%.0f speed=%.0f air=%.2f hit=%s up=%.2f at %s" % [racer_name, def.id, dv.x, dv.y, dv.z, eff, _prev_vel.length(), _last_air, _contact_kind(), global_basis.y.y, global_position.snapped(Vector3.ONE)])
		wreck("crash")


func _on_body_entered(_body: Node) -> void:
	pass


func _contact_kind() -> String:
	var kind := "ground"
	for body in get_colliding_bodies():
		if body is Vehicle:
			return "vehicle"
		if body.has_meta("sound"):
			kind = body.get_meta("sound")
	return kind


## Shake the bolt-on parts loose on the side a knock came from.
func rattle(dir: Vector3, strength: float) -> void:
	if _loose and not is_wrecked:
		_loose.shake(dir, strength)


## Crush the sides facing `dir` (the vehicle's frame) by up to `amount`, never past `most`.
func _dent(dir: Vector3, amount: float, most: float) -> void:
	for side in [["front", -dir.z], ["rear", dir.z], ["left", -dir.x], ["right", dir.x], ["roof", dir.y]]:
		var push: float = clampf(float(side[1]) * 1.15 - 0.15, 0.0, 1.0)
		if push > 0.0:
			dents[side[0]] = maxf(dents[side[0]], minf(dents[side[0]] + amount * push, most))
	_show_dents()


func _show_dents() -> void:
	for mi in _bendable:
		for side in dents:
			var i := mi.find_blend_shape_by_name("dent_" + side)
			if i >= 0:
				mi.set_blend_shape_value(i, dents[side])


## Wrecked: badly crushed where it was hit, and bent all over.
func crumple(reason: String) -> void:
	for side in dents:
		dents[side] = maxf(dents[side], randf_range(0.1, 0.35))
	match reason:
		"flipped":
			dents.roof = randf_range(0.8, 1.0)
		"overheat":
			dents.front = randf_range(0.5, 0.8)
		_:
			var worst := "front"
			for side in dents:
				if dents[side] > dents[worst]:
					worst = side
			dents[worst] = 1.0
			dents.roof = maxf(dents.roof, randf_range(0.2, 0.7))
	_show_dents()


func wreck(reason: String) -> void:
	if is_wrecked or remote:
		return
	if reason != "crash":
		impact_velocity = linear_velocity
	_wreck(reason)


## The machine that drives it says it has wrecked.
func remote_wreck(reason: String, going: Vector3) -> void:
	impact_velocity = going
	_wreck(reason)


func _wreck(reason: String) -> void:
	is_wrecked = true
	wreck_reason = reason
	boosting = false
	_wreck_time = RESPAWN_DELAY
	damage = 1.0
	husk = Wreckage.break_up(self, reason)
	# The vehicle itself waits, hidden and out of the way, until it respawns.
	collision_layer = 0
	collision_mask = 0
	set_deferred("freeze", true)
	wrecked.emit(reason)


func hide_piece(node: Node3D) -> void:
	node.visible = false
	_hidden.append(node)


## The driver's reset button: upright, on the road at the nearest point, facing the race.
func reset_to_track() -> void:
	if is_wrecked or _reset_quiet > 0.0:
		return
	_reset_quiet = 1.5
	var t: Transform3D = reset_query.call(self) if reset_query.is_valid() else global_transform
	put(t, maxf(speed, 0.0) * 0.3)


func respawn(at = null) -> void:
	var t: Transform3D = at if at != null else global_transform
	if at == null and respawn_query.is_valid():
		t = respawn_query.call(self)
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	_loose.reset()
	for side in dents:
		dents[side] = randf_range(0.0, 0.12)
	_show_dents()
	_visual.visible = true
	husk = null
	freeze = false
	put(t, 12.0)
	is_wrecked = false
	heat = 0.0
	damage = 0.35
	respawned.emit()


## To another place at once, without that counting as a crash.
func move_to(t: Transform3D, going: Vector3, spin: Vector3) -> void:
	global_transform = t
	reset_physics_interpolation()   # a jump, not a slide from where it was
	_anchor = Vector3.INF
	linear_velocity = going
	angular_velocity = spin
	_prev_vel = going
	_sway_vel = going


## Change its speed from outside, without that counting as a crash.
func nudge(dv: Vector3) -> void:
	linear_velocity += dv
	_prev_vel += dv


## Which machine drives it decides what it bumps into: those that drive two other vehicles have
## already settled how those two bump.
func set_remote(on: bool) -> void:
	remote = on
	_layers = Vector2i(REMOTE_LAYER, 1 | 2 | Wreckage.LAYER_HUSK) if on else Vector2i(2, 1 | 2 | REMOTE_LAYER | Wreckage.LAYER_HUSK)
	if not is_wrecked and _ghost <= 0.0:
		pass_through(false)


## Let other vehicles through it, or not.
func pass_through(on: bool) -> void:
	if _ghost <= 0.0 and not is_wrecked:
		collision_layer = GHOST_LAYER if on else _layers.x
		collision_mask = 1 if on else _layers.y


func gravity() -> float:
	return _gravity


## Put the vehicle down at `t`, moving forward at `forward_speed`, whole again, and briefly
## a ghost to other vehicles so it can't land on one.
func put(t: Transform3D, forward_speed: float) -> void:
	places += 1
	move_to(t, -t.basis.z * forward_speed, Vector3.ZERO)
	_flip_time = 0.0
	# Ghost: on a layer nothing but the ground sees, so it can't land on a rival or a husk.
	_ghost = 2.0
	collision_layer = GHOST_LAYER
	collision_mask = 1
	_warned = false
	for w in wheels:
		w.comp = 0.0
		w.length = def.rest - _static_comp


func _tick_ghost(delta: float) -> void:
	_reset_quiet -= delta
	if _ghost <= 0.0:
		return
	_ghost -= delta
	if _visual:
		_visual.visible = _ghost <= 0.0 or fmod(_ghost, 0.2) > 0.07   # flicker while ghosted
	if _ghost <= 0.0:
		collision_layer = _layers.x
		collision_mask = _layers.y


func _accumulate_dirt(delta: float, speed_ratio: float) -> void:
	if not grounded:
		return
	var rate := 0.012 * speed_ratio * (1.0 + slip * 2.0)
	if surface == Surface.MUD or surface == Surface.WATER:
		mud = minf(mud + delta * 0.25 * speed_ratio, 1.0)
		dirt = minf(dirt + delta * 0.08 * speed_ratio, 1.0)
	elif surface >= Surface.SNOW and snow_caked:
		# Powder packs into every corner; it falls off again on the hard road.
		dirt = clampf(dirt + delta * speed_ratio * (0.06 if surface == Surface.POWDER else -0.006), 0.35, 0.95)
		mud = maxf(mud - delta * 0.03 * speed_ratio, 0.0)
	elif surface >= Surface.SNOW:
		# Snow scours the dust and mud off.
		dirt = maxf(dirt - delta * 0.01 * speed_ratio, 0.0)
		mud = maxf(mud - delta * 0.03 * speed_ratio, 0.0)
	else:
		dirt = maxf(dirt, minf(dirt + delta * rate, 0.72))   # past that more falls off than sticks
		mud = maxf(mud - delta * 0.015, 0.0)   # mud dries to dust


func _process(_delta: float) -> void:
	if _light:
		_light.set_shader_parameter("dirt", dirt)
		_light.set_shader_parameter("mud", mud)
		_light.set_shader_parameter("charred", damage)
	for mi in _dirt_meshes:
		mi.set_instance_shader_parameter("dirt", dirt)
		mi.set_instance_shader_parameter("mud", mud)
		mi.set_instance_shader_parameter("charred", damage)


## How the body heaves on its springs over the wheels: it rolls out of a turn, dives under the
## brakes, squats on the throttle, bobs over bumps and shudders with a rough or broken engine.
## Only the model moves; the physics body and the wheels stay where they are.
func _sway(delta: float) -> Transform3D:
	var a := global_basis.inverse() * ((linear_velocity - _sway_vel) / maxf(delta, 0.0001))
	_sway_vel = linear_velocity
	_sway_accel = _sway_accel.lerp(a.limit_length(60.0), clampf(delta * 14.0, 0.0, 1.0))
	var tall := clampf(def.box.y / 1.6, 0.6, 1.5)
	var roll := clampf(_sway_accel.x * 0.0052 * tall, -0.10, 0.10)
	var pitch := clampf(-_sway_accel.z * 0.0040, -0.07, 0.06)
	if not grounded:
		roll = 0.0
		pitch = 0.015
	_sway_roll = _swing(_sway_roll, roll, 95.0, 7.0, delta)
	_sway_pitch = _swing(_sway_pitch, pitch, 95.0, 7.5, delta)
	_sway_heave = _swing(_sway_heave, clampf(-_sway_accel.y * 0.0022, -0.08, 0.05), 130.0, 9.0, delta)
	var shudder := (0.0006 + 0.0022 * damage) * (1.0 + absf(throttle_in))
	var t := Time.get_ticks_msec() * 0.001
	var s := Transform3D(Basis(Vector3.BACK, _sway_roll.x + sin(t * 97.0) * shudder) * Basis(Vector3.RIGHT, _sway_pitch.x + sin(t * 71.0) * shudder), Vector3(0.0, _sway_heave.x, 0.0))
	return s if s.is_finite() else Transform3D.IDENTITY


## Out of room: a wheel that has come up as far as its mudguard allows carries the body with it,
## as on a bump stop. The lift each corner needs, made into a heave, a roll and a pitch. Only the
## model moves; the wheels stay on the ground and the driving is untouched.
func _carried(sway: Transform3D) -> Transform3D:
	var into := sway.affine_inverse()
	var mid := Vector3.ZERO
	for w in wheels:
		mid += w.mount / wheels.size()
	var heave := 0.0
	var roll := 0.0
	var pitch := 0.0
	var twist := 0.0
	for w in wheels:
		var up: float = (into * (w.mount - Vector3.UP * w.length)).y - (w.mount.y - def.rest + _static_comp)
		var need := maxf(0.0, up - (def.wheel_up.x if w.steer else def.wheel_up.y)) / wheels.size()
		var x: float = w.mount.x - mid.x
		var z: float = w.mount.z - mid.z
		heave += need
		roll += need / x
		pitch -= need / z
		twist += need * signf(x * z)
	if heave == 0.0:
		return Transform3D.IDENTITY
	var turn := Basis(Vector3.BACK, atan(roll)) * Basis(Vector3.RIGHT, atan(pitch))
	return Transform3D(turn, mid - turn * mid + Vector3.UP * (heave + absf(twist)))


static func _swing(x: Vector2, target: float, k: float, d: float, delta: float) -> Vector2:
	x.y += (k * (target - x.x) - d * x.y) * delta
	x.x += x.y * delta
	return x


var _bike: BikeRig
var _steer_node: Node3D
var _steer_base := Transform3D.IDENTITY


func _update_wheel_visuals(delta: float) -> void:
	if _bike:
		_bike.pose(delta)
		return
	if _steer_node == null and _visual:
		_steer_node = _visual.find_child("steer", true, false) as Node3D
		if _steer_node:
			_steer_base = _steer_node.transform
	if _steer_node:
		# Handlebars and fork turn about their own (raked) axis.
		_steer_node.transform = _steer_base * Transform3D(Basis(Vector3.UP, -_steer * 0.8), Vector3.ZERO)
	var sway := _sway(delta)
	if def.has("wheel_up"):
		sway = _carried(sway) * sway
	var unsway := sway.affine_inverse()
	_visual.transform = _visual_base * sway
	var inv := _visual_base.affine_inverse()
	var done := {}
	for w in wheels:
		var node: Node3D = w.node
		if node == null or done.has(node):
			continue
		done[node] = true
		var center: Vector3 = w.mount - Vector3.UP * w.length
		w.spin = fmod(w.spin + w.spin_speed * delta, TAU)
		var base: Transform3D = w.base
		var t := Transform3D(base.basis, Vector3.ZERO)
		t = t.rotated_local(Vector3.RIGHT, -w.spin)
		if w.steer:
			t = Transform3D(Basis(Vector3.UP, -_steer), Vector3.ZERO) * t
		# The node's parent may not be the visual root; go through its parent transform.
		var parent_xf := Transform3D.IDENTITY
		var p := node.get_parent()
		if p is Node3D and p != _visual:
			parent_xf = _xform_to_visual(p as Node3D)
		var xf := parent_xf.affine_inverse() * unsway * Transform3D(parent_xf.basis * t.basis, inv * center)
		if not xf.is_finite():
			push_error("wheel %s non-finite: spin=%s len=%s mount=%s" % [w.name, w.spin, w.length, w.mount])
			continue
		node.transform = xf


func _collect_dirt_meshes(root: Node) -> void:
	var overlay := load("res://shaders/vehicle_dirt.gdshader") as Shader
	if overlay == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = overlay
	mat.set_shader_parameter("dust_color", dust_color)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).begins_with("fx_"):
			continue
		if not Lite.on:
			(mi as MeshInstance3D).material_overlay = mat
		# The models are dense: rivals drop to coarser versions sooner, and nobody sees the shadow
		# of a mirror.
		if not is_player:
			mi.lod_bias = 0.45
		if mi.mesh and mi.mesh.get_aabb().get_longest_axis_size() < 0.4:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not Lite.on:
			_dirt_meshes.append(mi)
		else:
			Lite.vehicle([mi])


func _greybox() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "body"
	var bm := BoxMesh.new()
	bm.size = def.box
	body.mesh = bm
	body.position.y = def.box_y
	var m := StandardMaterial3D.new()
	m.albedo_color = def.paint
	m.roughness = 0.7
	body.material_override = m
	root.add_child(body)
	var cs := _static_comp_for(def)
	for spec in def.wheels:
		var wm := MeshInstance3D.new()
		wm.name = spec.name
		var cyl := CylinderMesh.new()
		cyl.top_radius = def.wheel_radius
		cyl.bottom_radius = def.wheel_radius
		cyl.height = 0.3
		wm.mesh = cyl
		var inner := MeshInstance3D.new()
		inner.mesh = cyl
		inner.rotation.z = PI / 2.0
		wm.mesh = null
		wm.add_child(inner)
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color(0.08, 0.07, 0.06)
		inner.material_override = tm
		wm.position = spec.pos - Vector3.UP * (def.rest - cs)
		root.add_child(wm)
	return root


static func _static_comp_for(d: Dictionary) -> float:
	return d.mass * ProjectSettings.get_setting("physics/3d/default_gravity", 14.0) / (d.wheels.size() * d.spring)
