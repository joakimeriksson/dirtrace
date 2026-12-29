extends CanvasLayer

## Race HUD in a stencilled, sun-bleached style: position and lap up top, speed and the boost
## heat gauge bottom right, the running order down the left, and the big centre messages
## (countdown, WRECKED, results).

const STENCIL := preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
const BONE := Color(0.95, 0.88, 0.74)
const RUST := Color(0.86, 0.42, 0.14)
const HOT := Color(1.0, 0.22, 0.08)
const INK := Color(0.08, 0.06, 0.05, 0.85)

var race: Race
var _pos: Label
var _pos_of: Label
var _lap: Label
var _time: Label
var _speed: Label
var _unit: Label
var _gauge: Control
var _center: Label
var _sub: Label
var _order: VBoxContainer
var _minimap: Minimap
var _results: PanelContainer
var _center_tween: Tween
var _heat_flash := 0.0
var _boost_hint: Label
var _note: Label
var _note_left := 0.0


func setup(p_race: Race) -> void:
	race = p_race
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_pos = _label(root, 120, BONE)
	_pos.position = Vector2(48, 20)
	_pos_of = _label(root, 44, RUST)
	_pos_of.position = Vector2(48, 150)
	_lap = _label(root, 48, BONE)
	_lap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pin(_lap, Vector2(1, 0), Vector2(-460, 28), Vector2(420, 60))
	_time = _label(root, 32, RUST, false)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pin(_time, Vector2(1, 0), Vector2(-460, 92), Vector2(420, 90))

	_speed = _label(root, 96, BONE)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pin(_speed, Vector2(1, 1), Vector2(-420, -240), Vector2(300, 120))
	_unit = _label(root, 30, RUST)
	pin(_unit, Vector2(1, 1), Vector2(-112, -170), Vector2(110, 40))
	_unit.text = "KM/H"
	_gauge = Control.new()
	pin(_gauge, Vector2(1, 1), Vector2(-560, -96), Vector2(500, 56))
	_gauge.draw.connect(_draw_gauge)
	root.add_child(_gauge)
	_boost_hint = _label(root, 22, BONE, false)
	pin(_boost_hint, Vector2(1, 1), Vector2(-560, -132), Vector2(300, 32))
	_boost_hint.text = "BOOST"

	_minimap = Minimap.new()
	pin(_minimap, Vector2(1, 0), Vector2(-360, 200), Vector2(320, 320))
	root.add_child(_minimap)
	# Its size must be known before it lays out the track.
	_minimap.size = Vector2(320, 320)
	_minimap.setup(race)
	_minimap.visible = Settings.get_value("game/minimap")
	Settings.changed.connect(func(key: String):
		if key == "game/minimap" and is_instance_valid(_minimap):
			_minimap.visible = Settings.get_value("game/minimap"))

	_order = VBoxContainer.new()
	_order.position = Vector2(48, 230)
	_order.add_theme_constant_override("separation", 2)
	root.add_child(_order)
	for i in race.vehicles.size():
		var l := _label(_order, 24, BONE, false)
		l.custom_minimum_size = Vector2(380, 30)

	_center = _label(root, 150, BONE)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pin(_center, Vector2(0.5, 0.5), Vector2(-700, -300), Vector2(1400, 220))
	_center.pivot_offset = Vector2(700, 110)
	_center.modulate.a = 0.0
	_sub = _label(root, 40, RUST)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pin(_sub, Vector2(0.5, 0.5), Vector2(-700, -70), Vector2(1400, 60))
	_sub.modulate.a = 0.0
	_note = _label(root, 34, BONE, false)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pin(_note, Vector2(0.5, 0), Vector2(-600, 60), Vector2(1200, 50))
	if Settings.get_value("game/show_controls"):
		var help := _label(root, 20, BONE, false)
		pin(help, Vector2(0, 1), Vector2(48, -60), Vector2(1400, 30))
		help.modulate.a = 0.7
		help.text = "R2 / W gas  ·  L2 / S brake+reverse  ·  left stick / A D steer  ·  ✕ / SHIFT boost  ·  □ / SPACE handbrake  ·  right stick / I K pitch in the air  ·  △ / R reset  ·  L1 / C look back  ·  OPTIONS / ESC pause"
		# It runs under the boost gauge: enough to read before the start, then out of the way.
		var tw := help.create_tween()
		tw.tween_interval(14.0)
		tw.tween_property(help, "modulate:a", 0.0, 1.5)


## Pin a control to a corner of the screen: `anchor` is (0..1, 0..1), `ofs` and `size` in pixels
## from that anchor point.
static func pin(c: Control, anchor: Vector2, ofs: Vector2, size: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = ofs.x
	c.offset_top = ofs.y
	c.offset_right = ofs.x + size.x
	c.offset_bottom = ofs.y + size.y


func _label(parent: Node, size: int, color: Color, stencil := true) -> Label:
	var l := Label.new()
	if stencil:
		l.add_theme_font_override("font", STENCIL)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 10))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dTH" % n
	match n % 10:
		1: return "%dST" % n
		2: return "%dND" % n
		3: return "%dRD" % n
	return "%dTH" % n


static func fmt_time(t: float) -> String:
	if t < 0.0:
		return "--:--.--"
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


