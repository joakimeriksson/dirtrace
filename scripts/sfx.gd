extends Node

## Autoload. One-shot sound effects, in priority order:
##   1. a res://audio/sfx/<name>.(wav|ogg) file,
##   2. a gamesynth event generator (GENERATORS): layered, a little different on every
##      trigger, shaped by `power` (how hard) and `distance` (how far from the listener),
##   3. a WAV synthesised here at startup (fallback without the extension).

const SFX_DIR := "res://audio/sfx"
## Event name -> [generator name or res:// model file, preset ("" = default), level in dB].
const GENERATORS := {
	"countdown_tick": ["beep", "", 0.0],
	"countdown_go": ["beep", "Go", 2.0],
	"overheat": ["res://audio/models/overheat_beep.toml", "", 4.0],
	"lap": ["res://audio/models/checkpoint.toml", "", 0.0],
	"boost": ["boost", "Turbo", 0.0],
	"car_hit": ["metal_crash", "Side swipe", 0.0],
	"car_tbone": ["metal_crash", "T-bone", 2.0],
	"rollover": ["metal_crash", "Rollover", 2.0],
	"rock_hit": ["rock_hit", "Boulder", 1.0],
	"pebble": ["rock_hit", "Pebble", -4.0],
	"wall_hit": ["impact", "", 2.0],
	"landing": ["suspension_thud", "", 1.0],
	"landing_rig": ["suspension_thud", "War rig", 2.0],
	"landing_bike": ["suspension_thud", "Bike", 0.0],
	"explosion": ["fuel_blast", "", 19.0],      # the loudest thing in the game, and meant to be
	"wreck": ["fuel_blast", "Tanker", 20.0],
	"firework": ["explosion", "", 2.0],
	"debris": ["debris", "Scrap metal", -1.0],
	"debris_hit": ["impact", "Glancing", -7.0],
	"wheel_bounce": ["suspension_thud", "Bike", -5.0],
	"body_thud": ["suspension_thud", "", -4.0],
	"body_slam": ["metal_crash", "Rollover", -3.0],
	"respawn": ["shield_up", "Autopilot engage", -4.0],
	"splash_water": ["res://audio/models/water_splash.toml", "", -3.0],
	"splash_mud": ["res://audio/models/water_splash.toml", "", -5.0],
	"finish": ["finish", "", -3.0],
}
const RATE := 44100

@export var volume_db := -14.0
## Positional events belong to other vehicles unless the caller says otherwise; seven rivals
## landing and trading paint would otherwise bury the music and the player's own sounds.
@export var others_db := -7.0
## Most effect players alive at once. Past this, other vehicles' positional sounds are dropped;
## the player's own always play.
@export var max_voices := 36

## These go to the Blast bus, which pushes engines and music down while it sounds, and always
## play, however many effects are alive.
const BLASTS := ["explosion", "wreck"]
## A library from before `fuel_blast` still gets a bang.
const OLDER := {"explosion": ["explosion", "", 14.0], "wreck": ["explosion", "Ship destroyed", 16.0]}

var _streams := {}
var _levels := {}   # name -> dB trim for generator streams
var _inputs := {}   # name -> the start inputs its generator takes


