class_name AIDriver
extends Node

## Drives the parent Vehicle round the racing line: aims at a point ahead (further at speed),
## brakes for corners it can't take flat, boosts on straights while the engine is cool enough,
## sometimes takes the branch, and gets itself unstuck. `skill` spreads the field out.

@export var skill := 1.0
@export var lane := 0.0             ## preferred offset from the centre line, metres (+ right)
@export var aggression := 0.5       ## how close to the limit it runs the boost
@export var takes_branch := 0.5     ## chance of taking the branch each lap

var race: Node        ## the Race, for the track and the vehicle's track state
var _steer_out := 0.0
var _stuck := 0.0
var _lost := 0.0
var _reverse := 0.0
var _choice_lap := -1
var _take: Array[bool] = []
## How much each class likes each kind of branch (chance of taking it).
const LIKES := {
	"rock": {"bike": 0.75, "buggy": 0.6, "rig": 0.2},
	"ledge": {"bike": 0.8, "buggy": 0.5, "rig": 0.05},
	"jump": {"bike": 0.8, "buggy": 0.7, "rig": 0.3},
	"mud": {"bike": 0.1, "buggy": 0.4, "rig": 0.85},
}
var _wobble := 0.0
@onready var vehicle: Vehicle = get_parent()


func setup(p_race: Node, p_skill: float, p_lane: float) -> void:
	race = p_race
	skill = p_skill
	lane = p_lane
	aggression = randf_range(0.3, 0.9)
	takes_branch = randf_range(0.2, 0.8)
	_wobble = randf() * 100.0


## The corner radius `j` samples along the way this driver is going: onto a branch it means
## to take, or back onto the main loop past the end of the branch it's on.
func _radius_ahead(track: Track, state: Dictionary, j: int) -> float:
	var on: int = state.get("branch", -1)
	if on >= 0:
		var br := track.branches[on]
		if j < br.size():
			return br.radius[j]
		return track.main.radius[track.main.at(br.to + j - br.size())]
	var n := track.main.size()
	var i: int = state.index
	for b in track.branches.size():
		var br := track.branches[b]
		var to_fork := posmod(br.from - i, n)
		if _take[b] and j - i >= to_fork and to_fork < n / 2:
			var bj := j - i - to_fork
			if bj < br.size():
				return br.radius[bj]
	return track.main.radius[track.main.at(j)]


func _physics_process(delta: float) -> void:
	if race == null or vehicle.is_wrecked:
		return
	var track: Track = race.track
	var state: Dictionary = race.track_state(vehicle)
	if state.is_empty():
		return
	var line := track.line_of(state)
	var i: int = state.index
	# Decide on each branch once per lap. Classes have tastes: bikes and buggies like the
	# rocky and narrow lines, rigs would rather plough through the mud.
	var lap: int = race.lap_of(vehicle)
	if lap != _choice_lap:
		_choice_lap = lap
		_take.clear()
		for br in track.branches:
			var liking: float = LIKES.get(br.kind, {}).get(vehicle.def.id, 0.5)
			_take.append(randf() < lerpf(liking, takes_branch, 0.3))
	var speed := maxf(vehicle.speed, 0.0)
	var ahead := int((7.0 + speed * 0.45) / track.step)
	var target_line := line
	var ti := i + ahead
	var on_branch: int = state.get("branch", -1)
	if on_branch < 0:
		for k in track.branches.size():
			var to_fork := posmod(track.branches[k].from - i, track.main.size())
			if _take[k] and to_fork < ahead:
				target_line = track.branches[k]
				ti = ahead - to_fork
	elif ti >= line.size():
		target_line = track.main
		ti = line.to + (ti - line.size())
	ti = target_line.at(ti)
	_wobble += delta * 0.3
	var offset := lane + sin(_wobble) * 1.5
	var half := target_line.width[ti] * 0.5 - 2.0
	var target := target_line.points[ti] + target_line.rights[ti] * clampf(offset, -half, half)
	var local := vehicle.to_local(target)
	var angle := atan2(local.x, -local.z)
	# Proportional on the heading error, damped by the yaw rate so it doesn't saw at the wheel.
	var bike: bool = vehicle.def.get("bike", false)
	var yaw_rate := vehicle.angular_velocity.dot(vehicle.global_basis.y)
	var steer := clampf(angle * (1.3 if bike else 1.9) + yaw_rate * (0.35 if bike else 0.25), -1.0, 1.0)

	# Fastest speed that still lets it slow down for each corner coming up.
	var g := 14.0
	var grip: float = vehicle.def.grip * 0.62 * skill
	var allowed := INF
	var reach := int((speed * 2.0 + 20.0) / track.step)
	for k in range(0, reach, 2):
		var r := _radius_ahead(track, state, i + k)
		var corner := sqrt(grip * g * r)
		allowed = minf(allowed, sqrt(corner * corner + 2.0 * 9.0 * k * track.step))
	var top: float = vehicle.def.top_speed * (0.86 + 0.14 * skill)
	allowed = minf(allowed, top)
	var throttle := 1.0
	var brake := 0.0
	if speed > allowed + 1.0:
		throttle = 0.0
		brake = clampf((speed - allowed) / 6.0, 0.2, 1.0)
	elif speed > allowed - 2.0:
		throttle = 0.4

	# Boost on the straights, backing off before it cooks.
	var straight := allowed >= top - 0.5 and absf(steer) < 0.25
	var limit := 0.55 + 0.35 * aggression
	# Hysteresis: once on, hold it until the straight ends or the engine is hot; once off, let
	# it cool well down before the next burst. No flickering the button every frame.
	if vehicle.boost_in:
		vehicle.boost_in = straight and vehicle.heat < limit and vehicle.grounded
	else:
		vehicle.boost_in = straight and vehicle.heat < limit - 0.35 and speed > 12.0 and vehicle.grounded

	# Turned round (after a spin or a landing gone wrong): three-point turn.
	if absf(angle) > 2.0 and speed < 8.0 and vehicle.grounded:
		_reverse = maxf(_reverse, 0.8)
	# Lost: far off the track for a while, give up and go back to it.
	var off := absf(race.track.lateral(vehicle.global_position, state)) - line.width[i] * 0.5
	_lost = _lost + delta if off > 25.0 else 0.0
	if _lost > 3.0:
		_lost = 0.0
		vehicle.reset_to_track()
		return
	# Stuck: against a rock or nosed into a bank. Back off, then give up and respawn.
	if throttle > 0.5 and speed < 2.0 and not vehicle.controls_locked:
		_stuck += delta
	else:
		_stuck = maxf(_stuck - delta * 2.0, 0.0)
	if _stuck > 1.5 and _reverse <= 0.0:
		_reverse = 1.3
	if _stuck > 6.0:
		_stuck = 0.0
		vehicle.reset_to_track()
	if _reverse > 0.0:
		_reverse -= delta
		throttle = 0.0
		brake = 1.0
		steer = -steer
	if not vehicle.grounded:
		steer = 0.0   # no twisting in mid-air: land straight
	# Hands on the wheel, not a switch: ease to the new steering angle.
	_steer_out = lerpf(_steer_out, steer, 1.0 - exp(-(9.0 if bike else 12.0) * delta))
	steer = _steer_out
	vehicle.throttle_in = throttle
	vehicle.brake_in = brake
	vehicle.steer_in = steer
	vehicle.handbrake_in = absf(angle) > 1.0 and speed > 10.0
	# In the air, aim the nose along the flight path (vehicle does that when lean is 0).
	vehicle.lean_in = 0.0
