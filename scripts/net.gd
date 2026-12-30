extends Node

## Autoload: racing over the local network.
##
## Every machine drives its own vehicle and tells the others where it is; the host also drives the
## AI. The machine that drives a vehicle settles its crashes, laps and finish time. The host owns
## the lobby, the start and the final order. Vehicles are named by their place on the grid, which
## is the same everywhere. On the other machines a vehicle is still a full physics body, steered
## towards where it really is (see RemoteDriver).
##
## All messages live here rather than in Race, because this node exists on every machine at all
## times, also while a scene is loading.

signal lobby_changed
signal games_changed
signal joined
signal closed(reason: String)

enum Phase { OFF, JOINING, LOBBY, RACE }

const PORT := 24575
const BEACON_PORT := 24576
const PROTOCOL := 2               ## raise when a message changes: mixed versions refuse each other
const MAX_PLAYERS := 8
const LIGHT_PLACES := 6           ## vehicles in a race that a browser has to draw, more only if they are players
const LAP_CHOICES := [1, 2, 3, 5]
const SEND_EVERY := 4             ## physics ticks between snapshots: 30 a second
const LOAD_LIMIT := 60.0          ## seconds to load the track before the others go without you
const NAME_LENGTH := 14
const PAINTS := [Color(0.75, 0.1, 0.08), Color(0.1, 0.3, 0.7), Color(0.9, 0.75, 0.1), Color(0.1, 0.5, 0.2),
	Color(0.85, 0.4, 0.05), Color(0.45, 0.15, 0.55), Color(0.85, 0.85, 0.8), Color(0.1, 0.55, 0.55)]

var phase := Phase.OFF
var port := PORT                  ## where this copy hosts; only the tests change it
var players := {}                 ## peer id -> {name, vehicle, light}, in the order they joined; light: in a browser
var setup := {"track": 0, "difficulty": 1, "laps": 3, "ai": true}
## One entry per vehicle, front of the grid first: {owner, name, vehicle, paint, human}.
var grid: Array = []
var games := {}                   ## found on the network: id -> {name, address, port, players, racing, seen}
var go_at := 0.0                  ## host time at which the race starts; 0 until everyone has loaded
var notice := ""                  ## why the last game ended, for the menu to show
var race: Race
var host_racing := false    ## guest in the lobby: the others are out on a race already
## Host time, counted in physics steps and eased towards the real clock. Positions are stamped
## with it: a wall clock would jitter, since several physics steps can run in one frame.
var sim_now := 0.0

var _offset := 0.0                ## host clock minus ours
var _samples: Array = []          ## [round trip, offset]
var _ping_wait := 0.0
var _tick := 0
var _loaded := {}
var _load_time := 0.0
var _strangers := {}              ## connected, but no hello yet: peer id -> seconds left
var _join_wait := 0.0
var _me := {}                     ## what this player told the host: name and vehicle
var _beacon: PacketPeerUDP
var _beacon_wait := 0.0
var _listener: PacketPeerUDP
var _game_id := 0
var _door: WebDoor                ## open while browsers may join
var _heard := {}                  ## games over WebSockets: peer id -> when it last said anything, ms
var _patient := true              ## somebody may be loading
var _second_try := []             ## [address, port, name, vehicle] to try as a game that browsers can join
var page_opened := false          ## browser: the title has shown the join page once


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func():
		_set_patience(1, true)
		_hello.rpc_id(1, PROTOCOL, _me.name, _me.vehicle, Lite.on))
	multiplayer.connection_failed.connect(func(): _close("Could not reach that game"))
	multiplayer.server_disconnected.connect(func(): _close("The host has left the game" if notice == "" else notice))


## In a browser only when a game on the network handed out this page (see WebDoor): a page can't
## open connections of its own accord, only back to where it came from.
static func available() -> bool:
	return not OS.has_feature("web") or _page_game() != ""


## Where the page's game listens, or "" when it came from an ordinary web site.
static func _page_game() -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval("location.protocol === 'https:' && new URLSearchParams(location.search).has('join') ? 'wss://' + location.host + '/play' : ''", true))


