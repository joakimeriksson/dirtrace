class_name EngineAudio
extends Node3D

## Engine and tyre sound for one vehicle, from gamesynth. Godot's 3D player adds distance and
## Doppler, so rivals roar past. Silent without the extension.
##
## Engine: gamesynth's `piston` (or `combustion`) generator with the class's preset, fed the vehicle's geared RPM
## directly (`engine/external_rpm`), so the revs climb through each gear, drop on the shift and
## bounce off the limiter in the air. Throttle, load, damage and boost shape the sound on top.
## Tyres: the `tyre` generator, fed speed, slip, wheel load and the surface underneath.

@export var master_db := -9.0
@export var tyre_db := -12.0

const TYRE_TWEAKS := {"gravel/crunch": 0.2, "gravel/stones": 0.0, "gravel/hz": 1200.0, "slide/level": 0.45}
## How wet each surface is: in water and mud the dry tyre sound fades out for wet_tyres.toml.
const WETNESS := {Vehicle.Surface.WATER: 1.0, Vehicle.Surface.MUD: 0.55}

## Vehicle.Surface -> the tyre generator's `surface` input (water sounds like mud).
const SURFACE_INPUT := {
	Vehicle.Surface.DIRT: 0.0,
	Vehicle.Surface.GRAVEL: 0.25,
	Vehicle.Surface.SAND: 0.5,
	Vehicle.Surface.MUD: 0.75,
	Vehicle.Surface.WATER: 0.75,
	Vehicle.Surface.ROCK: 1.0,
}

var _engine: AudioStreamPlayer3D
var _engine_pb
var _tyres: AudioStreamPlayer3D
var _tyres_pb
var _wet: AudioStreamPlayer3D
var _wet_pb
var _wetness := 0.0
var _boost_env := 0.0
var _surface := 0.0
var _weight := 0.5
var _was_wet := false
@onready var vehicle: Vehicle = get_parent()


func _ready() -> void:
	if not ClassDB.class_exists("SoundGenerator"):
		set_process(false)
		return
	_weight = clampf((vehicle.mass - 240.0) / 2400.0, 0.0, 1.0)
	var spec: Array = vehicle.def.engine
	var gen = ClassDB.class_call_static("SoundGenerator", "create", spec[0])
	if gen and gen.get_error() == "":
		gen.preset = spec[1]
		var trim: float = spec[3] if spec.size() > 3 else 0.0
		_engine = _player(gen, master_db + trim + (2.0 if vehicle.is_player else 0.0))
		_engine_pb = _engine.get_stream_playback()
		_engine_pb.set_param("engine/external_rpm", 1.0)
		var tweaks: Dictionary = spec[2]
		for key in tweaks:
			_engine_pb.set_param(key, float(tweaks[key]))
	var tyre = ClassDB.class_call_static("SoundGenerator", "create", "tyre")
	if tyre and tyre.get_error() == "":
		tyre.preset = "Knobbly"
		_tyres = _player(tyre, tyre_db, &"Tyres")
		_tyres_pb = _tyres.get_stream_playback()
		# The preset's gravel layers (sharp ~4 kHz stone ticks and crunch) read as rain or a
		# crackling fire over a whole race; keep a little texture, much darker and quieter.
		for key in TYRE_TWEAKS:
			_tyres_pb.set_param(key, TYRE_TWEAKS[key])
	var wet = ClassDB.class_call_static("SoundGenerator", "from_file", "res://audio/models/wet_tyres.toml")
	if wet and wet.get_error() == "":
		_wet = _player(wet, tyre_db + 2.0, &"Tyres")
		_wet_pb = _wet.get_stream_playback()
	vehicle.wrecked.connect(func(_r): _set_running(false))
	vehicle.respawned.connect(func(): _set_running(true))


func _player(stream: AudioStream, db: float, bus := &"Engines") -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"SFX"
	p.unit_size = 10.0 if not vehicle.is_player else 18.0
	p.max_db = 3.0
	p.max_distance = 450.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.volume_db = db
	add_child(p)
	p.play()
	return p


func _set_running(on: bool) -> void:
	if _engine == null:
		return
	if on:
		_engine.play()
		_engine_pb = _engine.get_stream_playback()
		_engine_pb.set_param("engine/external_rpm", 1.0)
		var tweaks: Dictionary = vehicle.def.engine[2]
		for key in tweaks:
			_engine_pb.set_param(key, float(tweaks[key]))
	else:
		_engine.stop()
		_engine_pb = null


func _process(delta: float) -> void:
	var v := vehicle
	_boost_env = lerpf(_boost_env, 1.0 if v.boosting else 0.0, minf(delta * 6.0, 1.0))
	if _engine_pb:
		var throttle := v.throttle_in
		_engine_pb.set_inputs({
			"rpm": v.rpm,
			"throttle": throttle,
			"load": clampf(0.25 + 0.65 * throttle * (1.0 if v.grounded else 0.4), 0.0, 1.0),
			"damage": maxf(v.damage, (v.heat - 0.7) * 2.0),   # a cooking engine starts to miss
			"boost": _boost_env,
		})
	if _tyres_pb:
		var load := 0.0
		var on_ground := 0
		for w in v.wheels:
			if w.contact:
				load += float(w.load)
				on_ground += 1
		load = load / maxf(on_ground, 1) if on_ground > 0 else 0.0
		_surface = lerpf(_surface, SURFACE_INPUT.get(v.surface, 0.0), minf(delta * 6.0, 1.0))
		_wetness = lerpf(_wetness, WETNESS.get(v.surface, 0.0) if v.grounded else _wetness, minf(delta * 4.0, 1.0))
		var dry := 1.0 - _wetness
		_tyres_pb.set_inputs({
			"speed": (clampf(absf(v.speed) / 40.0, 0.0, 1.0) if v.grounded else 0.0) * dry,
			"slip": (v.slip if v.grounded else 0.0) * dry,
			"load": clampf(_weight * 0.6 + 0.4 * load * 0.5, 0.0, 1.0),
			"surface": _surface,
		})
	if _wet_pb:
		_wet_pb.set_inputs({
			"speed": clampf(absf(v.speed) / 40.0, 0.0, 1.0) if v.grounded else 0.0,
			"water": _wetness,
			"slip": v.slip,
		})
	# A splash going into mud or water.
	var wet := v.grounded and absf(v.speed) > 6.0 and (v.surface == Vehicle.Surface.MUD or v.surface == Vehicle.Surface.WATER)
	if wet and not _was_wet:
		var name := "splash_water" if v.surface == Vehicle.Surface.WATER else "splash_mud"
		var power := clampf(absf(v.speed) / 40.0, 0.2, 0.7)
		if v.is_player:
			Sfx.play(name, 0.8 if name == "splash_mud" else 1.0, 0.0, power)
		else:
			Sfx.play_at(name, v.global_position, 0.8, -4.0, 8.0, power)
	_was_wet = wet


func _exit_tree() -> void:
	# Stop continuous streams before the extension unloads (see gamesynth README).
	for p in [_engine, _tyres, _wet]:
		if p:
			p.stop()
