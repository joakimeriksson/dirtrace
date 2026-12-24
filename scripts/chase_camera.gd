class_name ChaseCamera
extends Camera3D

## Chase camera. Hangs behind the vehicle on a smoothed heading (so landings and slides don't
## whip it around), keeps world-up so a tumbling car doesn't roll the horizon, looks a little
## ahead, widens the FOV with speed and shakes on hits, landings and boost.
## `look_back` swings it round; `camera_toggle` cycles chase / far chase / bumper.

@export var target: Vehicle
@export var distance := 5.7
@export var height := 2.05
@export var look_ahead := 8.0
@export var follow_speed := 9.0
@export var focus_follow := 7.0    ## how quickly the framing follows the vehicle up and down
@export var height_follow := 5.0   ## how quickly the camera itself rises and falls
@export var turn_follow := 3.5
@export var base_fov := 68.0
@export var speed_fov := 22.0
@export var shake_strength := 0.35

const MODES := [[1.0, 1.0], [1.45, 1.35], [0.0, 0.0]]   # distance and height scale; last = bumper
var mode := 0
var _shake := 0.0
var _swing := 1.0               ## which way the crash camera drifts round the wreck
var _bank := 0.0                ## rolls a little into the turns
var _dip := Vector2.ZERO        ## landings push it down and it springs back: [offset, velocity]
var _pull := 0.0                ## hangs back under acceleration, closes up under braking
var _pull_vel := Vector3.ZERO
var _time := 0.0
var _heading := Vector3.FORWARD
var _pos := Vector3.ZERO
var _focus := Vector3.ZERO
var _size := 1.0
var _rise := 1.0
## How fast the camera is moving: the listener's velocity for the engines' Doppler. A cut
## (respawn, demo hop, camera mode change) moves the camera in one step; that jump isn't motion.
var velocity := Vector3.ZERO
var _last := Vector3.ZERO


func shake(amount: float) -> void:
	if Settings.get_value("game/camera_shake"):
		_shake = maxf(_shake, amount)


func _enter_tree() -> void:
	mode = clampi(int(Settings.get_value("game/camera")), 0, MODES.size() - 1)


func set_target(v: Vehicle) -> void:
	if is_instance_valid(target) and target.landed.is_connected(_on_landed):
		target.landed.disconnect(_on_landed)
	target = v
	if not v.landed.is_connected(_on_landed):
		v.landed.connect(_on_landed)
	# Scale the rig to the vehicle: a big rig needs the camera further back than a bike.
	_size = clampf(v.def.box.z / 3.5, 0.66, 1.45)   # close enough to a bike to see its rider work
	_rise = maxf(_size, 0.86)
	_snap()


func _ready() -> void:
	if target:
		set_target(target)


func _on_landed(impact: float) -> void:
	_dip.y -= clampf(impact * 0.28, 0.0, 3.2)


func _snap() -> void:
	_bank = 0.0
	_dip = Vector2.ZERO
	_pull = 0.0
	_pull_vel = target.linear_velocity
	var t := target.global_transform
	_heading = _flat(-t.basis.z)
	_focus = t.origin
	_pos = t.origin - _heading * distance * _size + Vector3.UP * height * _rise
	global_position = _pos
	look_at(t.origin + _heading * look_ahead, Vector3.UP)
	reset_physics_interpolation()   # a cut, not a pan from the old view


static func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.0001 else Vector3.FORWARD