## Whether this game runs over WebSockets, for browsers, rather than ENet.
func for_browsers() -> bool:
	return multiplayer.multiplayer_peer is WebSocketMultiplayerPeer


## Somebody plays in a browser, which has one track and draws fewer vehicles.
func is_light() -> bool:
	return players.values().any(func(p): return p.get("light", false))


func is_active() -> bool:
	return phase == Phase.LOBBY or phase == Phase.RACE


func is_host() -> bool:
	return is_active() and multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func now() -> float:
	return Time.get_ticks_usec() / 1000000.0 + _offset


# --- Hosting, joining, leaving -------------------------------------------------------

## With `browsers`, the whole game runs over WebSockets and a WebDoor lets browsers in.
func host(player_name: String, vehicle: String, browsers := false) -> Error:
	leave()
	var peer: MultiplayerPeer
	var err: Error
	if browsers:
		var ws := _websocket_peer()
		err = ws.create_server(port)
		peer = ws
		if err == OK:
			_door = WebDoor.new()
			_door.plain_port += port - PORT
			_door.secure_port += port - PORT
			err = _door.open(port)
			if err != OK:
				_door = null
				ws.close()
	else:
		var enet := ENetMultiplayerPeer.new()
		err = enet.create_server(port, MAX_PLAYERS - 1)
		peer = enet
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	players = {1: {"name": clean_name(player_name), "vehicle": _checked_vehicle(vehicle)}}
	phase = Phase.LOBBY
	notice = ""
	_game_id = randi()
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon_wait = 0.0
	joined.emit()
	lobby_changed.emit()
	return OK


## Without knowing which kind of game it is (a typed address), both kinds are tried.
func join(address: String, player_name: String, vehicle: String, at_port := PORT, browsers = null) -> Error:
	leave()
	var peer: MultiplayerPeer
	var err: Error
	_second_try = []
	if browsers == true or address.begins_with("wss://"):
		var ws := _websocket_peer()
		err = ws.create_client(address if address.begins_with("wss://") else "ws://%s:%d" % [address, at_port])
		peer = ws
	else:
		var enet := ENetMultiplayerPeer.new()
		err = enet.create_client(address, at_port)
		peer = enet
		if browsers == null:
			_second_try = [address, at_port, player_name, vehicle]
	if err != OK:
		return err
	_me = {"name": clean_name(player_name), "vehicle": _checked_vehicle(vehicle)}
	multiplayer.multiplayer_peer = peer
	phase = Phase.JOINING
	notice = ""
	_join_wait = 20.0 if for_browsers() else 8.0 if _second_try.is_empty() else 3.0
	return OK


## From a page that a host handed out: back to that host.
func join_page_game(player_name: String, vehicle: String) -> Error:
	return join(_page_game(), player_name, vehicle)


## Tests: in by the door browsers use, taking its certificate on trust as they do.
func unsafe_join(url: String, player_name: String, vehicle: String) -> void:
	leave()
	var ws := _websocket_peer()
	ws.create_client(url, TLSOptions.client_unsafe())
	_me = {"name": clean_name(player_name), "vehicle": _checked_vehicle(vehicle)}
	_second_try = []
	multiplayer.multiplayer_peer = ws
	phase = Phase.JOINING
	_join_wait = 20.0


static func _websocket_peer() -> WebSocketMultiplayerPeer:
	var ws := WebSocketMultiplayerPeer.new()
	ws.handshake_timeout = 20.0   # a host that is loading a track doesn't answer for a while
	ws.inbound_buffer_size = 1 << 18
	ws.outbound_buffer_size = 1 << 18
	return ws


func leave() -> void:
	if phase == Phase.OFF:
		return
	multiplayer.multiplayer_peer.close()
	_reset()


## Closing the game: the door's thread must have ended before the engine is taken down.
func _exit_tree() -> void:
	stop_looking()
	leave()


func _reset() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	phase = Phase.OFF
	players = {}
	grid = []
	go_at = 0.0
	_offset = 0.0
	_samples.clear()
	_loaded.clear()
	_strangers.clear()
	_beacon = null
	host_racing = false
	_heard.clear()
	_patient = true
	if _door:
		_door.close()
		_door = null


