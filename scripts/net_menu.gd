class_name NetMenu
extends CanvasLayer

## Multiplayer over the local network: host a game or pick one that was found, then the lobby,
## where everyone picks a vehicle and waits until the host starts the race.

signal closed

const LISTED := 4
const BONE := SettingsMenu.BONE
const RUST := SettingsMenu.RUST
const DIM := SettingsMenu.DIM
const GO := Color(0.55, 0.85, 0.35)

var _status: Label
var _browse: VBoxContainer
var _lobby: VBoxContainer
var _name: LineEdit
var _address: LineEdit
var _host: Button
var _host_installed: Button
var _on_page := OS.has_feature("web")   ## in a browser, on the page a host handed out
var _open_at: Label         ## what to type into a browser
var _looking: Label
var _found: Array[Button] = []
var _games: Array = []
var _where: Label
var _seats: Array[Label] = []
var _vehicle: Button
var _rows: Array[Button] = []
var _crowd: Label
var _start: Button
var _back: Button
var _count := 0


func _ready() -> void:
	layer = 80
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.035, 0.025, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	preload("res://scripts/hud.gd").pin(box, Vector2(0.5, 0.0), Vector2(-500, 20), Vector2(1000, 0))
	box.anchor_bottom = 1.0
	box.offset_bottom = -20.0
	add_child(box)
	_text(box, "MULTIPLAYER", 72, RUST, true)
	_status = _text(box, "", 26, RUST)
	_browse = VBoxContainer.new()
	box.add_child(_browse)
	_lobby = VBoxContainer.new()
	box.add_child(_lobby)
	_build_browse()
	_build_lobby()
	_back = _button(box, "BACK", close)
	Net.joined.connect(_show_page)
	Net.lobby_changed.connect(_refresh_lobby)
	Net.games_changed.connect(_refresh_games)
	Net.closed.connect(func(reason: String):
		Net.notice = ""
		_show_page()
		_status.text = reason)
	_status.text = Net.notice
	Net.notice = ""
	_show_page()


func _exit_tree() -> void:
	Net.stop_looking()


func _text(under: Control, text: String, size: int, color: Color, stencil := false) -> Label:
	var l := Label.new()
	l.text = text
	if stencil:
		l.add_theme_font_override("font", SettingsMenu.STENCIL)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	under.add_child(l)
	return l


func _button(under: Control, text: String, on_pressed: Callable) -> Button:
	var b := SettingsMenu.make_button(text, 32)
	b.pressed.connect(on_pressed)
	under.add_child(b)
	return b


func _field(title: String, text: String, hint: String) -> LineEdit:
	var row := HBoxContainer.new()
	var l := _text(row, title, 30, BONE)
	l.custom_minimum_size = Vector2(300, 52)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var edit := LineEdit.new()
	edit.text = text
	edit.placeholder_text = hint
	edit.add_theme_font_size_override("font_size", 28)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	_browse.add_child(row)
	return edit


## A line that left and right change. `shown` gives its text, `change` gets -1 or 1.
func _choice(title: String, shown: Callable, change: Callable) -> Button:
	var b := SettingsMenu.make_button("", 28)
	b.set_meta("shown", func(): return "%s     ◀  %s  ▶" % [title, shown.call()])
	b.pressed.connect(change.bind(1))
	b.gui_input.connect(func(event: InputEvent):
		var dir := int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))
		if dir != 0:
			change.call(dir)
			b.accept_event())
	_lobby.add_child(b)
	return b


func _build_browse() -> void:
	_name = _field("Your name", str(Settings.get_value("game/player_name")), "Racer")
	_name.max_length = Net.NAME_LENGTH
	if _on_page:
		_host = _button(_browse, "JOIN THE GAME", func():
			_keep_name()
			_status.text = "Joining..." if Net.join_page_game(_name.text, Game.vehicle_id) == OK else "Could not reach the game")
		return
	# Hosting opens the game to everyone at once, browsers too, and then waits for them in the lobby.
	var web := WebDoor.site() != ""
	_host = _button(_browse, "HOST A GAME AND WAIT FOR PLAYERS", _on_host.bind(web))
	_host_installed = _button(_browse, "HOST FOR INSTALLED GAMES ONLY", _on_host.bind(false))
	_host_installed.visible = web
	_looking = _text(_browse, "", 24, DIM)
	for i in LISTED:
		_found.append(_button(_browse, "", func():
			if i < _games.size():
				_join(_games[i].address, _games[i].port, _games[i].browsers)))
	_address = _field("Or by address", "", "192.168.")
	_address.text_submitted.connect(func(_t): _join_typed())
	_button(_browse, "JOIN ADDRESS", _join_typed)


func _on_host(browsers: bool) -> void:
	_keep_name()
	if Net.host(_name.text, Game.vehicle_id, browsers) != OK:
		_status.text = "Could not open a game. Is another one already running on this computer?"


func _build_lobby() -> void:
	_open_at = _text(_lobby, "", 40, RUST)
	_where = _text(_lobby, "", 24, DIM)
	for i in Net.MAX_PLAYERS:
		_seats.append(_text(_lobby, "", 26, BONE))
	_vehicle = _choice("YOUR VEHICLE", func(): return _my_vehicle().name, func(dir: int):
		var at: int = VehicleDefs.ALL.find(_my_vehicle())
		Game.vehicle_id = VehicleDefs.ALL[posmod(at + dir, VehicleDefs.ALL.size())].id
		Net.pick_vehicle(Game.vehicle_id))
	_host_choice("TRACK", "track", range(Game.TRACKS.size()), func(v): return _track_name(v))
	_host_choice("LAPS", "laps", Net.LAP_CHOICES, func(v): return str(v))
	_host_choice("AI IN EMPTY PLACES", "ai", [false, true], func(v): return "ON" if v else "OFF")
	_host_choice("THE AI DRIVES", "difficulty", range(Game.DIFFICULTY_ORDER.size()), func(v): return Game.DIFFICULTIES[Game.DIFFICULTY_ORDER[v]].name)
	_crowd = _text(_lobby, "", 28, GO)
	_start = _button(_lobby, "START THE RACE", Net.start_race)


