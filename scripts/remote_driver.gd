class_name RemoteDriver
extends Node

## Drives a vehicle that another machine is really driving. The body here is a full physics body
## with the same controls held, so its suspension, wheels, dust and engine work by themselves and
## it can be bumped; its velocity is steered so that it ends up where the last message says it
## should be by now. While it touches another vehicle the steering goes slack for a moment and the
## physics here has its way, or it would shove like something with no weight limit. Wedged between
## others, it slips through them until it is clear.

const FIRM := 14.0        ## how fast the velocity is brought to what it should be, per second
const SLACK := 2.5        ## ...while in contact with another vehicle
const PULL := 6.0         ## share of the position error to make up per second; a machine that stalled
                          ## for a moment is glided back into place, not jumped
const LOST := 15.0        ## metres off: put it there instead
const WEDGED := 1.2       ## metres off while touching another vehicle: slip through it
const MAX_AGE := 0.35     ## seconds to go on guessing after the last message

var error := 0.0          ## metres from where it should be; the tests read it
var jumps := 0            ## times it had to be put in place without the driver having been reset
var _s := {}
var _touch := 0.0
var _off := 0.0
var _through := false
@onready var vehicle: Vehicle = get_parent()


func receive(s: Dictionary) -> void:
	if not _s.is_empty() and s.stamp <= _s.stamp:
		return
	var before := _s
	_s = s
	if s.wrecked:
		if not vehicle.is_wrecked:
			vehicle.remote_wreck(s.reason, s.velocity)
		return
	if vehicle.is_wrecked:
		vehicle.respawn(_pose())
	elif not before.is_empty() and s.places != before.places:
		vehicle.put(_pose(), s.velocity.length())
	vehicle.throttle_in = s.throttle
	vehicle.brake_in = s.brake
	vehicle.steer_in = s.steer
	vehicle.lean_in = s.lean
	vehicle.handbrake_in = s.handbrake
	vehicle.boost_in = s.boost
	vehicle.assisted = s.assisted
	vehicle.heat = s.heat


func _age() -> float:
	return clampf(Net.sim_now - float(_s.stamp), 0.0, MAX_AGE)


## Where it should be by now, had it gone on as it was.
func _pose() -> Transform3D:
	var t := _age()
	var p: Vector3 = _s.position + _s.velocity * t
	if not _s.grounded:
		p.y -= 0.5 * vehicle.gravity() * t * t
	var spin: Vector3 = _s.spin
	var q: Quaternion = _s.rotation
	if spin.length() > 0.01:
		q = Quaternion(spin.normalized(), spin.length() * t) * q
	return Transform3D(Basis(q), p)


func _physics_process(delta: float) -> void:
	if _s.is_empty() or vehicle.is_wrecked or _s.wrecked:
		return
	var pose := _pose()
	var off := pose.origin - vehicle.global_position
	error = off.length()
	_touch -= delta
	for body in vehicle.get_colliding_bodies():
		if body is Vehicle:
			_touch = 0.35
	if _touch > 0.0 and error > WEDGED:
		_through = true
	elif _through and error < 0.5 and _clear():
		_through = false
		vehicle.pass_through(false)
	if _through:
		_touch = 0.0
		vehicle.pass_through(true)
	_off = _off + delta if error > 3.0 else 0.0
	if error > LOST or _off > 1.0:
		_off = 0.0
		jumps += 1
		vehicle.move_to(pose, _s.velocity, _s.spin)
		return
	var hold := 1.0 - exp(-(SLACK if _touch > 0.0 else FIRM) * delta)
	var want: Vector3 = _s.velocity + (off * PULL).limit_length(25.0)
	if not _s.grounded:
		want.y -= vehicle.gravity() * _age()
	vehicle.nudge((want - vehicle.linear_velocity) * hold)
	var turn := (pose.basis.get_rotation_quaternion() * vehicle.global_basis.get_rotation_quaternion().inverse()).normalized()
	if turn.w < 0.0:
		turn = -turn
	var angle := turn.get_angle()
	var want_spin: Vector3 = _s.spin
	if angle > 0.001:
		want_spin += turn.get_axis() * minf(angle * 8.0, 10.0)
	vehicle.angular_velocity += (want_spin - vehicle.angular_velocity) * hold


## Nobody is inside it any more, so it can be solid again without the two being flung apart.
func _clear() -> bool:
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v != vehicle and not v.remote and not v.is_wrecked:
			var room: float = (v.def.box.length() + vehicle.def.box.length()) * 0.5
			if v.global_position.distance_to(vehicle.global_position) < room:
				return false
	return true