func _ready() -> void:
	var dir := DirAccess.open(SFX_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		var name := file.trim_suffix(".import")
		if name.get_extension() in ["wav", "ogg"]:
			_streams[name.get_basename()] = load(SFX_DIR.path_join(name))


func has(name: String) -> bool:
	return _stream_for(name) != null


## DR_SFX_LOG=1 prints every effect as it plays (for checking which sounds fire in a test run).
static var _log := OS.has_environment("DR_SFX_LOG")


func _stream_for(name: String) -> AudioStream:
	if _log:
		print("SFX %.1f %s" % [Time.get_ticks_msec() / 1000.0, name])
	if _streams.has(name):
		return _streams[name]
	var generator := _make_generator(name)
	if generator:
		_streams[name] = generator
		return generator
	var generated := _generate(name)
	if generated:
		_streams[name] = generated
	return generated


func _make_generator(name: String) -> AudioStream:
	if not GENERATORS.has(name) or not ClassDB.class_exists("SoundGenerator"):
		return null
	var spec: Array = GENERATORS[name]
	var source: String = spec[0]
	var gen = ClassDB.class_call_static("SoundGenerator", "from_file" if source.begins_with("res://") else "create", source)
	if (gen == null or gen.get_error() != "") and OLDER.has(name):
		spec = OLDER[name]
		gen = ClassDB.class_call_static("SoundGenerator", "create", spec[0])
	if gen == null or gen.get_error() != "":
		push_warning("Sfx: generator '%s' unavailable: %s" % [source, gen.get_error() if gen else "null"])
		return null
	if spec[1] != "":
		gen.preset = spec[1]
	_levels[name] = float(spec[2])
	_inputs[name] = gen.get_input_names()
	return gen


## Generators are shared between their players; these apply to the next play().
func _shape(name: String, stream: AudioStream, power: float, distance: float) -> void:
	var inputs: PackedStringArray = _inputs.get(name, PackedStringArray())
	if "power" in inputs:
		stream.set_start_input("power", clampf(power, 0.0, 1.0))
	if "distance" in inputs:
		stream.set_start_input("distance", clampf(distance, 0.0, 1.0))


## Non-positional (UI / player-relative). `power` 0..1 shapes a generator's sound.
func play(name: String, pitch := 1.0, db := 0.0, power := 1.0) -> void:
	var stream := _stream_for(name)
	if stream == null:
		return
	_shape(name, stream, power, 0.0)
	db += _levels.get(name, 0.0)
	var p := AudioStreamPlayer.new()
	p.bus = _bus_for(name)
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM  # synthesised streams can't be browser samples
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = volume_db + db
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
	_expire(p, stream)


## Positional, in the 3D world. `unit_size` is the distance at which falloff starts.
func play_at(name: String, position: Vector3, pitch := 1.0, db := 0.0, unit_size := 12.0, power := 1.0, own := false) -> void:
	if get_child_count() >= max_voices and name not in BLASTS:
		return
	var stream := _stream_for(name)
	if stream == null:
		return
	# Godot handles the loudness falloff; the generator handles how distance dulls the sound.
	var camera := get_viewport().get_camera_3d()
	var far := camera.global_position.distance_to(position) / 300.0 if camera else 0.0
	_shape(name, stream, power, far)
	db += _levels.get(name, 0.0) + (0.0 if own else others_db)
	var p := AudioStreamPlayer3D.new()
	p.bus = _bus_for(name)
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM  # synthesised streams can't be browser samples
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = volume_db + db
	p.unit_size = unit_size
	p.max_db = 0.0   # absolute cap: the distance model boosts sounds closer than unit_size, but never past 0 dB
	p.max_distance = 600.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.finished.connect(p.queue_free)
	add_child(p)
	p.global_position = position
	p.play()
	_expire(p, stream)


func _bus_for(name: String) -> StringName:
	return &"Blast" if name in BLASTS and AudioServer.get_bus_index(&"Blast") >= 0 else &"SFX"


## Safety net: players free themselves on `finished`; if a stream never ends, its player is
## still gone shortly after the stream's stated length.
func _expire(player: Node, stream: AudioStream) -> void:
	var length := stream.get_length()
	var life := (length if length > 0.0 else 8.0) + 2.0
	# By id, not by reference: the player has normally freed itself long before this fires.
	var id := player.get_instance_id()
	get_tree().create_timer(life).timeout.connect(func():
		var late := instance_from_id(id)
		if late:
			late.queue_free())


# --- Synthesis ---------------------------------------------------------------------

func _generate(name: String) -> AudioStreamWAV:
	match name:
		"countdown_tick":
			return _tone_blip([660.0], 0.09, 0.45, 40.0)
		"countdown_go":
			return _tone_blip([880.0, 1320.0], 0.35, 0.5, 9.0)
		"lap":
			return _chime([880.0, 1174.7], 0.16, 0.4)
		"finish":
			return _chime([659.3, 880.0, 1318.5, 1760.0], 0.18, 0.45)
		"boost":
			return _whoosh()
		"wall_hit", "landing", "landing_rig", "landing_bike", "explosion", "wreck", "firework", "rollover", "rock_hit", "car_tbone":
			return _impact()
		"car_hit", "debris", "pebble", "debris_hit", "wheel_bounce", "body_thud", "body_slam":
			return _clank()
		"splash_water", "splash_mud":
			return _whoosh()
		"respawn":
			return _chime([587.3, 880.0, 1174.7], 0.06, 0.4)
		"overheat":
			return _tone_blip([440.0], 0.12, 0.45, 20.0)
	return null


## Short decaying sine(s): the countdown lights.
func _tone_blip(freqs: Array, seconds: float, amp: float, decay: float) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for f in freqs:
			v += sin(TAU * f * t)
		var env := exp(-decay * t) * minf(t * 400.0, 1.0)
		out[i] = v / freqs.size() * env * amp
	return _to_wav(out)


## Notes in sequence, each ringing into the next.
func _chime(freqs: Array, step: float, amp: float) -> AudioStreamWAV:
	var seconds := step * freqs.size() + 0.6
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in freqs.size():
		var start := int(RATE * step * k)
		for i in range(start, n):
			var t := float(i - start) / RATE
			out[i] += (sin(TAU * freqs[k] * t) + 0.3 * sin(TAU * freqs[k] * 2.0 * t)) * exp(-5.0 * t) * amp * 0.6
	return _to_wav(out)


## Boost pad: filtered noise with a band sweeping up, over a rising sub tone.
func _whoosh() -> AudioStreamWAV:
	var seconds := 0.8
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var hp_state := 0.0
	var a_hp := 1.0 - exp(-TAU * 250.0 / RATE)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := t / seconds
		var white := randf() * 2.0 - 1.0
		var cutoff := 400.0 + 4000.0 * pow(x, 1.5)
		var a := 1.0 - exp(-TAU * cutoff / RATE)
		lp += a * (white - lp)
		lp2 += a * (lp - lp2)
		hp_state += a_hp * (lp2 - hp_state)
		var noise := (lp2 - hp_state) * 4.0
		var env := minf(t * 40.0, 1.0) * exp(-4.0 * maxf(t - 0.15, 0.0))
		var freq := 70.0 + 110.0 * x
		phase += freq / RATE
		var sub := sin(TAU * phase) * exp(-6.0 * t)
		out[i] = (noise * 0.8 + sub * 0.5) * env
	return _to_wav(out)


## Wall strike: bright crunchy noise burst, inharmonic metallic ring-out, low thud, soft-clipped.
func _impact() -> AudioStreamWAV:
	var seconds := 0.7
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [523.0, 1370.0, 2140.0, 3310.0]
	var amps := [1.0, 0.6, 0.4, 0.25]
	var lp := 0.0
	var hp := 0.0
	var a_hp := 1.0 - exp(-TAU * 900.0 / RATE)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var white := randf() * 2.0 - 1.0
		var cutoff := 1500.0 + 4500.0 * exp(-12.0 * t)
		var a := 1.0 - exp(-TAU * cutoff / RATE)
		lp += a * (white - lp)
		hp += a_hp * (lp - hp)
		var crunch := (lp - hp) * 4.0 * exp(-14.0 * t)
		var ring := 0.0
		for k in partials.size():
			ring += amps[k] * sin(TAU * partials[k] * t * (1.0 + 0.002 * sin(t * 30.0)))
		ring *= 0.35 * exp(-9.0 * t)
		var freq := 110.0 * exp(-9.0 * t) + 42.0
		phase += freq / RATE
		var thud := sin(TAU * phase) * exp(-7.0 * t) * 1.4
		var mixv := (crunch + ring + thud) * minf(t * 600.0, 1.0)
		out[i] = tanh(mixv * 2.4)
	return _to_wav(out)


## Vehicle-to-vehicle contact: short metallic clank.
func _clank() -> AudioStreamWAV:
	var seconds := 0.35
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [820.0, 1650.0, 2470.0, 4100.0]
	var lp := 0.0
	var a := 1.0 - exp(-TAU * 3000.0 / RATE)
	for i in n:
		var t := float(i) / RATE
		var white := randf() * 2.0 - 1.0
		lp += a * (white - lp)
		var ring := 0.0
		for k in partials.size():
			ring += sin(TAU * partials[k] * t) / (k + 1.0)
		out[i] = tanh((lp * 2.0 * exp(-40.0 * t) + ring * 0.5 * exp(-14.0 * t)) * 2.0)
	return _to_wav(out)


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.0001
	for s in samples:
		peak = maxf(peak, absf(s))
	var scale := minf(1.0, 0.9 / peak)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * scale, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav
