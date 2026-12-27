class_name AIDriver
extends Node

## Drives the parent Vehicle round the racing line: aims at a point ahead (further at speed),
## brakes for corners it can't take flat, boosts on straights while the engine is cool enough,
## sometimes takes the branch, and gets itself unstuck. `skill` spreads the field out.

@export var skill := 1.0
@export var lane := 0.0             ## preferred offset from the centre line, metres (+ right)
@export var aggression := 0.5       ## how close to the limit it runs the boost
## Set by the race each tick: catch-up. Below 1 when this driver is far ahead of the player.
var pace := 1.0
var _top_share := 1.0   ## the difficulty's cap on top speed
@export var takes_branch := 0.5     ## chance of taking the branch each lap

var race: Node        ## the Race, for the track and the vehicle's track state
var _steer_out := 0.0
var _stuck := 0.0
var _lost := 0.0
var _progress_at := -1      ## main-loop sample of the furthest point reached lately
var _no_progress := 0.0     ## seconds since it got any further
var _reverse := 0.0
var _choice_lap := -1
var _take: Array[bool] = []
## How much each class likes each kind of branch (chance of taking it).
const LIKES := {
	"rock": {"bike": 0.75, "atv": 0.7, "buggy": 0.6, "rally": 0.45, "plugger": 0.3, "rig": 0.2},
	"ledge": {"bike": 0.8, "atv": 0.75, "buggy": 0.5, "rally": 0.35, "plugger": 0.05, "rig": 0.05},
	"jump": {"bike": 0.8, "atv": 0.8, "buggy": 0.7, "rally": 0.5, "plugger": 0.4, "rig": 0.3},
	"mud": {"bike": 0.1, "atv": 0.3, "buggy": 0.4, "rally": 0.05, "plugger": 0.95, "rig": 0.85},
	# Studded rally tyres and the rig's chains bite on ice; a bike's two tyres don't.
	"ice": {"bike": 0.1, "atv": 0.35, "buggy": 0.35, "rally": 0.9, "plugger": 0.5, "rig": 0.8},
}
var _wobble := 0.0
@onready var vehicle: Vehicle = get_parent()


func setup(p_race: Node, p_skill: float, p_lane: float) -> void:
	race = p_race
	skill = p_skill
	lane = p_lane
	aggression = randf_range(0.3, 0.9) * float(Game.difficulty().get("boost", 1.0))
	# The player's own vehicle, on autopilot, isn't held back by the difficulty.
	_top_share = 1.0 if vehicle.is_player else float(Game.difficulty().get("top", 1.0))
	takes_branch = randf_range(0.2, 0.8)
	_wobble = randf() * 100.0


## If this driver is heading onto a branch it has chosen: the branch, and the sample on it that
## lies `k` samples ahead of main sample `i`. Otherwise (-1, 0). It keeps heading for the branch
## for a while after the fork, where the two roads still overlap and the track still counts it
## as on the main loop; it used to turn back to the main line the moment it passed the fork.
func _onto_branch(track: Track, i: int, k: int) -> Vector2i:
	var n := track.main.size()
	for b in track.branches.size():
		if not _take[b]:
			continue
		# Samples past the fork; negative while still approaching it.
		var past := posmod(i - track.branches[b].from + n / 2, n) - n / 2
		if past + k >= 0 and past < Track.FORK_REACH and past > -n / 4:
			return Vector2i(b, past + k)
	return Vector2i(-1, 0)


