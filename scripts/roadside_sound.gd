class_name RoadsideSound
extends Node3D

## A sound standing beside the track: a crowd, or a generator thumping away by a light tower.
## It only plays while the camera is within reach, and it's pitched for Doppler from the camera's
## motion, the same way the vehicles are (EngineAudio.doppler_pitch, the "audio/doppler"
## strength), so you hear it swoop as you drive past. Crowds cheer up as cars come near.

const CHECK := 0.25     ## seconds between "is the camera near enough to play?" checks

var race: Race
var generator := ""
var size := 0.5         ## crowd: a few voices (0) to a packed stand (1)
var rpm := 0.25         ## engine: the fixed revs it idles at
var reach := 220.0
var _player: AudioStreamPlayer3D
var _pb
var _check := 0.0
var _excite := 0.3
var _pitch := 1.0
var _wobble := randf() * TAU


## A sound at `at`, or null without the sound extension. `unit` is Godot's unit_size: how many
## metres away it still plays at full level.
static func make(p_race: Race, at: Vector3, p_generator: String, preset: String, db: float, unit: float, p_reach: float) -> RoadsideSound:
	if not ClassDB.class_exists("SoundGenerator") or OS.has_environment("DR_NO_AMBIENCE"):
		return null
	var gen = ClassDB.class_call_static("SoundGenerator", "create", p_generator)
	if gen == null or gen.get_error() != "":
		return null
	gen.preset = preset
	var s := RoadsideSound.new()
	s.race = p_race
	s.generator = p_generator
	s.reach = p_reach
	s.position = at
	var p := AudioStreamPlayer3D.new()
	p.stream = gen
	p.bus = &"SFX"
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.unit_size = unit
	p.max_distance = p_reach
	p.volume_db = db
	s._player = p
	s.add_child(p)
	return s


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_check -= delta
	if _check <= 0.0:
		_check = CHECK
		var d := cam.global_position.distance_to(global_position)
		if d < reach and not _player.playing:
			_player.play()
			_pb = _player.get_stream_playback()
			if generator == "piston":
				_pb.set_param("engine/external_rpm", 1.0)
			if OS.has_environment("DR_SFX_LOG"):
				print("  SFX %.1f roadside %s on at %s" % [Time.get_ticks_msec() / 1000.0, generator, global_position.snapped(Vector3.ONE)])
		elif d > reach * 1.1 and _player.playing:
			_player.stop()
			_pb = null
			if OS.has_environment("DR_SFX_LOG"):
				print("  SFX %.1f roadside %s off at %s" % [Time.get_ticks_msec() / 1000.0, generator, global_position.snapped(Vector3.ONE)])
	if _pb == null:
		return
	var lis_vel := (cam as ChaseCamera).velocity if cam is ChaseCamera else Vector3.ZERO
	var want := EngineAudio.doppler_pitch(global_position, Vector3.ZERO, cam.global_position, lis_vel, float(Settings.get_value("audio/doppler")))
	_pitch = lerpf(_pitch, want, 1.0 - exp(-12.0 * delta))
	_player.pitch_scale = _pitch
	if generator == "crowd":
		_pb.set_inputs({"size": size, "excitement": _crowd_excitement(delta)})
	elif generator == "piston":
		# A generator under a varying load: the revs breathe a little.
		_wobble += delta * 0.7
		_pb.set_inputs({"rpm": rpm + 0.015 * sin(_wobble), "throttle": 0.3, "load": 0.45})


## Murmuring when the road's empty, roaring as a car goes by, and wild before the start and
## after the finish.
func _crowd_excitement(delta: float) -> float:
	var nearest := INF
	for v in race.vehicles:
		if is_instance_valid(v) and not v.is_wrecked:
			nearest = minf(nearest, v.global_position.distance_to(global_position))
	var want := 0.25 + 0.75 * (1.0 - smoothstep(12.0, 80.0, nearest))
	if not race.started or race.over:
		want = maxf(want, 0.85)
	# Quick to cheer, slow to calm down.
	_excite = lerpf(_excite, want, 1.0 - exp(-(4.0 if want > _excite else 0.8) * delta))
	return _excite


func _exit_tree() -> void:
	# Stop continuous streams before the extension unloads (see the Brusverk README).
	if _player:
		_player.stop()