func _close(reason: String) -> void:
	if phase == Phase.OFF:
		return
	if phase == Phase.JOINING and not _second_try.is_empty():
		var again := _second_try
		if join(again[0], again[2], again[3], again[1], true) == OK:
			return
	var was_racing := phase == Phase.RACE
	leave()
	notice = reason
	closed.emit(reason)
	if was_racing:
		Game.to_title()


## A machine that is loading a track answers nobody for a while; ENet gives up after five
## seconds by default. Patient while loading, quick to notice a lost player while racing.
func _set_patience(id: int, patient: bool) -> void:
	_patient = patient
	_heard[id] = Time.get_ticks_msec()
	if for_browsers():
		if not OS.has_feature("web"):
			var socket := (multiplayer.multiplayer_peer as WebSocketMultiplayerPeer).get_peer(id)
			if socket:
				socket.set_no_delay(true)
		return   # _check_silence keeps watch
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var peer := enet.get_peer(id) if enet else null
	if peer:
		var ms := int(LOAD_LIMIT * 1000.0) if patient else 6000
		peer.set_timeout(32, ms, ms + 2000)


## WebSockets don't notice a player who is simply gone (a closed laptop, a hidden browser tab).
func _check_silence() -> void:
	var limit := LOAD_LIMIT * 1000.0 if _patient else 8000.0
	var clock := Time.get_ticks_msec()
	if not multiplayer.is_server():
		if clock - int(_heard.get(1, clock)) > limit:
			_close("Lost the connection to the host")
		return
	for id in _heard.keys():
		if clock - int(_heard[id]) > limit:
			_heard.erase(id)
			if id in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		if multiplayer.get_peers().size() >= MAX_PLAYERS:   # ENet counts for itself
			_refuse(id, "That game is full")
			return
		_set_patience(id, true)
		_strangers[id] = 5.0


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or phase == Phase.OFF:
		return
	_strangers.erase(id)
	_loaded.erase(id)
	_heard.erase(id)
	if not players.has(id):
		return
	players.erase(id)
	# The host's AI drives on, so the race doesn't lose a vehicle.
	if phase == Phase.RACE:
		for i in grid.size():
			if grid[i].owner == id:
				_take_over.rpc(i)
	_share_lobby()


@rpc("any_peer", "reliable")
func _hello(protocol: int, player_name: String, vehicle: String, light: bool) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not _strangers.has(id):
		return
	_strangers.erase(id)
	if protocol != PROTOCOL:
		_refuse(id, "That game runs another version of Dirtrace")
		return
	var wanted := clean_name(player_name)
	var unique := wanted
	var n := 2
	while players.values().any(func(p): return p.name == unique):
		unique = "%s %d" % [wanted.left(NAME_LENGTH - 2), n]
		n += 1
	players[id] = {"name": unique, "vehicle": _checked_vehicle(vehicle), "light": light}
	if light:
		setup.track = 0   # the one a browser has
	_share_lobby()
	if _race_on():
		race.net_joined(unique)


func _refuse(id: int, why: String) -> void:
	_refused.rpc_id(id, why)
	get_tree().create_timer(0.5).timeout.connect(func():
		if phase != Phase.OFF and multiplayer.is_server() and id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id))


@rpc("authority", "reliable")
func _refused(why: String) -> void:
	_close(why)


## Names travel between machines and end up on screen: printable, short, never empty.
static func clean_name(raw: String) -> String:
	var out := ""
	for c in raw.strip_edges().left(64):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	out = out.left(NAME_LENGTH).strip_edges()
	return out if out != "" else "Racer"


static func _checked_vehicle(id: String) -> String:
	return id if VehicleDefs.ALL.any(func(d): return d.id == id) else VehicleDefs.ALL[0].id


# --- Lobby ---------------------------------------------------------------------------

func change_setup(key: String, value) -> void:
	if is_host() and setup.get(key) != value and not (key == "track" and is_light()):
		setup[key] = value
		_share_lobby()


## Pick what to drive; the host tells everyone.
func pick_vehicle(id: String) -> void:
	if not is_active():
		return
	if is_host():
		players[1].vehicle = _checked_vehicle(id)
		_share_lobby()
	else:
		_pick.rpc_id(1, id)


