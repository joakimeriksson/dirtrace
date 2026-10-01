extends Node

## Desert wind around the player, rising with speed and gusting on the exposed ridges.
## Does nothing without gamesynth.

var race: Race
var _wind


func setup(p_race: Race) -> void:
	race = p_race
	if not ClassDB.class_exists("SoundGenerator") or OS.has_environment("DR_NO_AMBIENCE"):
		set_process(false)
		return
	var gen = ClassDB.class_call_static("SoundGenerator", "create", "wind")
	if gen == null or gen.get_error() != "":
		set_process(false)
		return
	gen.preset = "Desert"
	var p := AudioStreamPlayer.new()
	p.stream = gen
	p.bus = &"SFX"
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.volume_db = -15.0
	add_child(p)
	p.play()
	_wind = p.get_stream_playback()


func _process(_delta: float) -> void:
	var v := race.player
	if v == null or _wind == null:
		return
	var speed := clampf(absf(v.speed) / v.max_speed, 0.0, 1.0)
	_wind.set_inputs({"strength": 0.25 + 0.6 * speed + (0.2 if not v.grounded else 0.0), "gustiness": 0.6 if not v.grounded else 0.35})


func _exit_tree() -> void:
	for c in get_children():
		if c is AudioStreamPlayer:
			c.stop()
