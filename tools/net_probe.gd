extends Node

## Plays network races without anyone at the controls, one copy of the game per player:
##   DR_AUTOPILOT=1 DR_NET=host DR_NET_PLAYERS=2 godot --headless --path . --max-fps 60 tools/net_probe.tscn
##   DR_AUTOPILOT=1 DR_NET=127.0.0.1 godot --headless --path . --max-fps 60 tools/net_probe.tscn
## DR_NET_PORT=<n>, DR_NET_LATE=<s> joins that late, DR_NET_RACES=<n> races, DR_NET_QUIT=<s> leaves
## that far into the first race, DR_NET_RESTART=1: the host starts over when somebody joins during
## the race, DR_NET_SHORT=<s>: laps count as done after that long, so that a test needn't drive one.
## DR_NET_WRECK=<s>: this player's vehicle blows up at that time.
## Prints how far remote vehicles are from where they should be, and the result.
## `tools/net_test.py` runs several and compares what they say.

var _role := OS.get_environment("DR_NET")
var _races := maxi(int(OS.get_environment("DR_NET_RACES")), 1)
var _quit_at := float(OS.get_environment("DR_NET_QUIT"))
var _short := float(OS.get_environment("DR_NET_SHORT"))
var _port := int(OS.get_environment("DR_NET_PORT")) if OS.has_environment("DR_NET_PORT") else Net.PORT
var _wreck_at := float(OS.get_environment("DR_NET_WRECK"))
var _wait := 0.0
var _joined := false
var _raced := false
var _seen: Race
var _errors: Array[float] = []
var _jerk := 0.0
var _last := {}
var _wrecks := {}
var _astray := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.closed.connect(func(reason: String):
		print("Closed: ", reason)
		get_tree().quit())
	_move.call_deferred()


func _move() -> void:
	reparent(get_tree().root)          # outlive the scene changes
	get_tree().current_scene = null
	get_tree().change_scene_to_file("res://scenes/title.tscn")
	if _role == "host":
		Net.port = _port
		Net.setup.laps = 1
		Net.setup.track = maxi(Game.TRACKS.find(Game.track_id), 0)
		Net.setup.ai = OS.get_environment("DR_NET_AI") != "0"
		print("Host: ", error_string(Net.host("Host", Game.vehicle_id, OS.has_environment("DR_NET_BROWSERS"))))
	else:
		_wait = maxf(float(OS.get_environment("DR_NET_LATE")), 1.5)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(Net.race) or Net.phase != Net.Phase.RACE or Net.race.race_time < 1.0 or Net.race.over:
		_last.clear()
		return
	for v in Net.race.vehicles:
		if v.is_wrecked:
			_last.erase(v)
			continue
		if not v.remote:
			continue
		var d := v.get_node_or_null("Driver") as RemoteDriver
		_errors.append(d.error)
		if d.error > 2.5 and not _astray.has(v):
			var by := v.get_colliding_bodies().map(func(b): return b.racer_name if b is Vehicle else str(b.name))
			print("Astray: %s %.1f m at %.1f s, message %.0f ms old, touching %s, %d frames a second, clock %.0f ms behind, off by %s" % [v.racer_name, d.error, Net.race.race_time,
				(Net.sim_now - float(d._s.stamp)) * 1000.0, by, Engine.get_frames_per_second(), (Net.now() - Net.sim_now) * 1000.0, v.global_basis.inverse() * (d._pose().origin - v.global_position)])
			_astray[v] = true
		elif d.error < 1.0:
			_astray.erase(v)
		# A step longer than its speed explains is what a player would see as a jerk.
		if _last.has(v) and _last[v][1] == v.places:
			_jerk = maxf(_jerk, (v.global_position - _last[v][0]).length() - maxf(v.linear_velocity.length(), _last[v][2]) * delta)
		_last[v] = [v.global_position, v.places, v.linear_velocity.length()]
		if d.jumps > int(_wrecks.get(v, 0)):
			_wrecks[v] = d.jumps


var _frame_at := 0


func _process(delta: float) -> void:
	_wait -= delta
	var clock := Time.get_ticks_msec()
	if clock - _frame_at > 150 and is_instance_valid(Net.race) and Net.race.race_time > 1.0:
		print("Hitch: %d ms at %.1f s, physics %.1f ms a step, %d bodies awake" % [clock - _frame_at, Net.race.race_time,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)])
	_frame_at = clock
	if not _raced and Time.get_ticks_msec() > 100000:
		print("Closed: no race after 100 s")
		get_tree().quit()
	if _role != "host" and not _joined and _wait <= 0.0:
		if _role == "find":
			Net.start_looking()
			for g in Net.games.values():
				if g.port == _port:
					print("Found %s's game" % g.name)
					_joined = true
					Net.stop_looking()
					Net.join(g.address, "Guest", Game.vehicle_id, g.port, g.browsers)
					break
			return
		_joined = true
		if _role == "wss":
			Net.unsafe_join("wss://127.0.0.1:%d/play" % (_port + WebDoor.SECURE_PORT - Net.PORT), "Guest", Game.vehicle_id)
		else:
			Net.join(_role, "Guest", Game.vehicle_id, _port)
	if _role == "host" and Net.phase == Net.Phase.LOBBY and _wait <= 0.0 and (_races == 0 or Net.players.size() >= maxi(int(OS.get_environment("DR_NET_PLAYERS")), 1)):
		if _races == 0:
			Net.leave()
			get_tree().quit()
			return
		_races -= 1
		_wait = 3.0
		Net.start_race()
	if Net.phase != Net.Phase.RACE or not is_instance_valid(Net.race):
		return
	var race := Net.race
	if race != _seen:
		_seen = race
		_raced = true
		_errors.clear()
		_wrecks.clear()
		_jerk = 0.0
		for v in race.vehicles:
			v.wrecked.connect(func(reason: String): print("Wreck: %s %s" % [v.racer_name, reason]))
			v.respawned.connect(func(): print("Back: %s" % v.racer_name))
		print("Racing as %s (%s) from place %d of %d on %s" % [race.player.racer_name, race.player.def.id, race.vehicles.find(race.player), race.vehicles.size(), Game.track_id])
	if OS.has_environment("DR_NET_RESTART") and not Net.waiting().is_empty() and race.race_time > 3.0:
		print("Starting again with ", Net.waiting())
		Net.start_race()
		return
	if _quit_at > 0.0 and race.race_time > _quit_at:
		print("Leaving")
		Net.leave()
		get_tree().quit()
		return
	if _wreck_at > 0.0 and race.race_time > _wreck_at:
		_wreck_at = 0.0
		race.player.wreck("overheat")
	if _short > 0.0 and race.race_time > _short:
		# As if each of ours crossed the line now, in the order they are in.
		for i in race.vehicles.size():
			var v := race.vehicles[i]
			if not v.remote and not race._finish.has(v) and race.race_time > _short + race.position_of(v) * 0.4:
				race._complete_lap(v)
	if race.over and not race.has_meta("probed"):
		race.set_meta("probed", true)
		_errors.sort()
		if not _errors.is_empty():
			print("Off by %.2f m typically, %.2f m at the 99th percentile, %.2f m at most; largest jerk %.2f m; put back in place %d times" % [
				_errors[_errors.size() / 2], _errors[_errors.size() * 99 / 100], _errors[-1], _jerk, _wrecks.values().reduce(func(a, b): return a + b, 0)])
		_wait = 5.0
		if _role == "host":
			get_tree().create_timer(3.0).timeout.connect(Net.return_to_lobby)
