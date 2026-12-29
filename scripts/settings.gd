extends Node

## Autoload. Player settings: volumes, video, comfort options. Saved in user://settings.cfg.
## Volumes are 0..1 sliders. Music, effects and engines sit at 0.8 by default, which is the
## mix as designed; above that is up to +4 dB of boost. Master tops out at the designed level.

signal changed(key: String)

const PATH := "user://settings.cfg"
const QUALITY := [["Performance", 0.5], ["Balanced", 0.6], ["Sharp", 0.77], ["Native", 1.0]]
const DEFAULTS := {
	"audio/master": 1.0,
	"audio/music": 0.8,
	"audio/effects": 0.8,
	"audio/engines": 0.8,
	"audio/doppler": 1.5,       # Doppler on passing cars: 0 off, 1 real life, more is exaggerated
	"video/fullscreen": false,
	"video/quality": -1,        # -1 = leave the project's render scale alone
	"video/shadows": 2,         # 0 off, 1 low (two cascades, 200 m), 2 high (four, 450 m)
	"video/vsync": true,
	"video/fps_counter": false,
	"game/units": "kmh",        # "kmh" or "mph"
	"game/camera": 0,           # starting camera: 0 chase, 1 far chase, 2 bumper
	"game/rumble": true,
	"game/camera_shake": true,
	"game/show_controls": true,
	"game/minimap": true,
	"game/difficulty": "normal",
	"game/player_name": "",     # for network games
}
const BUSES := {"audio/master": "Master", "audio/music": "Music", "audio/effects": "SFX", "audio/engines": "Engines"}

var _values := {}
var _default_scale := 0.67   ## the project's render scale, for quality "Auto"
var _dirty := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_engines_bus()
	_ensure_tyres_bus()
	_ensure_blast_bus()
	# Eight engines, explosions and music can add up past full scale; catch it before it clips.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)
	_default_scale = get_tree().root.scaling_3d_scale
	# The project setting alone leaves the window on plain bilinear upscaling.
	if not OS.has_feature("web"):
		get_tree().root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		get_tree().root.fsr_sharpness = 0.3
	_values = DEFAULTS.duplicate()
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key in DEFAULTS:
			var parts: PackedStringArray = key.split("/")
			_values[key] = file.get_value(parts[0], parts[1], DEFAULTS[key])
	for key in _values:
		_apply(key)


func get_value(key: String):
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: String, value) -> void:
	if _values.get(key) == value:
		return
	_values[key] = value
	_dirty = true
	_apply(key)
	changed.emit(key)


func reset() -> void:
	for key in DEFAULTS:
		set_value(key, DEFAULTS[key])


func save() -> void:
	if not _dirty:
		return
	var file := ConfigFile.new()
	for key in _values:
		var parts: PackedStringArray = key.split("/")
		file.set_value(parts[0], parts[1], _values[key])
	file.save(PATH)
	_dirty = false


## Index into QUALITY that matches what the game is rendering at right now.
func current_quality() -> int:
	var chosen: int = _values["video/quality"]
	if chosen >= 0:
		return chosen
	var scale := get_tree().root.scaling_3d_scale
	var best := 0
	for i in QUALITY.size():
		if absf(QUALITY[i][1] - scale) < absf(QUALITY[best][1] - scale):
			best = i
	return best


## Engines get their own fader, separate from the other effects.
func _ensure_engines_bus() -> void:
	if AudioServer.get_bus_index("Engines") >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, "Engines")
	AudioServer.set_bus_send(index, "Master")
	# Glue for the pack: one engine (yours, or a rival passing) sits under the threshold, but the
	# whole field bunched at the start adds up to full scale and would hit the master limiter.
	var glue := AudioEffectCompressor.new()
	glue.threshold = -4.0
	glue.ratio = 3.0
	glue.attack_us = 5000.0
	glue.release_ms = 150.0
	AudioServer.add_bus_effect(index, glue)


## Explosions have their own bus, inside the effects fader. While one sounds, engines and music
## duck under it: that room is what makes it big, more than its own level.
func _ensure_blast_bus() -> void:
	if AudioServer.get_bus_index("Blast") >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, "Blast")
	AudioServer.set_bus_send(index, "SFX")
	for ducked in [["Engines", 6.0], ["Music", 5.0]]:
		var bus := AudioServer.get_bus_index(ducked[0])
		if bus < 0:
			continue
		var duck := AudioEffectCompressor.new()
		duck.sidechain = &"Blast"
		duck.threshold = -13.0
		duck.ratio = ducked[1]
		duck.attack_us = 3000.0
		duck.release_ms = 350.0
		AudioServer.add_bus_effect(bus, duck)


## Tyre noise has its own bus with a low-pass. It was 1.5 kHz against the old, bright tyre;
## Brusverk's retuned tyre carries its gravel grain at 0.8-2 kHz, so the cut is now well above that.
const TYRE_CUTOFF_HZ := 4000.0


func _ensure_tyres_bus() -> void:
	if AudioServer.get_bus_index("Tyres") >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, "Tyres")
	AudioServer.set_bus_send(index, "Engines")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = TYRE_CUTOFF_HZ
	lp.resonance = 0.5
	lp.db = AudioEffectFilter.FILTER_24DB
	AudioServer.add_bus_effect(index, lp)


func _apply(key: String) -> void:
	if BUSES.has(key):
		var bus := AudioServer.get_bus_index(BUSES[key])
		if bus < 0:
			return
		var v: float = _values[key]
		var reference := 1.0 if key == "audio/master" else 0.8
		AudioServer.set_bus_mute(bus, v <= 0.001)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pow(v / reference, 2.0), 0.00001)))
		return
	match key:
		"video/fullscreen":
			if OS.has_feature("web") or OS.has_feature("movie") or DisplayServer.get_name() == "headless":
				return
			var want := DisplayServer.WINDOW_MODE_FULLSCREEN if _values[key] else DisplayServer.WINDOW_MODE_WINDOWED
			if DisplayServer.window_get_mode() != want:
				DisplayServer.window_set_mode(want)
		"video/quality":
			var index: int = _values[key]
			get_tree().root.scaling_3d_scale = QUALITY[clampi(index, 0, QUALITY.size() - 1)][1] if index >= 0 else _default_scale
		"video/vsync":
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _values[key] else DisplayServer.VSYNC_DISABLED)
		"video/shadows":
			var scene := get_tree().current_scene if is_inside_tree() else null
			var sun := scene.find_child("Sun", true, false) as DirectionalLight3D if scene else null
			if sun:
				WorldEnv.apply_shadows(sun, _values[key])
		"video/fps_counter":
			var overlay := get_node_or_null("/root/PerfOverlay")
			if overlay:
				overlay.visible = _values[key]


## Speed for the HUD in the chosen units, and their name.
func speed_display(metres_per_second: float) -> int:
	return int(absf(metres_per_second) * (2.237 if _values.get("game/units") == "mph" else 3.6))


func speed_unit() -> String:
	return "MPH" if _values.get("game/units") == "mph" else "KM/H"
