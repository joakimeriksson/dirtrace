extends Node3D

## Title and garage in one place: the desert at the start line, a slow camera, the logo.
## Press start for the garage: pick a vehicle (left/right), see its class and stats, go.

const STENCIL := preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
const BONE := Color(0.95, 0.88, 0.74)
const RUST := Color(0.86, 0.42, 0.14)
const INK := Color(0.08, 0.06, 0.05, 0.85)

var track: Track
var terrain: Terrain
var camera: Camera3D
var _garage := false
var _index := 0
var _display: Vehicle
var _t := 0.0
var _ui: Control
var _logo: Label
var _tag: Label
var _press: Label
var _name: Label
var _class: Label
var _difficulty: Label
var _blurb: Label
var _stats: Control
var _spot: Transform3D
enum { LOGO, TRACKS, GARAGE }
var _mode := LOGO
var _track_index := 0
var _track_info := {}
var _map: TextureRect
var _menu: VBoxContainer
var _settings: SettingsMenu
var _net_menu: NetMenu
static var _host_asked := false   ## --host only counts when the game starts


func _ready() -> void:
	# Everything here is moved per frame, not per physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	track = Track.load_from(Game.track_dir())
	WorldEnv.build(self, track.env)
	terrain = Terrain.new()
	add_child(terrain)
	terrain.load_track(Game.track_dir(), track.info)
	_track_index = maxi(Game.TRACKS.find(Game.track_id), 0)
	var scenery := Scenery.new()
	add_child(scenery)
	_build_scenery(scenery)
	camera = Camera3D.new()
	camera.far = 6000.0
	camera.fov = 60.0
	add_child(camera)
	camera.current = true
	_spot = track.main.frame(track.main.at(-30))
	for i in VehicleDefs.ALL.size():
		if VehicleDefs.ALL[i].id == Game.vehicle_id:
			_index = i
	_build_ui()
	_show_vehicle()
	Music.set_playlist(Music.INTRO)
	if OS.has_environment("DR_GARAGE") or Game.open_garage:
		Game.open_garage = false
		_set_garage(true)
	elif OS.has_environment("DR_TRACKS"):
		_set_mode(TRACKS)
	elif OS.has_environment("DR_SETTINGS"):
		_open_settings.call_deferred()
	if "--host" in OS.get_cmdline_user_args() and not _host_asked:
		# godot --path . -- --host: straight into a lobby that waits for players.
		_host_asked = true
		if Net.host(str(Settings.get_value("game/player_name")), Game.vehicle_id, WebDoor.site() != "") != OK:
			Net.notice = "Could not open a game. Is another one already running on this computer?"
	# Back from a network race: into the lobby, or to hear why there isn't one any more.
	# So does a browser on a page that a host handed out: that is what it came for.
	if Net.is_active() or Net.notice != "" or OS.has_feature("web") and Net.available() and not Net.page_opened:
		Net.page_opened = true
		_open_net.call_deferred()
	elif Game.autopilot() and not OS.has_environment("DR_NET"):
		Game.start_race.call_deferred(Game.vehicle_id)


func _build_scenery(scenery: Scenery) -> void:
	# Scenery wants a race for the track and terrain; a stand-in object does.
	var stand_in := RaceStandIn.new()
	stand_in.track = track
	stand_in.terrain = terrain
	scenery.build(stand_in)


class RaceStandIn:
	var track: Track
	var terrain: Terrain


