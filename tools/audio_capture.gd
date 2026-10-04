extends Node

## Records what the game actually plays, one bus at a time, during an autopilot race:
## <dir>/bus_<name>.wav for Tyres, Engines (engines and tyres), SFX (effects, crowd, wind)
## and Master. The speakers stay silent (master turned right down after the recorders).
##   DR_AUTOPILOT=1 DR_NO_MUSIC=1 DR_SHOTS=<dir> godot --path . res://tools/audio_capture.tscn
## DR_CAPTURE_FROM / DR_CAPTURE_SECONDS pick the stretch of race time to record (default 8, 20).

const BUSES := ["Tyres", "Engines", "SFX", "Master"]
var race: Race
var _rec := {}
var _from := 8.0
var _len := 20.0


func _ready() -> void:
	if OS.has_environment("DR_CAPTURE_FROM"):
		_from = float(OS.get_environment("DR_CAPTURE_FROM"))
	if OS.has_environment("DR_CAPTURE_SECONDS"):
		_len = float(OS.get_environment("DR_CAPTURE_SECONDS"))
	race = load("res://scenes/race.tscn").instantiate()
	add_child(race)


func _process(_d: float) -> void:
	if race.race_time >= _from and _rec.is_empty():
		for name in BUSES:
			var bus := AudioServer.get_bus_index(name)
			if bus < 0:
				continue
			var r := AudioEffectRecord.new()
			AudioServer.add_bus_effect(bus, r)
			r.set_recording_active(true)
			_rec[name] = r
		# Silence the speakers without stopping the mix: a limiter last on the master, then -80 dB.
		print("CAPTURE START %.1f" % (Time.get_ticks_msec() / 1000.0))
		var amp := AudioEffectAmplify.new()
		amp.volume_db = -80.0
		AudioServer.add_bus_effect(0, amp)
	if not _rec.is_empty() and race.race_time >= _from + _len:
		for name in _rec:
			var r: AudioEffectRecord = _rec[name]
			r.set_recording_active(false)
			var wav := r.get_recording()
			if wav:
				wav.save_to_wav(OS.get_environment("DR_SHOTS").path_join("bus_%s.wav" % name.to_lower()))
		print("captured ", _rec.keys())
		get_tree().quit()
