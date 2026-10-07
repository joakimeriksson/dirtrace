class_name SettingsMenu
extends CanvasLayer

## The settings page: audio levels, video and gameplay options, opened from the title screen
## and from the pause menu. Every row is one focusable line, so it works the same with a pad,
## the keyboard or the mouse: up/down picks a row, left/right changes it, accept toggles or
## steps a choice. Changes apply as you make them and are saved when the page closes.

signal closed

const STENCIL := preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
const BONE := Color(0.95, 0.88, 0.74)
const RUST := Color(0.86, 0.42, 0.14)
const DIM := Color(0.6, 0.55, 0.47)

## [section title, [[label, key, kind, extra]]]. kinds: "volume", "toggle", "choice" (extra:
## [[shown text, stored value], ...]).
static func _layout() -> Array:
	var quality: Array = [["Auto", -1]]
	for i in Settings.QUALITY.size():
		quality.append([Settings.QUALITY[i][0], i])
	return [
		["AUDIO", [
			["Master volume", "audio/master", "volume"],
			["Music", "audio/music", "volume"],
			["Effects and crowd", "audio/effects", "volume"],
			["Engines and tyres", "audio/engines", "volume"],
			["Doppler on passing cars", "audio/doppler", "choice", [["Off", 0.0], ["Real", 1.0], ["Normal", 1.5], ["Strong", 2.5], ["Arcade", 4.0]]],
		]],
		["VIDEO", [
			["Fullscreen", "video/fullscreen", "toggle"],
			["Render quality", "video/quality", "choice", quality],
			["Shadows", "video/shadows", "choice", [["Off", 0], ["Low", 1], ["High", 2]]],
			["V-sync", "video/vsync", "toggle"],
			["Frame-rate counter", "video/fps_counter", "toggle"],
		]],
		["GAMEPLAY", [
			["Difficulty", "game/difficulty", "choice", [["Easy", "easy"], ["Normal", "normal"], ["Hard", "hard"]]],
			["Speed units", "game/units", "choice", [["km/h", "kmh"], ["mph", "mph"]]],
			["Camera", "game/camera", "choice", [["Chase", 0], ["Far chase", 1], ["Bumper", 2]]],
			["Camera shake", "game/camera_shake", "toggle"],
			["Controller rumble", "game/rumble", "toggle"],
			["Minimap", "game/minimap", "toggle"],
			["Controls hint on screen", "game/show_controls", "toggle"],
		]],
	]


var _rows: Array[Button] = []
var _first: Control
var _preview_quiet := 0.0


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.035, 0.025, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	preload("res://scripts/hud.gd").pin(scroll, Vector2(0.5, 0.0), Vector2(-520, 40), Vector2(1040, 1000))
	scroll.anchor_bottom = 1.0
	scroll.offset_bottom = -40.0
	add_child(scroll)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(1000, 0)
	col.add_theme_constant_override("separation", 4)
	scroll.add_child(col)
	var title := _label("SETTINGS", 84, RUST, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	for section in _layout():
		var head := _label(section[0], 34, RUST, true)
		head.custom_minimum_size = Vector2(0, 62)
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		col.add_child(head)
		for spec in section[1]:
			col.add_child(_row(spec))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	col.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 40)
	col.add_child(buttons)
	var reset := make_button("RESET TO DEFAULTS", 30)
	reset.pressed.connect(func():
		Settings.reset()
		for r in _rows:
			r.queue_redraw()
			_refresh(r))
	buttons.add_child(reset)
	var back := make_button("BACK", 30)
	back.pressed.connect(close)
	buttons.add_child(back)
	var hint := _label("↑ ↓ choose   ·   ◀ ▶ change   ·   ✕ / ENTER toggle   ·   ○ / ESC back", 22, DIM, false)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	_first = _rows[0]
	_first.grab_focus.call_deferred()


func _label(text: String, size: int, color: Color, stencil: bool) -> Label:
	var l := Label.new()
	l.text = text
	if stencil:
		l.add_theme_font_override("font", STENCIL)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A focusable button in the menus' style: a rust bar on the left and a warm wash when focused.
static func make_button(text: String, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", STENCIL)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", BONE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", RUST)
	_style(b)
	return b


static func _style(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0.0)
	normal.set_content_margin_all(10)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	var lit := normal.duplicate() as StyleBoxFlat
	lit.bg_color = Color(RUST.r, RUST.g, RUST.b, 0.24)
	lit.border_color = RUST
	lit.border_width_left = 7
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("pressed", lit)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)