## The corner radius `k` samples ahead along the way this driver is going: onto a branch it
## means to take, or back onto the main loop past the end of the branch it's on.
## The line and sample k samples ahead on the way this driver is going.
func _ahead(track: Track, state: Dictionary, k: int) -> Array:
	var on: int = state.get("branch", -1)
	var i: int = state.index
	if on >= 0:
		var br := track.branches[on]
		if i + k < br.size():
			return [br, i + k]
		return [track.main, track.main.at(br.to + i + k - br.size())]
	var onto := _onto_branch(track, i, k)
	if onto.x >= 0:
		var br := track.branches[onto.x]
		return [br, br.at(onto.y)]
	return [track.main, track.main.at(i + k)]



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
			var liking: float = LIKES.get(br.kind, {}).get(VehicleDefs.kind(vehicle.def), 0.5)
			_take.append(randf() < lerpf(liking, takes_branch, 0.3))
		if OS.has_environment("DR_ROUTE_LOG"):
			print("  ROUTE %s (%s) lap %d plans %s" % [vehicle.racer_name, vehicle.def.id, lap + 1, _take])
	var speed := maxf(vehicle.speed, 0.0)
	var ahead := int((7.0 + speed * 0.45) / track.step)
	var target_line := line
	var ti := i + ahead
	var on_branch: int = state.get("branch", -1)
	if on_branch >= 0 and not _take[on_branch]:
		# On a branch it had given up on (a reset can land it there), with the main road already
		# out of reach: take the branch after all, not the cliff between the two.
		var m: int = line.main_index[i]
		if line.points[i].distance_to(track.main.points[track.main.nearest(line.points[i], m, 30)]) > (track.main.width[m] + line.width[i]) * 0.5 + 2.0:
			_take[on_branch] = true
	if on_branch >= 0 and not _take[on_branch] and i < 25:
		# Drifted onto the start of a branch it didn't choose (the roads overlap there, and
		# whichever is nearer counts): head back to the main line.
		target_line = track.main
		ti = line.main_index[i] + ahead
	elif on_branch < 0:
		var onto := _onto_branch(track, i, ahead)
		if onto.x >= 0:
			var br := track.branches[onto.x]
			var past := onto.y - ahead
			# Past the fork and not on the branch's road (pushed wide, or in the air when the
			# turn came): let it go and stay on the main line, rather than cut across country.
			if past > 4 and vehicle.global_position.distance_to(br.points[br.nearest(vehicle.global_position, past, 12)]) > br.width[br.at(past)] * 0.5 + 6.0:
				_take[onto.x] = false
			else:
				target_line = br
				ti = onto.y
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
	# Open mountainside: lumpy ground lets go sooner than a road, and there is a drop beside it.
	grip *= 1.0 - 0.22 * float(track.env.get("wild", 0.0))
	var allowed := INF
	var reach := int((speed * 2.0 + 20.0) / track.step)
	var here_y: float = line.points[i].y
	var dirt_grip := vehicle.grip_on(Vehicle.Surface.DIRT)
	for k in range(0, reach, 2):
		var a := _ahead(track, state, k)
		var al: Track.Line = a[0]
		var r: float = al.radius[a[1]]
		# Ice (or powder) at the corner: less grip to turn on and to brake with.
		var on_surf := 1.0
		if al.surfaces.size() > 0:
			on_surf = minf(vehicle.grip_on(al.surfaces[a[1]]) / dirt_grip, 1.0)
		var corner := sqrt(grip * on_surf * g * r)
		# Braking downhill takes longer: gravity pulls along the slope.
		var dist := maxf(k * track.step, 0.1)
		var fall := maxf(here_y - line.points[line.at(i + k)].y, 0.0) / dist
		var decel := maxf(9.0 * on_surf - g * fall, 3.0)
		allowed = minf(allowed, sqrt(corner * corner + 2.0 * decel * dist))
	var top: float = vehicle.def.top_speed * (0.86 + 0.14 * skill) * pace * _top_share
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
	# Going nowhere: shuffling back and forth between trees, or wandering about near the road.
	# The stuck timer drains while it reverses, so this is the backstop.
	var at: int = state.main
	var n: int = race.track.main.size()
	if _progress_at < 0 or posmod(at - _progress_at, n) in range(1, n / 4):
		_progress_at = at
		_no_progress = 0.0
	elif not vehicle.controls_locked:
		_no_progress += delta
		if _no_progress > 10.0:
			_no_progress = 0.0
			_progress_at = -1
			vehicle.reset_to_track()
			return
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
