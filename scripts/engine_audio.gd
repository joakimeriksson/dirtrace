class_name EngineAudio
extends Node3D

## Engine and tyre sound for one vehicle, from gamesynth: a `combustion` engine (preset and
## tweaks from the vehicle's class) and the tyre_dirt model. Godot's 3D player adds distance
## and Doppler, so rivals roar past. Silent without the extension.
##
## The combustion generator follows its `throttle` input with rev inertia; until it takes an
## RPM directly (docs/gamesynth_requests.md), we feed it the vehicle's geared RPM as the
## throttle and make its inertia quick, so the revs climb and drop with the gearbox.

@export var master_db := -9.0
@export var tyre_db := -8.0

var _engine: AudioStreamPlayer3D
var _engine_pb
var _tyres: AudioStreamPlayer3D
var _tyres_pb
var _boost_env := 0.0
var _was_on_mud := false
@onready var vehicle: Vehicle = get_parent()


func _ready() -> void:
	if not ClassDB.class_exists("SoundGenerator"):
		set_process(false)
		return
	var spec: Array = vehicle.def.engine
	var gen = ClassDB.class_call_static("SoundGenerator", "create", spec[0])
	if gen and gen.get_error() == "":
		gen.preset = spec[1]
		_engine = _player(gen, master_db + (2.0 if vehicle.is_player else 0.0))
		_engine_pb = _engine.get_stream_playback()
		var tweaks: Dictionary = spec[2]
		for key in tweaks:
			_engine_pb.set_param(key, float(tweaks[key]))
		_engine_pb.set_param("engine/rev_up", 5.0)
		_engine_pb.set_param("engine/rev_down", 4.0)
	var tyre = ClassDB.class_call_static("SoundGenerator", "from_file", "res://audio/models/tyre_dirt.toml")
	if tyre and tyre.get_error() == "":
		_tyres = _player(tyre, tyre_db)
		_tyres_pb = _tyres.get_stream_playback()
		_tyres_pb.set_inputs({"weight": clampf((vehicle.mass - 240.0) / 2400.0, 0.0, 1.0)})
	vehicle.wrecked.connect(func(_r): _set_running(false))
	vehicle.respawned.connect(func(): _set_running(true))


func _player(stream: AudioStream, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.bus = &"Engines" if AudioServer.get_bus_index("Engines") >= 0 else &"SFX"
	p.unit_size = 10.0 if not vehicle.is_player else 18.0
	p.max_db = 3.0
	p.max_distance = 450.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.volume_db = db
	add_child(p)
	p.play()
	return p


func _set_running(on: bool) -> void:
	if _engine:
		if on:
			_engine.play()
			_engine_pb = _engine.get_stream_playback()
		else:
			_engine.stop()
			_engine_pb = null


func _process(delta: float) -> void:
	var v := vehicle
	_boost_env = lerpf(_boost_env, 1.0 if v.boosting else 0.0, minf(delta * 6.0, 1.0))
	if _engine_pb:
		var load := v.throttle_in if not v.controls_locked else v.throttle_in * 0.6
		_engine_pb.set_inputs({"throttle": clampf(v.rpm + 0.08 * _boost_env, 0.0, 1.0), "load": clampf(0.25 + 0.65 * load + 0.3 * _boost_env, 0.0, 1.0)})
		_engine.pitch_scale = 1.0 + 0.04 * _boost_env
	if _tyres_pb:
		var speed := clampf(absf(v.speed) / 40.0, 0.0, 1.0) if v.grounded else 0.0
		var mud := 1.0 if v.surface == Vehicle.Surface.MUD or v.surface == Vehicle.Surface.WATER else 0.0
		var sand := 1.0 if v.surface == Vehicle.Surface.SAND else 0.0
		_tyres_pb.set_inputs({"speed": speed, "slip": v.slip if v.grounded else 0.0, "mud": mud, "sand": sand})
		var on_mud := mud > 0.5 and v.grounded and absf(v.speed) > 6.0
		if on_mud and not _was_on_mud:
			var power := clampf(absf(v.speed) / 30.0, 0.3, 1.0)
			if v.is_player:
				Sfx.play("splash", 1.0, 0.0, power)
			else:
				Sfx.play_at("splash", v.global_position, 1.0, 0.0, 15.0, power)
		_was_on_mud = on_mud


func _exit_tree() -> void:
	# Stop continuous streams before the extension unloads (see gamesynth README).
	for p in [_engine, _tyres]:
		if p:
			p.stop()