@rpc("any_peer", "reliable")
func _pick(id: String) -> void:
	var who := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and players.has(who):
		players[who].vehicle = _checked_vehicle(id)
		_share_lobby()


func _share_lobby() -> void:
	_lobby.rpc(players, setup, phase == Phase.RACE)
	lobby_changed.emit()


@rpc("authority", "reliable")
func _lobby(new_players: Dictionary, new_setup: Dictionary, racing: bool) -> void:
	players = new_players
	host_racing = racing
	setup = _checked(new_setup)
	var first := phase == Phase.JOINING
	if first:
		phase = Phase.LOBBY
	if first:
		joined.emit()
	lobby_changed.emit()


static func _checked(s: Dictionary) -> Dictionary:
	return {
		"track": clampi(int(s.get("track", 0)), 0, Game.TRACKS.size() - 1),
		"difficulty": clampi(int(s.get("difficulty", 1)), 0, Game.DIFFICULTY_ORDER.size() - 1),
		"laps": clampi(int(s.get("laps", 3)), 1, 99),
		"ai": bool(s.get("ai", true)),
	}


## Host: line everybody up and send them to the track. AI in front, players behind them in
## an order drawn afresh for every race. During a race it starts over, with whoever has joined since.
func start_race() -> void:
	if not is_host() or phase != Phase.LOBBY and not (phase == Phase.RACE and go_at > 0.0):
		return
	var humans := []
	var driven := []
	for id in players:
		var p: Dictionary = players[id]
		# Two of the same machine: the second gets another colour.
		var paint: Color = PAINTS[humans.size()] if p.vehicle in driven else VehicleDefs.by_id(p.vehicle).paint
		driven.append(p.vehicle)
		humans.append({"owner": id, "name": p.name, "vehicle": p.vehicle, "paint": paint, "human": true})
	humans.shuffle()
	var line_up := []
	if setup.ai or humans.size() == 1:
		for k in mini((LIGHT_PLACES if is_light() else MAX_PLAYERS) - humans.size(), Race.RIVALS.size()):
			var r: Array = Race.RIVALS[k]
			line_up.append({"owner": 1, "name": r[0], "vehicle": r[1], "paint": r[2], "human": false})
	_loaded.clear()
	_load_time = 0.0
	_start.rpc(setup, line_up + humans)
	_share_lobby()


@rpc("authority", "call_local", "reliable")
func _start(new_setup: Dictionary, new_grid: Array) -> void:
	# Someone who has only just connected isn't on this grid; they wait for the next race.
	var mine := new_grid.any(func(e): return e.owner == my_id())
	if not mine or new_grid.size() > MAX_PLAYERS:
		return
	setup = _checked(new_setup)
	grid = new_grid
	race = null   # late news from a race that was started over must not reach the new one
	go_at = 0.0
	phase = Phase.RACE
	if not is_host():
		_set_patience(1, true)
	else:
		for id in multiplayer.get_peers():
			_set_patience(id, true)
	Game.start_net_race(setup)
	lobby_changed.emit()


## Race calls this when the track is built and the vehicles stand on the grid.
func race_loaded(r: Race) -> void:
	race = r
	if is_host():
		_loaded[1] = true
	else:
		_race_loaded.rpc_id(1)


@rpc("any_peer", "reliable")
func _race_loaded() -> void:
	if multiplayer.is_server():
		_loaded[multiplayer.get_remote_sender_id()] = true


## Host: start the countdown once everybody stands on the grid.
func _wait_for_loading(delta: float) -> void:
	_load_time += delta
	var missing := []
	for entry in grid:
		if entry.human and not _loaded.has(entry.owner) and players.has(entry.owner):
			missing.append(entry.owner)
	if not missing.is_empty() and (_load_time < LOAD_LIMIT or 1 in missing):
		return
	for id in missing:
		_refuse(id, "The track took too long to load")
	_go.rpc(now() + 5.0)


@rpc("authority", "call_local", "reliable")
func _go(at: float) -> void:
	go_at = at
	if is_host():
		for id in multiplayer.get_peers():
			_set_patience(id, false)
	else:
		_set_patience(1, false)


