extends Node

## The air around the player, from Brusverk: open desert wind (a blizzard on a snow track) that
## rises with speed, a howling
## canyon wind that takes over when walls close in on both sides, and the festival crowd with
## its air horns around the start line. Does nothing without the extension.

const CROWD_REACH := 260.0    ## metres from the start line where the crowd fades out

var race: Race
var _desert
var _canyon
var _crowd
var _desert_player: AudioStreamPlayer
var _canyon_player: AudioStreamPlayer
var _crowd_player: AudioStreamPlayer
var _enclosed := 0.0
var _wind_db := -15.0
var _last: AudioStreamPlayer


func setup(p_race: Race) -> void:
	race = p_race
	if not ClassDB.class_exists("SoundGenerator") or OS.has_environment("DR_NO_AMBIENCE"):
		set_process(false)
		return
	_desert = _start("wind", "Blizzard" if race.terrain.snowy else "Desert", -15.0)
	# Brusverk's reworked Blizzard is about 2.7 dB louder than the desert wind at the same strength.
	_wind_db = -17.5 if race.terrain.snowy else -15.0
	_desert_player = _last
	_canyon = _start("wind", "Canyon", -80.0)
	_canyon_player = _last
	_crowd = _start("crowd", "Festival", -80.0)
	_crowd_player = _last


func _start(generator: String, preset: String, db: float):
	var gen = ClassDB.class_call_static("SoundGenerator", "create", generator)
	if gen == null or gen.get_error() != "":
		_last = null
		return null
	gen.preset = preset
	if generator == "wind":
		# The presets' hiss is white noise above 3.5 kHz, rising with speed: over a whole race it
		# sounds like rain on a plastic roof. Keep only the howl and the low rumble.
		gen.set_param("hiss/level", 0.0)
		gen.set_param("whistle/level", minf(gen.get_param("whistle/level"), 0.25))
	var p := AudioStreamPlayer.new()
	p.stream = gen
	p.bus = &"SFX"
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.volume_db = db
	add_child(p)
	p.play()
	_last = p
	return p.get_stream_playback()


func _process(delta: float) -> void:
	var v := race.player
	if v == null:
		return
	var speed := clampf(absf(v.speed) / v.max_speed, 0.0, 1.0)
	# Canyon: the ground 25 m out on both sides stands well above the vehicle.
	var right := v.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var p := v.global_position
	var l := race.terrain.height_at(p.x - right.x * 25.0, p.z - right.z * 25.0) - p.y
	var r := race.terrain.height_at(p.x + right.x * 25.0, p.z + right.z * 25.0) - p.y
	var walls := clampf((minf(l, r) - 4.0) / 14.0, 0.0, 1.0)
	_enclosed = lerpf(_enclosed, walls, minf(delta * 1.5, 1.0))
	var airborne := 0.2 if not v.grounded else 0.0
	if _desert:
		_desert.set_inputs({"strength": 0.25 + 0.6 * speed + airborne, "gustiness": 0.6 if not v.grounded else 0.35})
		_desert_player.volume_db = _wind_db + linear_to_db(maxf(1.0 - _enclosed * 0.85, 0.001))
	if _canyon:
		_canyon.set_inputs({"strength": 0.35 + 0.6 * speed, "gustiness": 0.5})
		_canyon_player.volume_db = -14.0 + linear_to_db(maxf(_enclosed, 0.001))
	if _crowd:
		var start: Vector3 = race.track.main.points[0]
		var near := clampf(1.0 - p.distance_to(start) / CROWD_REACH, 0.0, 1.0)
		var excited := 1.0 if not race.started or race.over else 0.6
		_crowd.set_inputs({"size": 0.8, "excitement": excited})
		_crowd_player.volume_db = -18.0 + linear_to_db(maxf(near * near, 0.001))


func _exit_tree() -> void:
	for c in get_children():
		if c is AudioStreamPlayer:
			c.stop()
