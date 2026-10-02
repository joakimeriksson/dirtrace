extends Node3D

## Terrain stability check: a fixed camera looks at the far mountains while the terrain grid
## is moved by a few snap steps (as it does when you drive). Saves one frame per step to
## DR_SHOTS; a stable terrain gives near-identical frames.

var terrain: Terrain
var cam: Camera3D
var _step := 0
var _wait := 0


func _ready() -> void:
	WorldEnv.build(self)
	var track := Track.load_from(Game.track_dir())
	terrain = Terrain.new()
	add_child(terrain)
	terrain.load_track(Game.track_dir(), track.info)
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.fov = 50.0
	add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 80, 300)
	cam.look_at(Vector3(-900, 120, -1400), Vector3.UP)


func _process(_d: float) -> void:
	terrain.follow(cam.global_position + Vector3(_step * 8.0, 0, -_step * 8.0))
	_wait += 1
	if _wait < 12:
		return
	_wait = 0
	get_viewport().get_texture().get_image().save_png(OS.get_environment("DR_SHOTS").path_join("swim_%d.png" % _step))
	_step += 1
	if _step > 4:
		get_tree().quit()
