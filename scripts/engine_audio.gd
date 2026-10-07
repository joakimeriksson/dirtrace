class_name EngineAudio
extends Node3D

## Engine and tyre sound for one vehicle, from Brusverk. Godot's 3D player adds distance; the
## Doppler shift is worked out here (see doppler_pitch), so rivals roar past. Silent without
## the extension.
##
## Engine: gamesynth's `piston` (or `combustion`) generator with the class's preset, fed the vehicle's geared RPM
## directly (`engine/external_rpm`), so the revs climb through each gear, drop on the shift and
## bounce off the limiter in the air. Throttle, load, damage and boost shape the sound on top.
## Tyres: the `tyre` generator, fed speed, slip, wheel load and the surface underneath.

@export var master_db := -9.0
@export var tyre_db := -12.0

## Rivals' level by their distance from the camera, instead of Godot's falloff (6 dB per doubling
## of distance, which buried a rival 30 m away 20 dB under your engine, measured with
## tools/mix_test): full level out to RIVAL_NEAR metres, then RIVAL_FALLOFF dB per doubling, and
## faded right out past RIVAL_GONE. RIVAL_LIFT sets one alongside about level with your engine,
## which, 7 m from the chase camera, plays about 10 dB over its base level (+2 dB trim, +7.7 dB
## from Godot's falloff; max_db caps the total, not the gain, so it doesn't bite).
## Measured: a rival 5 m to the side -1 dB against you, 15 m -4, 30 m -7, 60 m -10, 120 m -14.
const RIVAL_NEAR := 10.0
const RIVAL_FALLOFF := 3.5
const RIVAL_LIFT := 8.5
const RIVAL_GONE := 300.0

## Extra tyre level on snow (dB). At the same speed the tyre is quieter on snow than on gravel
## (packed -3 dB, powder -2.6, ice -10, measured with tools/doppler_test DR_GEN=tyre): snow
## and powder are brought up level with gravel; ice stays the hushed one, 4 dB under.
const SNOW_TRIM := {
	Vehicle.Surface.SNOW: 3.0,
	Vehicle.Surface.POWDER: 2.6,
	Vehicle.Surface.ICE: 6.0,
}

## Doppler. Godot's own tracking never picked up the vehicles' motion (tools/doppler_test
## measured no shift at all), and the camera's would make every engine chirp at each cut, so the
## pitch comes from the vehicle's and the camera's velocities instead. Brusverk resamples
## continuous generators by pitch_scale (since its Round 4), shifting the whole sound.
const SPEED_OF_SOUND := 343.0
const DOPPLER_SCALE := 1.5     ## the default strength; the game uses the "audio/doppler" setting
const DOPPLER_LIMIT := 4.0     ## semitones either way

## How wet each surface is: in water and mud the dry tyre sound fades out for wet_tyres.toml.
const WETNESS := {Vehicle.Surface.WATER: 1.0, Vehicle.Surface.MUD: 0.55}

