extends Node

## Settings page check, driven like a pad: opens the page from the title, moves down to the
## music row and turns it down, flips a toggle, steps a choice, backs out, and checks the values
## changed and were saved. Restores the player's settings afterwards.
##   godot --headless --path . res://tools/settings_test.tscn

var title: Node
var step := 0
var wait := 0
var before := {}
var ok := true


func _ready() -> void:
	for key in Settings.DEFAULTS:
		before[key] = Settings.get_value(key)
	Settings.reset()
	title = load("res://scenes/title.tscn").instantiate()
	add_child(title)


## A real key press and release, as the keyboard would send it.
const KEYS := {"ui_down": KEY_DOWN, "ui_up": KEY_UP, "ui_left": KEY_LEFT, "ui_right": KEY_RIGHT, "ui_accept": KEY_ENTER, "ui_cancel": KEY_ESCAPE}


func _press(action: String) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEYS[action]
		e.physical_keycode = KEYS[action]
		e.pressed = pressed
		Input.parse_input_event(e)


func _check(what: String, got, want) -> void:
	var good: bool = is_equal_approx(got, want) if (got is float or want is float) else got == want
	ok = ok and good
	print("%-34s %-8s (wanted %s)  %s" % [what, str(got), str(want), "ok" if good else "WRONG"])


func _process(_d: float) -> void:
	if not is_instance_valid(title):
		print("SETTINGS TEST FAIL: the title scene went away")
		get_tree().quit()
		return
	wait += 1
	if wait < 6:
		return
	wait = 0
	match step:
		0:
			for i in 2:
				_press("ui_down")  # RACE -> MULTIPLAYER -> SETTINGS on the front menu
		1: _press("ui_accept")    # open the settings page
		2:
			_check("settings page open", title._settings != null, true)
			_press("ui_down")     # master -> music
		3: _press("ui_left")      # music 80% -> 75%
		4: _press("ui_left")      # -> 70%
		5:
			for i in 5:
				_press("ui_down")  # music -> effects -> engines -> doppler -> fullscreen -> render quality
		6: _press("ui_right")     # quality Auto -> Performance
		7:
			_press("ui_down")      # -> shadows
		8: _press("ui_accept")    # shadows High -> Off (accept steps forward and wraps)
		9: _press("ui_cancel")    # close the page, saving
		10:
			_check("music", snappedf(Settings.get_value("audio/music"), 0.01), 0.7)
			_check("render quality", Settings.get_value("video/quality"), 0)
			_check("shadows", Settings.get_value("video/shadows"), 0)
			_check("page closed", title._settings == null, true)
			var file := ConfigFile.new()
			file.load(Settings.PATH)
			_check("saved music", snappedf(float(file.get_value("audio", "music", -1.0)), 0.01), 0.7)
			for key in before:
				Settings.set_value(key, before[key])
			Settings.save()
			print("SETTINGS TEST ", "PASS" if ok else "FAIL")
			get_tree().quit()
	step += 1
