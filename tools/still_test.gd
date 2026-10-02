extends Node3D

## Stability check: what moves when nothing should?
## Holds a race on the grid (countdown frozen) and
##  1. logs how far each vehicle creeps or shakes over ten seconds,
##  2. saves bursts of frames from fixed cameras (DR_SHOTS=<dir>): identical frames = stable,
##  3. saves frames with the terrain grid stepped as if the camera were driving past, seen from
##     a fixed camera: the ground and mountains should not change shape.
## tools/still_diff.py turns the frames into heat maps of what moved.
##   DR_SHOTS=<dir> DR_NO_MUSIC=1 godot --path . res://tools/still_test.tscn

var race: Race
var cam: Camera3D
var t := 0.0
var _start := {}
var _peak := {}
var _plan: Array = []    ## [[label, camera transform, kind]]
var _view := -1
var _frame := 0
var _wait := 0
var _logged := false
var _follow_from := Vector3.ZERO


func _ready() -> void:
	race = load("res://scenes/race.tscn").instantiate()
	add_child(race)
	race.hud.visible = false
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.near = 0.15
	cam.fov = 60.0
	add_child(cam)


func _physics_process(delta: float) -> void:
	race._countdown = 100.0
	t += delta
	if t > 3.0 and _start.is_empty():
		for v in race.vehicles:
			_start[v] = v.global_transform
			_peak[v] = 0.0
	if not _start.is_empty():
		for v in race.vehicles:
			_peak[v] = maxf(_peak[v], v.linear_velocity.length())
	if t > 13.0 and not _logged:
		_logged = true
		for v in race.vehicles:
			var a: Transform3D = _start[v]
			var b := v.global_transform
			var turn := rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))
			print("REST %-14s %-5s moved %.3f m  turned %.2f deg  peak speed %.3f m/s" % [v.racer_name, v.def.id, a.origin.distance_to(b.origin), turn, _peak[v]])
		_make_plan()


func _make_plan() -> void:
	var p := race.player.global_position
	var f := race.track.main.frame(0)
	var fwd := -f.basis.z
	var right := f.basis.x
	var chase := race.camera.global_transform
	_plan = [
		["chase", chase, "still"],
		["grid_side", _look(p + right * 14.0 + Vector3.UP * 2.0 - fwd * 6.0, p - fwd * 8.0 + Vector3.UP * 0.8), "still"],
		["grid_close", _look(p + right * 5.0 + Vector3.UP * 1.2 + fwd * 4.0, p + Vector3.UP * 0.6), "still"],
		["scenery", _look(f.origin - fwd * 60.0 + Vector3.UP * 6.0, f.origin + fwd * 40.0 + Vector3.UP * 4.0), "still"],
		["far", _look(f.origin + Vector3.UP * 30.0, f.origin + fwd * 600.0 + Vector3.UP * 80.0), "still"],
		["swim_near", _look(f.origin + fwd * 30.0 + Vector3.UP * 2.2, f.origin + fwd * 90.0), "swim"],
		["swim_mid", _look(f.origin + fwd * 30.0 + Vector3.UP * 12.0, f.origin + fwd * 300.0 + Vector3.UP * 10.0), "swim"],
		["swim_far", _look(f.origin + Vector3.UP * 40.0, f.origin + fwd * 900.0 + right * 500.0 + Vector3.UP * 120.0), "swim"],
	]
	_view = 0
	_frame = 0
	_wait = 0
	cam.current = true


static func _look(from: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(at - from, Vector3.UP), from)


func _process(_delta: float) -> void:
	if _view < 0:
		return
	if _view >= _plan.size():
		get_tree().quit()
		return
	var view: Array = _plan[_view]
	cam.global_transform = view[1]
	if view[2] == "swim":
		# The grid as it would be with the camera 0, 8, 16... m further along; the picture is
		# still taken from the same place.
		var step := float(_frame) * 8.0
		race.terrain.follow(cam.global_position + Vector3(step, 0.0, -step * 0.5))
	else:
		race.terrain.follow(cam.global_position)
	_wait += 1
	if _wait < 14:
		return
	_wait = 0
	var dir := OS.get_environment("DR_SHOTS")
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%d.png" % [view[0], _frame]))
	_frame += 1
	if _frame >= 6:
		_frame = 0
		_view += 1