## Vehicle.Surface -> the tyre generator's `surface` input (water sounds like mud). Snow, powder
## and ice aren't listed: they're the separate `snow` input below, which drowns `surface` out.
const SURFACE_INPUT := {
	Vehicle.Surface.DIRT: 0.0,
	Vehicle.Surface.GRAVEL: 0.25,
	Vehicle.Surface.SAND: 0.5,
	Vehicle.Surface.MUD: 0.75,
	Vehicle.Surface.WATER: 0.75,
	Vehicle.Surface.ROCK: 1.0,
}
## Vehicle.Surface -> the tyre's `snow` input: 0 bare ground, 0.33 packed snow, 0.67 powder,
## 1 ice (Brusverk's Round 3).
const SNOW_INPUT := {
	Vehicle.Surface.SNOW: 0.33,
	Vehicle.Surface.POWDER: 0.67,
	Vehicle.Surface.ICE: 1.0,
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
var _snow := 0.0
var _snow_trim := 0.0
var _weight := 0.5
var _was_wet := false
var _doppler := 1.0
var _base_db := {}       ## player -> its level before distance and surface trims
var _dist_db := 0.0      ## rivals: level for the distance from the camera
var _no_doppler := OS.has_environment("DR_NO_DOPPLER")   ## for A/B recordings
var _doppler_range := Vector2(1.0, 1.0)   ## lowest and highest pitch, for DR_DOPPLER_LOG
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
	# Your own engine: Godot's falloff, full level out to 18 m (it sits ~7 m from the chase
	# camera). Rivals: their level is set each frame by rival_level.
	if vehicle.is_player:
		p.unit_size = 18.0
	else:
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.max_db = 3.0
	p.max_distance = 450.0
	# DR_ENGINE_SOLO=player|rivals: hear only one side (for measuring the mix).
	var solo := OS.get_environment("DR_ENGINE_SOLO")
	_base_db[p] = -80.0 if solo != "" and (solo == "player") != vehicle.is_player else db
	p.volume_db = _base_db[p]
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


## A rival's level (dB) at `d` metres from the camera; see RIVAL_NEAR.
static func rival_level(d: float) -> float:
	var db := RIVAL_LIFT - RIVAL_FALLOFF * log(maxf(d, RIVAL_NEAR) / RIVAL_NEAR) / log(2.0)
	return db - 40.0 * smoothstep(RIVAL_GONE * 0.6, RIVAL_GONE, d)


func _set_level(p: AudioStreamPlayer3D, extra: float) -> void:
	if p:
		var base: float = _base_db[p]
		p.volume_db = base if base <= -80.0 else base + extra + _dist_db


## Pitch ratio heard by a listener for a source: (c + listener speed toward the source) over
## (c - source speed toward the listener), exaggerated by DOPPLER_SCALE and limited.
static func doppler_pitch(src_pos: Vector3, src_vel: Vector3, lis_pos: Vector3, lis_vel: Vector3, scale := DOPPLER_SCALE) -> float:
	var to_lis := lis_pos - src_pos
	var d := to_lis.length()
	if d < 0.5:
		return 1.0
	var dir := to_lis / d
	var ratio := (SPEED_OF_SOUND - lis_vel.dot(dir)) / (SPEED_OF_SOUND - src_vel.dot(dir))
	var semis := clampf(12.0 * log(ratio) / log(2.0) * scale, -DOPPLER_LIMIT, DOPPLER_LIMIT)
	return pow(2.0, semis / 12.0)


func _update_doppler(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if not vehicle.is_player:
		_dist_db = rival_level(cam.global_position.distance_to(vehicle.global_position))
	if _no_doppler:
		return
	var lis_vel := (cam as ChaseCamera).velocity if cam is ChaseCamera else Vector3.ZERO
	var want := doppler_pitch(vehicle.global_position, vehicle.linear_velocity, cam.global_position, lis_vel, float(Settings.get_value("audio/doppler")))
	_doppler = lerpf(_doppler, want, 1.0 - exp(-12.0 * delta))
	for p in [_engine, _tyres, _wet]:
		if p:
			p.pitch_scale = _doppler
	_doppler_range = Vector2(minf(_doppler_range.x, _doppler), maxf(_doppler_range.y, _doppler))


func _process(delta: float) -> void:
	_update_doppler(delta)
	_set_level(_engine, 0.0)
	_set_level(_wet, 0.0)
	if _tyres and not _tyres_pb:
		_set_level(_tyres, _snow_trim)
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
		# On snow, `surface` keeps its last bare-ground value: it isn't heard, and it's ready for
		# when the wheels come off the snow.
		if not SNOW_INPUT.has(v.surface):
			_surface = lerpf(_surface, SURFACE_INPUT.get(v.surface, 0.0), minf(delta * 6.0, 1.0))
		_snow = lerpf(_snow, SNOW_INPUT.get(v.surface, 0.0), minf(delta * 6.0, 1.0))
		_snow_trim = lerpf(_snow_trim, SNOW_TRIM.get(v.surface, 0.0), minf(delta * 6.0, 1.0))
		_set_level(_tyres, _snow_trim)
		_wetness = lerpf(_wetness, WETNESS.get(v.surface, 0.0) if v.grounded else _wetness, minf(delta * 4.0, 1.0))
		var dry := 1.0 - _wetness
		_tyres_pb.set_inputs({
			"speed": (clampf(absf(v.speed) / 40.0, 0.0, 1.0) if v.grounded else 0.0) * dry,
			"slip": (v.slip if v.grounded else 0.0) * dry,
			"load": clampf(_weight * 0.6 + 0.4 * load * 0.5, 0.0, 1.0),
			"surface": _surface,
			"snow": _snow,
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
	if OS.has_environment("DR_DOPPLER_LOG"):
		print("DOPPLER %s %s: %+.2f .. %+.2f semitones" % [vehicle.racer_name, "(you)" if vehicle.is_player else "", 12.0 * log(_doppler_range.x) / log(2.0), 12.0 * log(_doppler_range.y) / log(2.0)])
	# Stop continuous streams before the extension unloads (see gamesynth README).
	for p in [_engine, _tyres, _wet]:
		if p:
			p.stop()
