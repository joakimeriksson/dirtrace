extends Node3D

## Turntable screenshots of each vehicle model in the game's lighting:
##   DR_SHOTS=<dir> godot --path . res://tools/model_view.tscn
## Writes <dir>/model_<id>_<n>.jpg from four angles, then quits. DR_ONLY=<id> for one.

var _defs: Array = VehicleDefs.ALL
var _i := 0
var _angle := 0
var _wait := 0
var _v: Vehicle
var _cam: Camera3D


func _ready() -> void:
	if OS.has_environment("DR_ONLY"):
		_defs = [VehicleDefs.by_id(OS.get_environment("DR_ONLY"))]
	WorldEnv.build(self)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = load("res://assets/textures/red_sand/diff.jpg")
	gm.uv1_scale = Vector3(12, 12, 12)
	ground.material_override = gm
	add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	_cam.current = true
	_spawn()


func _spawn() -> void:
	if _v:
		_v.queue_free()
	var d: Dictionary = _defs[_i]
	_v = Vehicle.new()
	_v.def = d
	_v.paint = d.paint
	_v.freeze = true
	add_child(_v)
	_v.set_physics_process(false)
	_v.position = Vector3.ZERO


func _process(_delta: float) -> void:
	_wait += 1
	var d: Dictionary = _defs[_i]
	var a := TAU * _angle / 4.0 + 0.6
	var dist: float = d.box.z * 1.5 + 2.5
	_cam.global_position = Vector3(sin(a) * dist, 1.0 + d.box.z * 0.25, cos(a) * dist)
	_cam.look_at(Vector3(0, d.box.y * 0.6, 0), Vector3.UP)
	if _wait < 20:
		return
	_wait = 0
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(OS.get_environment("DR_SHOTS").path_join("model_%s_%d.jpg" % [d.id, _angle]), 0.9)
	_angle += 1
	if _angle >= 4:
		_angle = 0
		_i += 1
		if _i >= _defs.size():
			get_tree().quit()
			return
		_spawn()
