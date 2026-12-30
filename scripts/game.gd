extends Node

## Autoload: cross-scene state and the flow Title -> Garage -> Race -> Results -> Title.
## DR_VEHICLE=<buggy|rig|bike> and DR_AUTOPILOT=1 env vars drive headless runs.

const TITLE := "DIRTRACE"
const LAPS := 3

## The tracks, in menu order (folders under res://tracks, baked by tools/track/bake_track.py).
const TRACKS := ["rustback", "thunderhead", "sludge", "frostbite", "skyfire"]

## Difficulty: how fast and bold the rivals are, and how much the field adapts to you.
##   skill     the rivals' pace, picked per rival from this range (1.0 is flat out); mostly how
##             hard they dare to corner
##   top       their top speed, as a share of what their machine can do
##   boost     how close to blowing up they run their boost (1.0 as bold as they get)
##   ease      up to this much slower when well ahead of you (catch-up)
##   push      up to this much faster when well behind you (keeps them in your mirrors)
##   from/full metres of gap where catch-up starts and where it reaches full strength
const DIFFICULTIES := {
	"easy": {"name": "EASY", "skill": [0.55, 0.68], "top": 0.9, "boost": 0.4, "ease": 0.25, "push": 0.0, "from": 20.0, "full": 160.0},
	"normal": {"name": "NORMAL", "skill": [0.76, 0.88], "top": 0.97, "boost": 0.75, "ease": 0.12, "push": 0.03, "from": 35.0, "full": 220.0},
	"hard": {"name": "HARD", "skill": [0.9, 1.0], "boost": 1.0, "ease": 0.0, "push": 0.0},
}
const DIFFICULTY_ORDER := ["easy", "normal", "hard"]

var track_id := "rustback"
var vehicle_id := "buggy"
var paint_index := 0
var attract := false
var last_result := {}
var net_race := false          ## racing others over the network (see Net)
static var _net_difficulty := ""   ## the host's choice, during a network race


func _ready() -> void:
	if Lite.on:
		# Arrows and controller buttons: elsewhere the system has them.
		for font: FontFile in [load("res://assets/fonts/Oswald.ttf"), load("res://assets/fonts/BlackOpsOne-Regular.ttf")]:
			font.fallbacks = [load("res://assets/fonts/Symbols.ttf")]
	if OS.has_feature("web"):
		# Browsers stumble for a tenth of a second now and then: make up for it, or in a network race
		# the others see this vehicle fall back.
		Engine.max_physics_steps_per_frame = 20
		# Dev: DR_ switches in the address, since a browser has no environment: ?DR_AUTOPILOT=1
		for pair in str(JavaScriptBridge.eval("location.search.slice(1)", true)).split("&"):
			if pair.begins_with("DR_"):
				OS.set_environment(pair.get_slice("=", 0), pair.get_slice("=", 1))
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


static func difficulty() -> Dictionary:
	if _net_difficulty != "":
		return DIFFICULTIES[_net_difficulty]
	var id: String = OS.get_environment("DR_DIFFICULTY") if OS.has_environment("DR_DIFFICULTY") else Settings.get_value("game/difficulty")
	return DIFFICULTIES.get(id, DIFFICULTIES.normal)


func track_dir(id := "") -> String:
	return "res://tracks/" + (track_id if id == "" else id)


## A race against others on the network; Net has the line-up and the host chose the track.
func start_net_race(setup: Dictionary) -> void:
	net_race = true
	_net_difficulty = DIFFICULTY_ORDER[setup.difficulty]
	track_id = TRACKS[setup.track]
	_load_race()


func _end_net_race() -> void:
	net_race = false
	_net_difficulty = ""


func start_race(id: String) -> void:
	_end_net_race()
	vehicle_id = id
	_load_race()


func _load_race() -> void:
	attract = false
	last_result = {}
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func to_title() -> void:
	_end_net_race()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/title.tscn")


var open_garage := false   ## the title screen should skip straight to the garage


func to_garage() -> void:
	open_garage = true
	_end_net_race()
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
