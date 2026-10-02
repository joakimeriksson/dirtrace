extends Node

## Motion audit: runs a race on autopilot and measures what shakes.
## Per rendered frame it records where the camera and the watched vehicle are drawn, and reports
##  - how evenly the camera moves from frame to frame (judder),
##  - how much the camera's aim and the vehicle's body shake (rad/s^2, high-frequency part),
##  - how often the AI flips its steering, how much the bike lean and wheel heights jump.
##   DR_AUTOPILOT=1 DR_NO_MUSIC=1 [DR_VEHICLE=bike] godot --path . res://tools/motion_audit.tscn

var race: Race
var t := 0.0
var _cam_pos: Array = []
var _cam_raw: Array = []
var _dt: Array = []
var _aim: Array = []
var _body_up: Array = []
var _lean: Array = []
var _steer: Array = []
var _wheel: Array = []
var _speed: Array = []
var _tick := 0
var _tick_lean: Array = []
var _tick_steer_in: Array = []
var _tick_wheel: Array = []
var _prev_w := Vector3.INF
var _acc := Vector3.ZERO
var _acc_n := 0
var _thr_travel := 0.0
var _prev_thr := 0.0
var _prev_brk := 0.0
var _air := 0


func _ready() -> void:
	race = load("res://scenes/race.tscn").instantiate()
	add_child(race)
	race.hud.visible = false


func _physics_process(_delta: float) -> void:
	if not race.started or race.player.is_wrecked:
		return
	var v := race.player
	_tick_lean.append(v._lean)
	_tick_steer_in.append(v.steer_in)
	_tick_wheel.append(float(v.wheels[0].length))
	# Angular acceleration about the body's own axes: which way is it shaking?
	var w := v.global_basis.inverse() * v.angular_velocity
	if _prev_w != Vector3.INF:
		var a := (w - _prev_w) * float(Engine.physics_ticks_per_second)
		_acc += a.abs()
		_acc_n += 1
		_thr_travel += absf(v.throttle_in - _prev_thr) + absf(v.brake_in - _prev_brk)
		if not v.grounded:
			_air += 1
	_prev_w = w
	_prev_thr = v.throttle_in
	_prev_brk = v.brake_in


func _process(delta: float) -> void:
	if not race.started:
		return
	t += delta
	var v := race.player
	if t > 3.0 and not v.is_wrecked:
		var cam := race.camera
		_cam_pos.append(cam.get_global_transform_interpolated().origin)
		_cam_raw.append(cam.global_position)
		_aim.append(-cam.get_global_transform_interpolated().basis.z)
		_body_up.append(v.get_global_transform_interpolated().basis.y)
		_speed.append(v.linear_velocity.length())
		_dt.append(delta)
	if t > float(OS.get_environment("DR_AUDIT_SECONDS") if OS.has_environment("DR_AUDIT_SECONDS") else "45"):
		_report()
		get_tree().quit()


## Relative unevenness of per-frame travel: 0 = perfectly even motion.
func _judder(pos: Array) -> float:
	var sum := 0.0
	var n := 0
	for i in range(2, pos.size()):
		var a: float = (pos[i - 1] as Vector3).distance_to(pos[i - 2]) / maxf(_dt[i - 1], 0.0001)
		var b: float = (pos[i] as Vector3).distance_to(pos[i - 1]) / maxf(_dt[i], 0.0001)
		if a > 5.0 and b > 5.0:
			sum += absf(b - a) / ((a + b) * 0.5)
			n += 1
	return sum / maxf(n, 1)


## Typical angular acceleration of a direction (rad/s^2): how hard it shakes. The median, so
## a wreck or a respawn (one big swing) doesn't count as shaking.
func _shake(dirs: Array) -> float:
	var vals: Array[float] = []
	for i in range(2, dirs.size()):
		var w0: float = (dirs[i - 1] as Vector3).angle_to(dirs[i - 2]) / maxf(_dt[i - 1], 0.0001)
		var w1: float = (dirs[i] as Vector3).angle_to(dirs[i - 1]) / maxf(_dt[i], 0.0001)
		vals.append(absf(w1 - w0) / maxf(_dt[i], 0.0001))
	vals.sort()
	return vals[vals.size() / 2] if not vals.is_empty() else 0.0


func _jump(vals: Array, per_second: float) -> float:
	var sum := 0.0
	for i in range(1, vals.size()):
		sum += absf(float(vals[i]) - float(vals[i - 1]))
	return sum / maxf(vals.size() - 1, 1) * per_second


func _report() -> void:
	var flips := 0
	for i in range(1, _tick_steer_in.size()):
		if signf(_tick_steer_in[i]) != signf(_tick_steer_in[i - 1]) and absf(_tick_steer_in[i] - _tick_steer_in[i - 1]) > 0.3:
			flips += 1
	var ticks := float(Engine.physics_ticks_per_second)
	var fps := _dt.size() / maxf(t - 3.0, 0.1)
	print("AUDIT %s  frames=%d  fps=%.0f" % [race.player.def.id, _dt.size(), fps])
	print("AUDIT camera judder (0 = even): drawn %.3f   tick position %.3f" % [_judder(_cam_pos), _judder(_cam_raw)])
	print("AUDIT camera aim shake %.2f rad/s2   body shake %.2f rad/s2" % [_shake(_aim), _shake(_body_up)])
	var a := _acc / maxf(_acc_n, 1)
	print("AUDIT body angular accel (rad/s2): pitch %.1f  yaw %.1f  roll %.1f   pedal travel %.2f /s   airborne %.0f%%" % [a.x, a.y, a.z, _thr_travel / maxf(_acc_n / ticks, 0.1), 100.0 * _air / maxf(_acc_n, 1)])
	print("AUDIT steering flips %.1f /s   steer travel %.2f /s   lean travel %.2f rad/s   wheel travel %.2f m/s" % [flips / maxf(_tick_steer_in.size() / ticks, 0.1), _jump(_tick_steer_in, ticks), _jump(_tick_lean, ticks), _jump(_tick_wheel, ticks)])