func _host_choice(title: String, key: String, values: Array, shown: Callable) -> void:
	_rows.append(_choice(title, func(): return shown.call(Net.setup[key]), func(dir: int):
		Net.change_setup(key, values[posmod(values.find(Net.setup[key]) + dir, values.size())])))


static func _track_name(i: int) -> String:
	var info = JSON.parse_string(FileAccess.get_file_as_string(("res://tracks/" + Game.TRACKS[i]).path_join("track.json")))
	return String(info.name).to_upper()


func _my_vehicle() -> Dictionary:
	return VehicleDefs.by_id(Net.players[Net.my_id()].vehicle if Net.is_active() and Net.players.has(Net.my_id()) else Game.vehicle_id)


func _show_page() -> void:
	var in_lobby := Net.is_active()
	_browse.visible = not in_lobby
	_lobby.visible = in_lobby
	_back.text = "LEAVE THE GAME" if in_lobby else "BACK"
	_count = 0
	if in_lobby:
		Net.stop_looking()
		_status.text = ""
		_refresh_lobby()
		_vehicle.grab_focus.call_deferred()   # not the start: one ENTER too many would leave without the others
	elif _on_page:
		_host.grab_focus.call_deferred()
	else:
		_looking.text = "Looking for games on this network..." if Net.start_looking() else "Another program is using the search port. Join by address instead."
		_refresh_games()
		_host.grab_focus.call_deferred()


func _refresh_games() -> void:
	if not _browse.visible or _on_page:
		return
	_games = Net.games.values().slice(0, LISTED)
	for i in LISTED:
		_found[i].visible = i < _games.size()
		if i < _games.size():
			var g: Dictionary = _games[i]
			_found[i].text = "JOIN %s   ·   %d OF %d PLAYERS%s" % [g.name.to_upper(), g.players, Net.MAX_PLAYERS, "   ·   RACING NOW" if g.racing else ""]
	if Net.is_looking():
		_looking.text = "Looking for games on this network..." if _games.is_empty() else "Games on this network"
	if get_viewport().gui_get_focus_owner() == null:
		_host.grab_focus()


func _refresh_lobby() -> void:
	if not Net.is_active():
		return
	var hosting := Net.is_host()
	var ids: Array = Net.players.keys()
	for i in _seats.size():
		_seats[i].visible = i < ids.size()
		if i < ids.size():
			var p: Dictionary = Net.players[ids[i]]
			_seats[i].text = "%d   %s   ·   %s%s" % [i + 1, p.name, VehicleDefs.by_id(p.vehicle).name, "   ·   in a browser" if p.get("light", false) else ""]
			_seats[i].add_theme_color_override("font_color", RUST if ids[i] == Net.my_id() else BONE)
	var addresses := Net.local_addresses()
	var at := Net.browser_address()
	_open_at.text = "http://" + at
	_open_at.visible = at != ""
	if _open_at.visible:
		_where.text = "Open this in a browser on the same network and accept the certificate warning.\nWith the game installed, use the MULTIPLAYER menu instead."
		if Net.is_light():
			_where.text += "\nPlayers in browsers have only %s, with up to %d vehicles." % [_track_name(0), Net.LIGHT_PLACES]
	elif hosting:
		_where.text = "Others on this network find your game under MULTIPLAYER%s" % ("" if addresses.is_empty() else ", or join by address: %s" % " or ".join(addresses))
	else:
		_where.text = "You are in %s's game" % Net.players[1].name
	for b in _rows:
		b.visible = hosting
	for b in _rows + [_vehicle]:
		b.text = b.get_meta("shown").call()
	if hosting:
		_crowd.text = "Your game is open. Waiting for others to join" if ids.size() == 1 else "%d players are here. Start when everyone is in" % ids.size()
	else:
		_crowd.text = "%s   ·   %d lap%s\n%s" % [_track_name(Net.setup.track), Net.setup.laps, "" if Net.setup.laps == 1 else "s",
			"The host is racing now and can press ESC to start again with you" if Net.host_racing else "Waiting for the host to start"]
	_start.visible = hosting
	_start.text = "START ALONE AGAINST THE AI" if ids.size() == 1 else "START THE RACE"
	if _count > 0 and ids.size() > _count:
		Sfx.play("countdown_tick")   # somebody came in
	_count = ids.size()


func _join_typed() -> void:
	var address := _address.text.strip_edges()
	if address != "":
		_join(address, Net.PORT)


func _join(address: String, port: int, browsers = null) -> void:
	_keep_name()
	_status.text = "Joining..." if Net.join(address, _name.text, Game.vehicle_id, port, browsers) == OK else "That address doesn't work"


func _keep_name() -> void:
	Settings.set_value("game/player_name", _name.text.strip_edges())
	Settings.save()


func close() -> void:
	Net.leave()
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()   # nothing behind the page should react
	if event.is_action_pressed("ui_cancel"):
		close()
