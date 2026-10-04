extends Node3D

## Steering response check. Each class is held at a speed, then given a step of steering
## input; prints how fast it turns once settled (deg/s and turn radius), how quickly it gets
## there (time to 63%), how far it overshoots, and how hard it wobbles after. Then the same
## with a keyboard-style tap (full input for 0.15 s).
##   godot --headless --path . res://tools/steer_test.tscn  [DR_ONLY=bike]

const SPEEDS := [12.0, 25.0, 38.0]
const INPUTS := [0.3, 1.0]
var cases: Array = []   ## [def, speed, input]
var ci := 0
var v: Vehicle
var t := 0.0
var samples: Array = []
var heading0 := 0.0


func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	add_child(ground)
	var only := OS.get_environment("DR_ONLY")
	for d in VehicleDefs.ALL:
		if only != "" and d.id != only and not (only == "compare" and d.id in ["buggy", "atv", "bike"]):
			continue
		for s in SPEEDS:
			for inp in INPUTS:
				cases.append([d, s, inp, false])
			cases.append([d, s, 1.0, true])
	_next()


func _next() -> void:
	if v:
		v.queue_free()
	if ci >= cases.size():
		get_tree().quit()
		return
	var c: Array = cases[ci]
	v = Vehicle.new()
	v.def = c[0]
	v.is_player = true
	v.assisted = true
	add_child(v)
	v.global_position = Vector3(0, 0.05, 0)
	v.linear_velocity = Vector3(0, 0, -c[1])
	v._prev_vel = v.linear_velocity   # already moving: not a crash
	v.controls_locked = false
	t = 0.0
	samples.clear()


func _physics_process(delta: float) -> void:
	if v == null or not is_instance_valid(v):
		return
	var c: Array = cases[ci]
	t += delta
	var target: float = c[1]
	# Cruise control: hold the speed.
	v.throttle_in = clampf((target - v.speed) * 0.5 + 0.3, 0.0, 1.0)
	v.brake_in = clampf((v.speed - target - 1.0) * 0.3, 0.0, 1.0)
	var step_at := 3.0
	if c[3]:
		v.steer_in = c[2] if t > step_at and t < step_at + 0.15 else 0.0
	else:
		v.steer_in = c[2] if t > step_at else 0.0
	if t > step_at:
		samples.append([t - step_at, rad_to_deg(v.angular_velocity.y), v.speed, v.global_basis.y.y])
	if t > step_at + 3.0:
		_report(c)
		ci += 1
		_next()


func _report(c: Array) -> void:
	var yaw: Array = samples.map(func(s): return absf(s[1]))
	var steady := 0.0
	var n := 0
	for s in samples:
		if s[0] > 2.0:
			steady += absf(s[1])
			n += 1
	steady /= maxf(n, 1)
	var peak: float = yaw.max()
	var rise := -1.0
	for s in samples:
		if absf(s[1]) >= peak * 0.63:
			rise = s[0]
			break
	var wobble := 0.0
	for i in range(1, samples.size()):
		if samples[i][0] > 1.0:
			wobble += absf(samples[i][1] - samples[i - 1][1])
	var spd: float = samples[-1][2]
	if c[3]:
		var settle := -1.0
		for s in samples:
			if s[0] > 0.2 and absf(s[1]) < 2.0:
				settle = s[0]
				break
		print("%-7s %4.0f m/s  tap 0.15 s     peak %5.1f deg/s  heading change %5.1f deg  back to straight after %.2f s" % [c[0].id, c[1], peak, _heading_change(), settle])
	else:
		var radius := spd / maxf(deg_to_rad(steady), 0.001)
		print("%-7s %4.0f m/s  input %.1f%s  turn %5.1f deg/s (radius %5.0f m)  63%% in %.2f s  overshoot %3.0f%%  wobble %5.1f  speed after %4.1f%s" % [c[0].id, c[1], c[2], "" if not v.is_wrecked else " WRECKED", steady, radius, rise, 100.0 * (peak / maxf(steady, 0.01) - 1.0), wobble, spd, "  FLIPPED" if v.is_wrecked else ""])


func _heading_change() -> float:
	var h := 0.0
	for i in range(1, samples.size()):
		h += samples[i][1] / 120.0
	return absf(h)
