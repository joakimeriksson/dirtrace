extends Node3D

## Screenshots of a track's festival from six fixed viewpoints, then quit:
##   DR_TRACK=<id> DR_SHOTS=<dir> godot --path . res://tools/festival_view.tscn
## Writes <dir>/festival_<track>_<n>.jpg: the grid, an aerial, the stage, a grandstand,
## the camp from the far end, and the fence-line crowd up close.

class StandIn:
	var track: Track
	var terrain: Terrain

var _fest: Festival
var _cam: Camera3D
var _views: Array = []
var _i := 0
var _wait := 0
var _world := StandIn.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_world.track = Track.load_from(Game.track_dir())
	WorldEnv.build(self, _world.track.env)
	_world.terrain = Terrain.new()
	add_child(_world.terrain)
	_world.terrain.load_track(Game.track_dir(), _world.track.info)
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.build(_world)
	_fest = scenery.festival
	_cam = Camera3D.new()
	_cam.far = 6000.0
	_cam.fov = 62.0
	add_child(_cam)
	_cam.current = true
	var h := _fest.half
	var side := float(_fest.cfg.get("stage_side", -1))
	# [from (s, x, height), look at (s, x, height)]
	_views = [
		[Vector3(-46, 0, 2.6), Vector3(40, 0, 3.0)],
		[Vector3(-135, -side * 75, 48), Vector3(5, 0, 2)],
		[Vector3(40, side * (h - 3), 2.2), Vector3(46, side * (h + 38), 5.5)],
		[Vector3(-52, 2, 2.0), Vector3(-50, -side * (h + 13), 2.6)],
		[Vector3(125, side * 85, 34), Vector3(0, 0, 3)],
		[Vector3(-18, h - 4, 1.7), Vector3(6, h + 7, 1.6)],
		[Vector3(-30, h - 1.0, 1.6), Vector3(-26, h + 6, 1.4)],
	]


func _process(_delta: float) -> void:
	if _i >= _views.size():
		get_tree().quit()
		return
	var v: Array = _views[_i]
	var from := _fest._at(v[0].x, v[0].y, v[0].z)
	var to := _fest._at(v[1].x, v[1].y, v[1].z)
	_cam.global_position = from
	_cam.look_at(to, Vector3.UP)
	_world.terrain.follow(from)
	_wait += 1
	if _wait < 40:
		return
	_wait = 0
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(OS.get_environment("DR_SHOTS").path_join("festival_%s_%d.jpg" % [_world.track.id, _i]), 0.88)
	_i += 1