## Players who joined after the race began and are not on its grid.
func waiting() -> Array:
	if phase != Phase.RACE:
		return []
	return players.keys().filter(func(id): return not grid.any(func(e): return e.owner == id)).map(func(id): return players[id].name)


## Host: everybody back to the lobby.
func return_to_lobby() -> void:
	if is_host():
		_to_lobby.rpc()
		_share_lobby()


@rpc("authority", "call_local", "reliable")
func _to_lobby() -> void:
	if phase != Phase.RACE:
		return
	phase = Phase.LOBBY
	grid = []
	go_at = 0.0
	Game.to_title()


# --- Racing --------------------------------------------------------------------------

func _race_on() -> bool:
	return phase == Phase.RACE and is_instance_valid(race) and race.is_inside_tree()


## The vehicle at grid place `index`, if the machine that sent this message is the one driving it.
func _senders_vehicle(index: int) -> Vehicle:
	if not _race_on() or index < 0 or index >= race.vehicles.size():
		return null
	return race.vehicles[index] if grid[index].owner == multiplayer.get_remote_sender_id() else null


@rpc("any_peer", "unreliable", "call_remote", 1)
func _snapshot(data: PackedByteArray) -> void:
	if not _race_on() or data.size() % NetState.SIZE != 0:
		return
	for at in range(0, data.size(), NetState.SIZE):
		var v := _senders_vehicle(data[at])
		if v and v.remote:
			var state := NetState.read(data.slice(at, at + NetState.SIZE), sim_now)
			if not state.is_empty():
				race.net_state(v, state)


func send_finish(index: int, time: float, best_lap: float) -> void:
	_finish.rpc(index, time, best_lap)


@rpc("any_peer", "reliable")
func _finish(index: int, time: float, best_lap: float) -> void:
	var v := _senders_vehicle(index)
	if v and is_finite(time) and is_finite(best_lap):
		race.net_finish(v, time, best_lap)


## Host: the race is over, and this is the order: [grid place, finish time or -1, best lap] each.
func send_over(order: Array) -> void:
	_over.rpc(order)


@rpc("authority", "call_local", "reliable")
func _over(order: Array) -> void:
	if _race_on():
		race.net_over(order)


@rpc("authority", "call_local", "reliable")
func _take_over(index: int) -> void:
	if index < 0 or index >= grid.size():
		return
	grid[index].owner = 1
	grid[index].human = false
	if _race_on():
		race.net_take_over(race.vehicles[index])


# --- Clock ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_active():
		return
	sim_now += delta
	var behind := now() - sim_now
	sim_now += behind if absf(behind) > 0.15 else behind * minf(2.0 * delta, 1.0)
	_tick += 1
	if _tick % SEND_EVERY == 0 and _race_on() and go_at > 0.0 and not multiplayer.get_peers().is_empty():
		var data := PackedByteArray()
		for i in race.vehicles.size():
			if not race.vehicles[i].remote:
				data.append_array(NetState.write(race, i, sim_now))
		if not data.is_empty():
			_snapshot.rpc(data)


@rpc("any_peer", "unreliable", "call_remote", 2)
func _ping(sent: float) -> void:
	if multiplayer.is_server():
		_heard[multiplayer.get_remote_sender_id()] = Time.get_ticks_msec()
		_pong.rpc_id(multiplayer.get_remote_sender_id(), sent, now())


## Of the recent round trips the quickest says most about the host's clock.
@rpc("authority", "unreliable", "call_remote", 2)
func _pong(sent: float, host_now: float) -> void:
	_heard[1] = Time.get_ticks_msec()
	var local := Time.get_ticks_usec() / 1000000.0
	var trip := local - sent
	_samples.append([trip, host_now + trip * 0.5 - local])
	if _samples.size() > 20:
		_samples.pop_front()
	var best: Array = _samples[0]
	for s in _samples:
		if s[0] < best[0]:
			best = s
	_offset = best[1]