func _process(delta: float) -> void:
	_note_left -= delta
	_note.visible = _note_left > 0.0
	var p := race.player
	if p == null:
		return
	var position := race.position_of(p)
	_pos.text = ordinal(position)
	_pos_of.text = "OF %d" % race.vehicles.size()
	var lap := mini(race.lap_of(p) + 1, race.track.laps)
	_lap.text = "LAP %d/%d" % [lap, race.track.laps]
	var best := race.best_lap(p)
	_time.text = fmt_time(race.race_time) + ("\nBEST " + fmt_time(best) if best > 0.0 else "")
	_speed.text = str(Settings.speed_display(p.speed))
	_unit.text = Settings.speed_unit()
	_heat_flash += delta
	_gauge.queue_redraw()
	var order := race.standings()
	for i in order.size():
		var l := _order.get_child(i) as Label
		var v: Vehicle = order[i]
		l.text = "%d  %s" % [i + 1, v.racer_name]
		l.add_theme_color_override("font_color", RUST if v == p else BONE)
		l.modulate.a = 1.0 if v == p else 0.75


func _draw_gauge() -> void:
	var p := race.player
	var w := _gauge.size.x
	var h := _gauge.size.y
	var segs := 20
	var gap := 4.0
	var sw := (w - gap * (segs - 1)) / segs
	var filled := p.heat * segs
	var flash := p.heat > Race.OVERHEAT_WARN and fmod(_heat_flash, 0.25) < 0.125
	for i in segs:
		var x := i * (sw + gap)
		var t := float(i) / (segs - 1)
		# Leaning parallelograms, like stencilled hazard stripes.
		var skew := 10.0
		var pts := PackedVector2Array([Vector2(x + skew, 0), Vector2(x + sw + skew, 0), Vector2(x + sw, h), Vector2(x, h)])
		_gauge.draw_colored_polygon(pts, Color(0, 0, 0, 0.45))
		if i < filled:
			var c := BONE.lerp(RUST, smoothstep(0.2, 0.6, t)).lerp(HOT, smoothstep(0.6, 0.9, t))
			if flash:
				c = Color(1, 1, 1)
			var frac := clampf(filled - i, 0.0, 1.0)
			var inset := (1.0 - frac) * h
			var pts2 := PackedVector2Array([Vector2(x + skew - skew * inset / h, inset), Vector2(x + sw + skew - skew * inset / h, inset), Vector2(x + sw, h), Vector2(x, h)])
			_gauge.draw_colored_polygon(pts2, c)
	_boost_hint.text = "OVERHEAT! LET GO!" if p.heat > Race.OVERHEAT_WARN else ("BOOST" if not p.boosting else "BOOSTING")
	_boost_hint.add_theme_color_override("font_color", HOT if p.heat > Race.OVERHEAT_WARN else BONE)


## A line at the top of the screen, for `seconds`.
func note(text: String, seconds := 5.0) -> void:
	_note.text = text
	_note_left = seconds


func flash_countdown(text: String) -> void:
	_show_center(text, "", 0.9)


func wrecked(reason: String) -> void:
	var sub: String = "ENGINE BLEW" if reason == "overheat" else {"flipped": "ROLLED IT", "fell": "OFF THE MOUNTAIN"}.get(reason, "")
	_show_center("WRECKED!", sub, 1.8, HOT)


func lap_done(laps: int, lap_time: float) -> void:
	if laps < race.track.laps:
		_show_center("LAP %d" % (laps + 1), fmt_time(lap_time), 1.6)


func player_finished(position: int) -> void:
	_show_center(ordinal(position), "FINISHED", 3.0, RUST)


func _show_center(text: String, sub: String, hold: float, color := BONE) -> void:
	_center.text = text
	_center.add_theme_color_override("font_color", color)
	_sub.text = sub
	if _center_tween:
		_center_tween.kill()
	_center.scale = Vector2(1.5, 1.5)
	_center.modulate.a = 1.0
	_sub.modulate.a = 1.0 if sub != "" else 0.0
	_center_tween = create_tween().set_parallel()
	_center_tween.tween_property(_center, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_center_tween.chain().tween_interval(hold)
	_center_tween.chain().tween_property(_center, "modulate:a", 0.0, 0.4)
	_center_tween.parallel().tween_property(_sub, "modulate:a", 0.0, 0.4)


func show_results(results: Array, hint_text := "Press ENTER / ✕ to continue") -> void:
	_results = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.05, 0.04, 0.88)
	sb.border_color = RUST
	sb.set_border_width_all(4)
	sb.set_content_margin_all(36)
	_results.add_theme_stylebox_override("panel", sb)
	pin(_results, Vector2(0.5, 0.5), Vector2(-560, -400), Vector2(1120, 0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_results.add_child(box)
	var title := _label(box, 64, RUST)
	title.text = "RESULTS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var level := _label(box, 24, BONE, false)
	level.text = "%s  ·  %s" % [race.track.name.to_upper(), Game.difficulty().name]
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in results.size():
		var r: Dictionary = results[i]
		var l := _label(box, 30, RUST if r.player else BONE, false)
		var t: String = fmt_time(r.time) if r.time >= 0.0 else "DNF"
		l.text = "%-4s %-18s %-10s %10s   best %s" % [ordinal(i + 1), r.name, r["class"], t, fmt_time(r.best) if r.best > 0.0 else "--"]
	var hint := _label(box, 24, BONE, false)
	hint.text = "\n" + hint_text
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	get_child(0).add_child(_results)