func _label(parent: Node, size: int, color: Color, stencil := true) -> Label:
	var l := Label.new()
	if stencil:
		l.add_theme_font_override("font", STENCIL)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 10))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_x", 4)
	l.add_theme_constant_override("shadow_offset_y", 5)
	parent.add_child(l)
	return l


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_ui)
	_logo = _label(_ui, 220, RUST)
	_logo.text = Game.TITLE
	_logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preload("res://scripts/hud.gd").pin(_logo, Vector2(0.5, 0), Vector2(-800, 90), Vector2(1600, 260))
	var tag := _label(_ui, 34, BONE, false)
	_tag = tag
	tag.text = "MAD MACHINES  ·  DIRTY MOUNTAINS  ·  NO RULES"
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preload("res://scripts/hud.gd").pin(tag, Vector2(0.5, 0), Vector2(-800, 330), Vector2(1600, 50))
	# The front menu: race, settings, quit.
	_menu = VBoxContainer.new()
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_theme_constant_override("separation", 6)
	preload("res://scripts/hud.gd").pin(_menu, Vector2(0.5, 1), Vector2(-300, -490), Vector2(600, 310))
	_ui.add_child(_menu)
	for item in [["RACE", func(): _set_mode(TRACKS)], ["MULTIPLAYER", _open_net], ["SETTINGS", _open_settings], ["QUIT", func(): get_tree().quit()]]:
		if item[0] == "MULTIPLAYER" and not Net.available() or item[0] == "QUIT" and OS.has_feature("web"):
			continue   # an ordinary page has no game to join, and can't close itself
		var b := SettingsMenu.make_button(item[0], 52)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(item[1])
		_menu.add_child(b)
	_press = _label(_ui, 44, BONE)
	_press.text = "PRESS ENTER / ✕"
	_press.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preload("res://scripts/hud.gd").pin(_press, Vector2(0.5, 1), Vector2(-700, -160), Vector2(1400, 60))

	_name = _label(_ui, 110, BONE)
	_name.position = Vector2(90, 120)
	_class = _label(_ui, 40, RUST)
	_class.position = Vector2(96, 250)
	_blurb = _label(_ui, 28, BONE, false)
	_blurb.position = Vector2(96, 310)
	_blurb.size = Vector2(620, 120)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD
	_difficulty = _label(_ui, 40, RUST)
	_difficulty.position = Vector2(96, 470)
	_stats = Control.new()
	_stats.position = Vector2(96, 450)
	_stats.size = Vector2(560, 220)
	_stats.draw.connect(_draw_stats)
	_ui.add_child(_stats)
	_map = TextureRect.new()
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preload("res://scripts/hud.gd").pin(_map, Vector2(1, 0.5), Vector2(-760, -330), Vector2(660, 660))
	_ui.add_child(_map)
	var frame := ReferenceRect.new()
	frame.border_color = RUST
	frame.border_width = 6.0
	frame.editor_only = false
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.add_child(frame)
	_set_mode(LOGO)


## The three screens: the logo, the track list, the garage.
func _set_mode(mode: int) -> void:
	_mode = mode
	_garage = mode == GARAGE
	_logo.visible = mode == LOGO
	_tag.visible = mode == LOGO
	_name.visible = mode != LOGO
	_class.visible = mode != LOGO
	_blurb.visible = mode != LOGO
	_stats.visible = mode == GARAGE
	_map.visible = mode == TRACKS
	_difficulty.visible = mode == TRACKS
	_menu.visible = mode == LOGO
	if mode == LOGO:
		(_menu.get_child(0) as Button).grab_focus.call_deferred()
	_press.text = ["↑ ↓ CHOOSE   ·   ENTER / ✕ SELECT", "◀ ▶ TRACK   ·   ↑ ↓ DIFFICULTY   ·   ENTER / ✕ CHOOSE   ·   ESC BACK", "◀ ▶ VEHICLE   ·   ENTER / ✕ RACE   ·   ESC TRACKS"][mode]
	if mode == TRACKS:
		_show_track()
	elif mode == GARAGE:
		_show_vehicle()


func _set_garage(on: bool) -> void:
	_set_mode(GARAGE if on else LOGO)


func _show_track() -> void:
	var id: String = Game.TRACKS[_track_index]
	if not _track_info.has(id):
		_track_info[id] = JSON.parse_string(FileAccess.get_file_as_string(Game.track_dir(id).path_join("track.json")))
	var info: Dictionary = _track_info[id]
	_name.text = String(info.name).to_upper()
	_class.text = "TRACK %d OF %d   ·   %.1f KM   ·   %d LAPS   ·   %d ROUTES" % [_track_index + 1, Game.TRACKS.size(), float(info.get("length", 0)) / 1000.0, int(info.get("laps", 3)), 1 + (info.get("branches", []) as Array).size()]
	_blurb.text = info.get("blurb", "")
	_difficulty.text = "DIFFICULTY   ▲ %s ▼" % Game.difficulty().name
	_map.texture = load(Game.track_dir(id).path_join("map.png"))


func _show_vehicle() -> void:
	if _display:
		_display.queue_free()
	var d: Dictionary = VehicleDefs.ALL[_index]
	_display = Vehicle.new()
	_display.def = d
	_display.paint = d.paint
	_display.freeze = true
	add_child(_display)
	_display.set_physics_process(false)
	var h := terrain.height_at(_spot.origin.x, _spot.origin.z)
	_display.global_position = Vector3(_spot.origin.x, h, _spot.origin.z) + _spot.basis.x * 0.0
	# Models stand on their own origin; the grey-box hangs from its strut tops.
	if not ResourceLoader.exists(d.model):
		_display.global_position.y = h + d.rest - Vehicle._static_comp_for(d) + d.wheel_radius
	_name.text = d.name
	_class.text = d["class"].to_upper()
	if d.get("bike", false):
		var bikes := VehicleDefs.ALL.filter(func(o): return o.get("bike", false))
		_class.text += "   ·   MOTORBIKE %d OF %d" % [bikes.find(d) + 1, bikes.size()]
	_blurb.text = d.blurb
	_stats.queue_redraw()