func _process(delta: float) -> void:
	_listen()
	match phase:
		Phase.JOINING:
			_join_wait -= delta
			if _join_wait <= 0.0:
				_close("No answer from that game. It may be full, or on another network")
		Phase.LOBBY, Phase.RACE:
			if for_browsers():
				_check_silence()
				if not is_active():
					return
			if multiplayer.is_server():
				_announce(delta)
				for id in _strangers.keys():
					_strangers[id] -= delta
					if _strangers[id] <= 0.0:
						_strangers.erase(id)
						multiplayer.multiplayer_peer.disconnect_peer(id)
				if phase == Phase.RACE and go_at == 0.0 and _race_on():
					_wait_for_loading(delta)
			else:
				_ping_wait -= delta
				if _ping_wait <= 0.0:
					_ping_wait = 0.1 if _samples.size() < 10 else 0.5
					_ping.rpc_id(1, Time.get_ticks_usec() / 1000000.0)


# --- Finding games on the network ----------------------------------------------------

## Host: say once a second that there is a game here.
func _announce(delta: float) -> void:
	_beacon_wait -= delta
	if _beacon_wait > 0.0 or _beacon == null:
		return
	_beacon_wait = 1.0
	var message := JSON.stringify({"game": "dirtrace", "id": _game_id, "protocol": PROTOCOL,
		"name": players[1].name, "players": players.size(), "racing": phase == Phase.RACE, "port": port, "browsers": _door != null}).to_utf8_buffer()
	# Loopback as well, for two copies on one computer.
	for address in ["255.255.255.255", "127.0.0.1"]:
		_beacon.set_dest_address(address, BEACON_PORT)
		_beacon.put_packet(message)


## Returns false when the port is taken, for instance by another copy that is also looking.
func start_looking() -> bool:
	if _listener:
		return true
	games.clear()
	_listener = PacketPeerUDP.new()
	if _listener.bind(BEACON_PORT) != OK:
		_listener = null
		return false
	return true


func is_looking() -> bool:
	return _listener != null


func stop_looking() -> void:
	if _listener:
		_listener.close()
	_listener = null


func _listen() -> void:
	if _listener == null:
		return
	var changed := false
	var clock := Time.get_ticks_msec()
	while _listener.get_available_packet_count() > 0:
		var packet := _listener.get_packet()
		var from := _listener.get_packet_ip()
		var json := JSON.new()
		if packet.size() > 512 or json.parse(packet.get_string_from_utf8()) != OK or not json.data is Dictionary:
			continue
		var data: Dictionary = json.data
		if data.get("game") != "dirtrace" or int(data.get("protocol", 0)) != PROTOCOL or games.size() > 16:
			continue
		var id := str(data.get("id"))
		var entry := {"name": clean_name(str(data.get("name", ""))), "players": int(data.get("players", 1)),
			"racing": bool(data.get("racing", false)), "browsers": bool(data.get("browsers", false)), "address": from, "port": clampi(int(data.get("port", PORT)), 1, 65535)}
		if games.has(id):
			entry.address = games[id].address   # it is heard on more than one address; stay with one
			var old: Dictionary = games[id].duplicate()
			old.erase("seen")
			changed = changed or old != entry
		else:
			changed = true
		entry["seen"] = clock
		games[id] = entry
	for id in games.keys():
		if clock - int(games[id].seen) > 4000:
			games.erase(id)
			changed = true
	if changed:
		games_changed.emit()


## Addresses on the home network that others can type in.
static func local_addresses() -> Array:
	var out := []
	for card in IP.get_local_interfaces():
		# Virtual machines and tunnels have networks of their own that nobody else is on.
		if ["bridge", "vmnet", "utun", "docker", "veth", "virbr"].any(func(v): return str(card.name).begins_with(v)):
			continue
		for a: String in card.addresses:
			if _is_private(a):
				out.append(a)
	return out


static func _is_private(a: String) -> bool:
	var p := a.split(".")
	return p.size() == 4 and (p[0] == "10" or (p[0] == "192" and p[1] == "168") or (p[0] == "172" and int(p[1]) >= 16 and int(p[1]) <= 31))


## What to open in a browser to join: "192.168.1.20:8060". Empty when browsers can't.
func browser_address() -> String:
	var mine := local_addresses()
	return "" if _door == null or mine.is_empty() else "%s:%d" % [mine[0], _door.plain_port]
