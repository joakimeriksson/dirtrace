extends Node

## Autoload: cross-scene state and the flow Title -> Garage -> Race -> Results -> Title.
## DR_VEHICLE=<buggy|rig|bike> and DR_AUTOPILOT=1 env vars drive headless runs.

const TITLE := "DIRTRACE"
const LAPS := 3

## The tracks, in menu order (folders under res://tracks, baked by tools/track/bake_track.py).
const TRACKS := ["rustback", "thunderhead", "sludge"]

var track_id := "rustback"
var vehicle_id := "buggy"
var paint_index := 0
var attract := false
var last_result := {}


func _ready() -> void:
	_fit_window_to_screen()
	for id in Input.get_connected_joypads():
		_log_pad(id, true)
	Input.joy_connection_changed.connect(_log_pad)
	if OS.has_environment("DR_TRACK"):
		track_id = OS.get_environment("DR_TRACK")
	if OS.has_environment("DR_VEHICLE"):
		vehicle_id = OS.get_environment("DR_VEHICLE")


## The project window is 1920x1080 pixels, which on a Retina display is a 960x540-point
## window with a HUD too small to read. Grow it to most of the screen, keeping 16:9.
func _fit_window_to_screen() -> void:
	if OS.has_feature("web") or OS.has_feature("movie") or DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	if window.mode != Window.MODE_WINDOWED or DisplayServer.screen_get_scale() < 1.5:
		return
	var usable := DisplayServer.screen_get_usable_rect()
	var height := int(minf(usable.size.y * 0.9, usable.size.x * 0.9 * 9.0 / 16.0))
	var size := Vector2i(height * 16 / 9, height)
	if size.x <= window.size.x:
		return
	window.size = size
	window.position = usable.position + (usable.size - size) / 2


func _log_pad(id: int, connected: bool) -> void:
	print("Pad %d %s: %s (known mapping: %s, guid %s)" % [id, "connected" if connected else "disconnected", Input.get_joy_name(id), Input.is_joy_known(id), Input.get_joy_guid(id)])


## Every pad button press goes to the log, with the actions it triggers, so control problems
## can be read off a play session.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		var actions := []
		for a in InputMap.get_actions():
			if not String(a).begins_with("ui_text") and event.is_action(a):
				actions.append(a)
		print("Pad button %d -> %s" % [event.button_index, actions])


func track_dir(id := "") -> String:
	return "res://tracks/" + (track_id if id == "" else id)


func start_race(id: String) -> void:
	vehicle_id = id
	attract = false
	last_result = {}
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func to_title() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/title.tscn")


var open_garage := false   ## the title screen should skip straight to the garage


func to_garage() -> void:
	open_garage = true
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/title.tscn")


var _shot_t := 0.0
var _shot_n := 0


## DR_SHOTS=<dir>: save a screenshot every DR_SHOT_EVERY seconds (for checking the look).
func _process(delta: float) -> void:
	if not OS.has_environment("DR_SHOTS"):
		return
	_shot_t += delta
	var every := float(OS.get_environment("DR_SHOT_EVERY")) if OS.has_environment("DR_SHOT_EVERY") else 5.0
	if _shot_t >= every:
		_shot_t = 0.0
		_shot_n += 1
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_jpg(OS.get_environment("DR_SHOTS").path_join("shot_%03d.jpg" % _shot_n), 0.85)


static var _demo_stopped := false


## Leave the demo for good this session (the player pressed a button).
static func stop_demo() -> void:
	_demo_stopped = true


static func autopilot() -> bool:
	return (OS.has_environment("DR_AUTOPILOT") and not _demo_stopped) or demo()


## DR_DEMO=1: a hands-off showcase. Every racer is AI, the camera hops between them, and the
## race restarts when it ends.
static func demo() -> bool:
	return OS.has_environment("DR_DEMO") and not _demo_stopped