func _draw_stats() -> void:
	var d: Dictionary = VehicleDefs.ALL[_index]
	var rows := [
		["TOP SPEED", (d.top_speed - 30.0) / 23.0],
		["ACCELERATION", clampf(d.drive_force / d.mass / 16.0, 0.0, 1.0)],
		["GRIP", d.grip / 1.4],
		["TOUGHNESS", d.crash_dv / 34.0],
		["AIR CONTROL", d.air_control / 2.8],
	]
	var y := 0.0
	for r in rows:
		_stats.draw_string(STENCIL, Vector2(0, y + 26), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BONE)
		var bar_x := 230.0
		_stats.draw_rect(Rect2(bar_x, y + 6, 300, 22), Color(0, 0, 0, 0.5))
		_stats.draw_rect(Rect2(bar_x, y + 6, 300 * clampf(r[1], 0.05, 1.0), 22), RUST)
		y += 40.0


func _process(delta: float) -> void:
	_t += delta
	terrain.follow(camera.global_position)
	_press.modulate.a = 0.55 + 0.45 * sin(_t * 3.0)
	var center := _display.global_position if _display else _spot.origin
	if _garage:
		# Turntable: orbit close round the vehicle.
		var a := _t * 0.35
		var dist: float = (6.5 if _display.def.box.z > 2.4 else 3.6) + _display.def.box.z * 0.6 if _display else 8.0
		var p := center + Vector3(cos(a) * dist, 2.2, sin(a) * dist)
		camera.global_position = camera.global_position.lerp(p, minf(delta * 3.0, 1.0))
		camera.look_at(center + Vector3.UP * 0.6, Vector3.UP)
	else:
		# Slow crane shot over the start straight.
		var a := _t * 0.06
		var p := center + Vector3(cos(a) * 40.0, 14.0 + 4.0 * sin(_t * 0.2), sin(a) * 40.0)
		camera.global_position = p
		camera.look_at(center + Vector3.UP * 3.0, Vector3.UP)


func _open_settings() -> void:
	_menu.visible = false
	_logo.visible = false
	_tag.visible = false
	_press.visible = false
	_settings = SettingsMenu.new()
	add_child(_settings)
	_settings.closed.connect(func():
		_settings = null
		_press.visible = true
		_set_mode(LOGO)
		(_menu.get_child(2 if Net.available() else 1) as Button).grab_focus.call_deferred())


func _open_net() -> void:
	_menu.visible = false
	_logo.visible = false
	_tag.visible = false
	_press.visible = false
	_net_menu = NetMenu.new()
	add_child(_net_menu)
	_net_menu.closed.connect(func():
		_net_menu = null
		_press.visible = true
		_set_mode(LOGO)
		(_menu.get_child(1) as Button).grab_focus.call_deferred())


func _unhandled_input(event: InputEvent) -> void:
	if _settings or _net_menu:
		return
	if _mode == LOGO:
		# The front menu's buttons handle accept themselves (a focused button fires on the
		# release, and lets the press through to here, so this must not act on it). If the mouse
		# took the focus away, any menu key brings it back.
		if get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
			(_menu.get_child(0) as Button).grab_focus()
		return
	if _mode == TRACKS:
		if event.is_action_pressed("ui_left") or event.is_action_pressed("steer_left"):
			_track_index = posmod(_track_index - 1, Game.TRACKS.size())
			_show_track()
		elif event.is_action_pressed("ui_right") or event.is_action_pressed("steer_right"):
			_track_index = posmod(_track_index + 1, Game.TRACKS.size())
			_show_track()
		elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
			var order: Array = Game.DIFFICULTY_ORDER
			var i := order.find(Settings.get_value("game/difficulty"))
			Settings.set_value("game/difficulty", order[posmod(i + (1 if event.is_action_pressed("ui_up") else -1), order.size())])
			Settings.save()
			_show_track()
		elif event.is_action_pressed("ui_accept"):
			var id: String = Game.TRACKS[_track_index]
			if id == Game.track_id:
				_set_mode(GARAGE)
			else:
				# Another track: load its world behind the garage.
				Game.track_id = id
				Game.to_garage()
		elif event.is_action_pressed("ui_cancel"):
			_set_mode(LOGO)
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("steer_left"):
		_index = posmod(_index - 1, VehicleDefs.ALL.size())
		_show_vehicle()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("steer_right"):
		_index = posmod(_index + 1, VehicleDefs.ALL.size())
		_show_vehicle()
	elif event.is_action_pressed("ui_accept"):
		Game.start_race(VehicleDefs.ALL[_index].id)
	elif event.is_action_pressed("ui_cancel"):
		_set_mode(TRACKS)
