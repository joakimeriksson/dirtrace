extends CanvasLayer

## Pause: resume, restart, back to the garage or title. Volumes for music and effects.

const STENCIL := preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
var _buttons: Array[Button] = []


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-220, -240)
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_override("font", STENCIL)
	title.add_theme_font_size_override("font_size", 80)
	title.add_theme_color_override("font_color", Color(0.86, 0.42, 0.14))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_button(box, "RESUME", _resume)
	_button(box, "RESTART", func(): _close(); Game.start_race(Game.vehicle_id))
	_button(box, "GARAGE", func(): _close(); Game.to_garage())
	_button(box, "QUIT TO TITLE", func(): _close(); Game.to_title())
	for pair in [["MUSIC", "audio/music"], ["EFFECTS", "audio/effects"], ["ENGINES", "audio/engines"]]:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = pair[0]
		l.custom_minimum_size = Vector2(160, 0)
		l.add_theme_font_size_override("font_size", 26)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = Settings.get_value(pair[1])
		s.custom_minimum_size = Vector2(280, 32)
		var key: String = pair[1]
		s.value_changed.connect(func(v): Settings.set_value(key, v))
		row.add_child(s)
		box.add_child(row)
	_buttons[0].grab_focus()


func _button(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", STENCIL)
	b.add_theme_font_size_override("font_size", 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons.append(b)


func _resume() -> void:
	_close()
	queue_free()


func _close() -> void:
	Settings.save()
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_resume()