## One setting: a full-width button holding its name on the left and its value on the right.
func _row(spec: Array) -> Button:
	var b := Button.new()
	_style(b)
	b.custom_minimum_size = Vector2(1000, 56)
	b.set_meta("spec", spec)
	var name_label := _label(spec[0], 30, BONE, false)
	name_label.position = Vector2(30, 6)
	b.add_child(name_label)
	var value := _label("", 30, BONE, false)
	value.name = "Value"
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.position = Vector2(540, 6)
	value.size = Vector2(430, 44)
	b.add_child(value)
	if spec[2] == "volume":
		value.size = Vector2(80, 44)
		value.position = Vector2(890, 6)
		var bar := Control.new()
		bar.name = "Bar"
		bar.position = Vector2(500, 16)
		bar.size = Vector2(370, 24)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.draw.connect(_draw_bar.bind(bar, spec[1]))
		b.add_child(bar)
	b.gui_input.connect(_row_input.bind(b))
	b.pressed.connect(_step.bind(b, 1, true))
	b.focus_entered.connect(func(): name_label.add_theme_color_override("font_color", Color.WHITE))
	b.focus_exited.connect(func(): name_label.add_theme_color_override("font_color", BONE))
	_rows.append(b)
	_refresh(b)
	return b


func _draw_bar(bar: Control, key: String) -> void:
	var v: float = Settings.get_value(key)
	var segs := 20
	var gap := 3.0
	var w := (bar.size.x - gap * (segs - 1)) / segs
	for i in segs:
		var x := i * (w + gap)
		var pts := PackedVector2Array([Vector2(x + 6, 0), Vector2(x + w + 6, 0), Vector2(x + w, bar.size.y), Vector2(x, bar.size.y)])
		var on := float(i) < v * segs - 0.01
		bar.draw_colored_polygon(pts, RUST.lerp(BONE, float(i) / segs * 0.5) if on else Color(0, 0, 0, 0.45))


func _refresh(b: Button) -> void:
	var spec: Array = b.get_meta("spec")
	var v = Settings.get_value(spec[1])
	var value := b.get_node("Value") as Label
	match spec[2]:
		"volume":
			value.text = "%d%%" % roundi(float(v) * 100.0)
			b.get_node("Bar").queue_redraw()
		"toggle":
			value.text = "ON" if v else "OFF"
			value.add_theme_color_override("font_color", RUST if v else DIM)
		"choice":
			var shown := str(v)
			for option in spec[3]:
				if option[1] == v:
					shown = option[0]
			value.text = "◀  %s  ▶" % shown


func _row_input(event: InputEvent, b: Button) -> void:
	var dir := 0
	if event.is_action_pressed("ui_left", true):
		dir = -1
	elif event.is_action_pressed("ui_right", true):
		dir = 1
	elif event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		dir = 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
	if dir != 0:
		_step(b, dir, false)
		b.accept_event()


## Change a row: a volume by 5%, a toggle flipped, a choice to the next or previous option.
## `pressed` is accept or a click: it toggles, steps a choice forward, and leaves a volume alone.
func _step(b: Button, dir: int, pressed: bool) -> void:
	var spec: Array = b.get_meta("spec")
	var key: String = spec[1]
	var v = Settings.get_value(key)
	match spec[2]:
		"volume":
			if pressed:
				return
			Settings.set_value(key, clampf(snappedf(float(v) + dir * 0.05, 0.05), 0.0, 1.0))
			_preview(key)
		"toggle":
			Settings.set_value(key, not v)
		"choice":
			var options: Array = spec[3]
			var i := 0
			for k in options.size():
				if options[k][1] == v:
					i = k
			Settings.set_value(key, options[posmod(i + dir, options.size())][1])
	_refresh(b)


## A sound to judge the level by while changing it (the music is playing anyway).
func _preview(key: String) -> void:
	if _preview_quiet > 0.0:
		return
	_preview_quiet = 0.12
	match key:
		"audio/effects", "audio/master":
			Sfx.play("countdown_tick")


func _process(delta: float) -> void:
	_preview_quiet -= delta


func close() -> void:
	Settings.save()
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
	else:
		# Nothing behind the page should react while it's open.
		get_viewport().set_input_as_handled()