## Crash cam: drops low beside the wreck and drifts round it, so it tumbles against the sky.
func _crash_cam(delta: float) -> void:
	var focus := target.husk.global_position
	var going := target.husk.linear_velocity
	_pos += Vector3(going.x, 0.0, going.z) * 0.85 * delta   # flies along with it
	var away := _pos - focus
	away.y = 0.0
	if away.length() < 0.5:
		away = -_heading
	away = away.normalized().rotated(Vector3.UP, _swing * 0.5 * delta)
	var want := focus + away * 9.0 * _size + Vector3.UP * 2.3 * _size
	_pos = _pos.lerp(want, 1.0 - exp(-2.5 * delta))
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_pos + Vector3.UP * 30.0, _pos + Vector3.DOWN * 5.0, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and _pos.y < hit.position.y + 1.5:
		_pos.y = hit.position.y + 1.5
	global_position = _pos
	look_at(focus + Vector3.UP * 1.3 * _size, Vector3.UP)
	if _shake > 0.001:
		h_offset = randf_range(-1.0, 1.0) * _shake * shake_strength
		v_offset = randf_range(-1.0, 1.0) * _shake * shake_strength
		_shake *= exp(-4.0 * delta)
	fov = lerpf(fov, base_fov - 8.0, minf(2.0 * delta, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_toggle"):
		mode = (mode + 1) % MODES.size()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	_place(delta)
	# The camera follows its target, so it can't really be moving much faster or slower than
	# it: anything further off is a jump, and the target's own velocity stands in for it.
	var moved := (global_position - _last) / delta
	_last = global_position
	velocity = moved if moved.distance_to(target.linear_velocity) < 25.0 else target.linear_velocity


func _place(delta: float) -> void:
	var t := target.global_transform
	var body_fwd := _flat(-t.basis.z)
	var vel := target.linear_velocity
	var flat_vel := Vector3(vel.x, 0.0, vel.z)
	# Mostly the body's heading, leaning toward the direction of travel when sliding fast.
	var want := body_fwd
	if flat_vel.length() > 6.0 and target.speed > 0.0:
		want = body_fwd.lerp(flat_vel.normalized(), 0.35).normalized()
	if target.is_wrecked:
		want = _heading   # hold still while it tumbles
	_heading = _heading.slerp(want, 1.0 - exp(-turn_follow * delta)).normalized()
	var fwd := _heading
	if Input.is_action_pressed("look_back"):
		fwd = -fwd
	var scale: Array = MODES[mode]
	var s := clampf(absf(target.speed) / target.max_speed, 0.0, 1.3)
	if target.is_wrecked and is_instance_valid(target.husk):
		_crash_cam(delta)
		return
	if scale[0] == 0.0:
		# Bumper cam: rigid on the body.
		global_position = t.origin + t.basis.y * 1.2 * _size + (-t.basis.z) * 0.6
		look_at(global_position - t.basis.z * 10.0, t.basis.y.lerp(Vector3.UP, 0.5))
	else:
		# What the camera frames: the vehicle, with the suspension's bobbing eased out of its
		# height, so every bump under the wheels doesn't nod the whole picture.
		_focus.x = t.origin.x
		_focus.z = t.origin.z
		_focus.y = lerpf(_focus.y, t.origin.y, 1.0 - exp(-focus_follow * delta))
		var dist: float = distance * _size * scale[0] * (1.0 + 0.12 * s)
		var push := (vel - _pull_vel).dot(body_fwd) / maxf(delta, 0.0001)
		_pull_vel = vel
		_pull = lerpf(_pull, clampf(push * 0.035, -0.8, 0.7), 1.0 - exp(-3.0 * delta))
		dist += _pull * _size
		_dip.y += (-70.0 * _dip.x - 9.0 * _dip.y) * delta
		_dip.x += _dip.y * delta
		var desired: Vector3 = _focus - fwd * dist + Vector3.UP * height * _rise * scale[1]
		# Stay clear of the ground: lift the spot it's heading for rather than snapping the
		# camera up when it's already too low.
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(desired + Vector3.UP * 40.0, desired + Vector3.DOWN * 10.0, 1)
		var hit := space.intersect_ray(q)
		var floor_y := -INF
		if not hit.is_empty():
			floor_y = hit.position.y
			desired.y = maxf(desired.y, floor_y + 1.6)
		# Follow in the vehicle's frame of motion, so the gap doesn't stretch with speed.
		_pos += Vector3(vel.x, 0.0, vel.z) * delta
		var k := 1.0 - exp(-follow_speed * delta)
		_pos.x = lerpf(_pos.x, desired.x, k)
		_pos.z = lerpf(_pos.z, desired.z, k)
		_pos.y = lerpf(_pos.y, desired.y, 1.0 - exp(-height_follow * delta))
		_pos.y = maxf(_pos.y, floor_y + 0.6)
		global_position = _pos + Vector3.UP * maxf(_dip.x, -0.6)
		look_at(_focus + fwd * look_ahead + Vector3.UP * 0.8, Vector3.UP)
		var turning := clampf(target.angular_velocity.y * target.speed * 0.0035, -0.07, 0.07)
		_bank = lerpf(_bank, turning, 1.0 - exp(-3.0 * delta))
		rotate_object_local(Vector3.BACK, _bank)
		if Settings.get_value("game/camera_shake") and target.grounded:
			# The ground coming up through the machine: a fine tremor that grows with speed.
			_time += delta
			var rough := smoothstep(0.45, 1.0, s) * 0.0028
			rotate_object_local(Vector3.RIGHT, (sin(_time * 53.0) + sin(_time * 31.0 + 1.0)) * rough)
			rotate_object_local(Vector3.BACK, sin(_time * 41.0) * rough)
	if _shake > 0.001:
		h_offset = randf_range(-1.0, 1.0) * _shake * shake_strength
		v_offset = randf_range(-1.0, 1.0) * _shake * shake_strength
		_shake *= exp(-6.0 * delta)
	else:
		h_offset = 0.0
		v_offset = 0.0
	if target.boosting:
		shake(0.15)
	var boost_fov := 8.0 if target.boosting else 0.0
	fov = lerpf(fov, base_fov + speed_fov * minf(s, 1.0) + boost_fov, minf(3.0 * delta, 1.0))
