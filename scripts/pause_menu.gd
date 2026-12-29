extends CanvasLayer

## Pause: resume, restart, the settings page, back to the garage or the title.

var _buttons: Array[Button] = []
var _box: VBoxContainer
var _settings: SettingsMenu
var _again: Button   ## host of a network race: start over with everyone


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Game.net_race:
		(get_parent() as Race).hold_controls(true)
	else:
		get_tree().paused = true
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_box = VBoxContainer.new()
	preload("res://scripts/hud.gd").pin(_box, Vector2(0.5, 0.5), Vector2(-360, -300), Vector2(720, 600))
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
	var title := Label.new()
	title.text = "RACE GOES ON" if Game.net_race else "PAUSED"
	title.add_theme_font_override("font", SettingsMenu.STENCIL)
	title.add_theme_font_size_override("font_size", 80)
	title.add_theme_color_override("font_color", SettingsMenu.RUST)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(title)
	_button("RESUME", _resume)
	if Game.net_race:
		_net_buttons()
		return
	_button("RESTART", func(): _close(); Game.start_race(Game.vehicle_id))
	_button("SETTINGS", _open_settings)
	_button("GARAGE", func(): _close(); Game.to_garage())
	_button("QUIT TO TITLE", func(): _close(); Game.to_title())
	_buttons[0].grab_focus()


func _net_buttons() -> void:
	if Net.is_host():
		_button("", func(): _close(); Net.start_race())
		_again = _buttons[-1]
		Net.lobby_changed.connect(_name_again)
		_name_again()
		_button("BACK TO THE LOBBY", func(): _close(); Net.return_to_lobby())
	_button("SETTINGS", _open_settings)
	_button("END THE GAME FOR EVERYONE" if Net.is_host() else "LEAVE THE RACE", func(): _close(); Net.leave(); Game.to_title())
	(_again if _again and not Net.waiting().is_empty() else _buttons[0]).grab_focus()


func _name_again() -> void:
	var waiting := Net.waiting()
	_again.text = "START AGAIN FOR EVERYONE" if waiting.is_empty() else "START AGAIN WITH %s" % " AND ".join(waiting).to_upper()


func _button(text: String, cb: Callable) -> void:
	var b := SettingsMenu.make_button(text, 40)
	b.pressed.connect(cb)
	_box.add_child(b)
	_buttons.append(b)


func _open_settings() -> void:
	_box.visible = false
	_settings = SettingsMenu.new()
	add_child(_settings)
	_settings.closed.connect(func():
		_settings = null
		_box.visible = true
		(_buttons.filter(func(b): return b.text == "SETTINGS")[0] as Button).grab_focus())


func _resume() -> void:
	_close()
	queue_free()


func _close() -> void:
	Settings.save()
	if Game.net_race:
		(get_parent() as Race).hold_controls(false)
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if _settings:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_resume()
