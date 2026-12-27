class_name BikeRig
extends RefCounted

## A motorcycle's chassis, joint by joint. The main frame (engine, tank, seat, rider) hangs between
## two suspensions that move on their own: the fork legs slide in the clamps that turn with the
## bars, and the rear wheel swings on its arm, squeezing the shock. The physics says how high each
## hub is; when that is more than the suspension has, the frame is carried up with the wheels
## instead of sinking through them. The whole machine leans about the line between its tyres.

const FRONT_UP := 0.14     ## metres each hub can rise from ride height
const REAR_UP := 0.16
const DROOP := 0.19        ## and drop
const CROWN := 0.055       ## radius of the tyres' cross-section

var _v: Vehicle
var _visual: Node3D
var _steer: Node3D
var _fork: Node3D
var _swing: Node3D
var _shock: Node3D
var _front: Array = []     ## the wheels' physics contacts
var _rear: Array = []
var _steer0: Transform3D
var _swing0: Transform3D
var _shock0: Transform3D
var _shock_foot: Vector3
var _gaiter: Node3D        ## fork sleeves, on the bikes that have them
var _gaiter0: Transform3D  ## in the bars' frame
var _gaiter_len := 1.0
var _hub_f: Vector3        ## at ride height, in the model
var _hub_r: Vector3
var _dive := Vector2.ZERO  ## weight thrown forward (+) or back, metres at the axles, on a spring
var _vel := Vector3.ZERO
var _accel := 0.0
var _spin := Vector2.ZERO
## How far each hub is above ride height in the frame (for tests).
var travel := Vector2.ZERO


static func attach(v: Vehicle) -> BikeRig:
	var visual := v.get_node_or_null("Visual") as Node3D
	if visual == null or visual.find_child("swingarm", true, false) == null:
		return null
	return BikeRig.new(v, visual)


func _init(v: Vehicle, visual: Node3D) -> void:
	_v = v
	_visual = visual
	_steer = visual.find_child("steer", true, false)
	_fork = visual.find_child("fork", true, false)
	_swing = visual.find_child("swingarm", true, false)
	_shock = visual.find_child("shock", true, false)
	_steer0 = _steer.transform
	_swing0 = _swing.transform
	_shock0 = _shock.transform
	_shock_foot = (visual.find_child("shock_foot", true, false) as Node3D).position
	_gaiter = visual.find_child("gaiter", true, false)
	if _gaiter:
		_gaiter0 = _steer0.affine_inverse() * _gaiter.transform
		_gaiter_len = _gaiter.position.distance_to((visual.find_child("gaiter_foot", true, false) as Node3D).position)
	for w in v.wheels:
		(_front if w.steer else _rear).append(w)
	_hub_f = _front[0].base.origin
	_hub_r = _rear[0].base.origin


## Where the physics has a hub, in the vehicle's frame: between its pair of contacts.
func _hub(pair: Array) -> Vector3:
	var y := 0.0
	for w in pair:
		y += w.mount.y - w.length
	return Vector3(0.0, y / pair.size(), pair[0].mount.z)


func pose(delta: float) -> void:
	var hf := _hub(_front)
	var hr := _hub(_rear)
	# Brakes push the fork down and lift the tail; the throttle does the opposite.
	var a := (_v.global_basis.inverse() * (_v.linear_velocity - _vel)).z / maxf(delta, 0.0001)
	_vel = _v.linear_velocity
	_accel = lerpf(_accel, clampf(a, -40.0, 40.0), clampf(delta * 12.0, 0.0, 1.0))
	_dive = Vehicle._swing(_dive, clampf(_accel * 0.0028, -0.03, 0.05) if _v.grounded else 0.0, 110.0, 13.0, delta)
	var up_f := hf.y - _hub_f.y
	var up_r := hr.y - _hub_r.y
	var lift_f := up_f - clampf(up_f + _dive.x, -DROOP, FRONT_UP)
	var lift_r := up_r - clampf(up_r - _dive.x * 0.7, -DROOP, REAR_UP)
	# The frame: carried by `lift` over each axle, and trembling with the engine.
	var t := Time.get_ticks_msec() * 0.001
	var shudder := (0.0005 + 0.002 * _v.damage) * (1.0 + absf(_v.throttle_in))
	var pitch := atan2(lift_f - lift_r, hr.z - hf.z) + sin(t * 71.0) * shudder
	var frame := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.ZERO)
	frame.origin = Vector3(0.0, lift_r + _hub_r.y, _hub_r.z) - frame.basis * _hub_r
	# Lean about the tyres' contact line; on a round tyre that line moves toward its edge.
	var foot_f: Vector3 = hf - Vector3.UP * _front[0].radius
	var foot_r: Vector3 = hr - Vector3.UP * _rear[0].radius
	var lean := Basis((foot_f - foot_r).normalized(), _v._lean)
	var over := Transform3D(lean, foot_r - lean * foot_r + Vector3.UP * CROWN * (1.0 - cos(_v._lean)))
	_visual.transform = over * frame

	var in_frame := frame.affine_inverse()
	# Front: bars, clamps and fork turn together; the legs slide up the steering axis.
	var steer := _steer0 * Transform3D(Basis(Vector3.UP, -_v._steer), Vector3.ZERO)
	var slide := ((in_frame * hf).y - _hub_f.y) / _steer0.basis.y.y
	_steer.transform = steer
	var leg := steer * Transform3D(Basis.IDENTITY, Vector3.UP * slide)
	_fork.transform = leg
	if _gaiter:   # one end on the clamp, the other follows the lower legs
		_gaiter.transform = steer * _gaiter0 * Transform3D(Basis.from_scale(Vector3(1.0, 1.0 - slide / _gaiter_len, 1.0)), Vector3.ZERO)
	_spin.x = _roll(_spin.x, _front, delta)
	(_front[0].node as Node3D).transform = leg * _steer0.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, -_spin.x) * _front[0].base.basis, _hub_f)
	# Rear: turn the arm until its axle is at the hub's height.
	var arm := _hub_r - _swing0.origin
	var reach := Vector2(arm.y, arm.z)
	var want := (in_frame * hr).y - _swing0.origin.y
	var turn := acos(clampf(want / reach.length(), -1.0, 1.0)) - atan2(arm.z, arm.y)
	var swing := Transform3D(Basis(Vector3.RIGHT, turn), Vector3.ZERO)
	_swing.transform = Transform3D(swing.basis * _swing0.basis, _swing0.origin)
	_spin.y = _roll(_spin.y, _rear, delta)
	(_rear[0].node as Node3D).transform = Transform3D(Basis(Vector3.RIGHT, turn - _spin.y) * _rear[0].base.basis, _swing0.origin + swing.basis * arm)
	# The shock follows its foot on the arm, shorter or longer.
	var d0 := _shock_foot - _shock0.origin
	var d1 := _swing0.origin + swing.basis * (_shock_foot - _swing0.origin) - _shock0.origin
	var axis := d0.normalized()
	var k := d1.length() / d0.length() - 1.0
	var squeeze := Basis(Vector3.RIGHT + axis * axis.x * k, Vector3.UP + axis * axis.y * k, Vector3.BACK + axis * axis.z * k)
	_shock.transform = Transform3D(Basis(Quaternion(axis, d1.normalized())) * squeeze * _shock0.basis, _shock0.origin)
	travel = Vector2((in_frame * hf).y - _hub_f.y, (in_frame * hr).y - _hub_r.y)


func _roll(spin: float, pair: Array, delta: float) -> float:
	var s := 0.0
	for w in pair:
		s += w.spin_speed
	return fmod(spin + s / pair.size() * delta, TAU)
