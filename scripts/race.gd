class_name Race
extends Node3D

## One race on a baked track: builds the world (sky, sun, terrain, water, scenery), puts eight
## vehicles on the grid, counts down, keeps laps and positions, and ends with the results.
## DR_AUTOPILOT=1 hands the player's vehicle to an AI driver (for headless test runs).

signal finished(results: Array)

const RIVALS := [
	["CROW", "bike", Color(0.12, 0.12, 0.13)],
	["IRON WIDOW", "rig", Color(0.45, 0.12, 0.08)],
	["DUSTDEVIL", "buggy", Color(0.8, 0.6, 0.2)],
	["GASOLINE GRIN", "plugger", Color(0.45, 0.12, 0.4)],
	["SKULL & PISTON", "atv", Color(0.7, 0.68, 0.6)],
	["SCRAP QUEEN", "rally", Color(0.18, 0.28, 0.4)],
	["VULTURE", "bike_raid", Color(0.55, 0.35, 0.12)],
]

var track: Track
var terrain: Terrain
var vehicles: Array[Vehicle] = []
var player: Vehicle
var camera: ChaseCamera
var hud: Node
var scenery: Scenery
var race_time := 0.0
var started := false
var over := false

var _state := {}      ## vehicle -> track location (see Track.locate)
var _laps := {}       ## vehicle -> laps completed
var _sector := {}     ## vehicle -> furthest quarter reached this lap
var _finish := {}     ## vehicle -> finish time
var _lap_start := {}
var _best_lap := {}
var _last_good := {}  ## vehicle -> last state on the ground, for respawns
var _respawns := {}   ## vehicle -> [time, main index] of the last respawn
var _countdown := 4.0
var _route_log := OS.has_environment("DR_ROUTE_LOG")   ## print when racers take or leave a branch
var _after_finish := 0.0
var _net := false        ## racing others over the network (see Net)
var _net_order: Array[Vehicle] = []   ## network race: the final order, once the host has said so
var _net_wait := 0.0     ## host: seconds since the first player came home
var _net_home := 0.0     ## host: seconds since the last one did
const NET_PLAYER_LIMIT := 60.0   ## how long the rest get after the first player is home
const NET_AI_LIMIT := 20.0        ## and the AI once every player is
var _fall := 0.0   ## a drop this far below the road is the end of you (0: you can climb back)


func _ready() -> void:
	_net = Game.net_race and Net.phase == Net.Phase.RACE
	var dir := Game.track_dir()
	track = Track.load_from(dir)
	if _net:
		track.laps = Net.setup.laps
	_build_environment()
	terrain = Terrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.load_track(dir, track.info)
	track.sample_surfaces(terrain)
	_fall = float(track.env.get("fall", 0.0))
	_build_water()
	scenery = Scenery.new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(self)
	if Lite.on:
		Lite.scenery(scenery)
	_spawn_vehicles()
	camera = ChaseCamera.new()
	camera.name = "Camera"
	camera.far = 6000.0
	camera.near = 0.15
	add_child(camera)
	camera.set_target(player)
	camera.current = true
	# Under the ground in front of the grid, while everyone waits for the lights.
	preload("res://scripts/explosion.gd").rehearse(self, player.global_position - player.global_basis.z * 26.0 + Vector3.DOWN * 7.0)
	var look: Dictionary = track.info.get("env", {})
	if look.get("snowfall", 0.0) > 0.0:
		var snow := Snowfall.new()
		add_child(snow)
		snow.setup(camera, float(look.snowfall))
	else:
		var grit := Grit.new()
		add_child(grit)
		grit.setup(camera)
	var marks := TyreMarks.new()
	add_child(marks)
	marks.setup(vehicles)
	if DisplayServer.get_name() != "headless":
		var lens := LensDirt.new()
		add_child(lens)
		lens.setup(player)
	hud = preload("res://scripts/hud.gd").new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(self)
	var ambience := preload("res://scripts/ambience.gd").new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(self)
	Music.attach_ship(player)
	Music.set_playlist(Music.RACE)
	if Game.demo():
		_demo_setup()
	else:
		_mark_player()
	if Lite.on:
		await Lite.rehearse(self, scenery)
		if not is_inside_tree():
			return
	if _net:
		hud.note("Waiting until everyone has loaded the track", 120.0)
		Net.race_loaded(self)


func _build_environment() -> void:
	WorldEnv.build(self, track.env)


func _build_water() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/muddy_water.gdshader")
	for w in terrain.water:
		if w.stream:
			continue   # Streams draws its own water
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * w.radius * 2.0
		plane.subdivide_width = 32
		plane.subdivide_depth = 32
		mi.mesh = plane
		mi.material_override = mat
		mi.position = w.center
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _spawn_vehicles() -> void:
	var player_def := VehicleDefs.by_id(Game.vehicle_id)
	var grid := []
	if _net:
		for g in Net.grid:
			grid.append({"name": Net.clean_name(str(g.name)), "def": VehicleDefs.by_id(str(g.vehicle)), "paint": g.paint,
				"player": g.owner == Net.my_id() and g.human, "remote": g.owner != Net.my_id(), "human": g.human})
	else:
		for r in Lite.rivals(RIVALS):
			grid.append({"name": r[0], "def": VehicleDefs.by_id(r[1]), "paint": r[2], "player": false})
		# The player starts mid-pack, Motorstorm style.
		grid.insert(5, {"name": "YOU", "def": player_def, "paint": player_def.paint, "player": true})
	for slot in grid.size():
		var g: Dictionary = grid[slot]
		var v := Vehicle.new()
		v.def = g.def
		v.racer_name = g.name
		v.paint = g.paint
		v.is_player = g.player
		v.remote = g.get("remote", false)
		v.name = "Vehicle%d" % slot
		# Nobody lines up clean: they've been at this all weekend.
		var damp := float(track.env.get("wetness", 0.0))
		v.dirt = randf_range(0.42, 0.62)
		v.mud = randf_range(0.12, 0.35) + damp * 0.3
		v.snow_caked = terrain.snowy
		if terrain.snowy:
			v.dust_color = Color(0.80, 0.84, 0.90)
		elif damp > 0.0:
			v.dust_color = Color(0.44, 0.38, 0.30)
		v.surface_query = terrain.surface_at
		v.respawn_query = _respawn_for
		v.reset_query = _reset_for
		add_child(v)
		# Standing on its wheels on the slope, not dropped in from above.
		v.global_transform = terrain.stand_on(track.grid_slot(slot), 0.03)
		v.reset_physics_interpolation()
		v.controls_locked = true
		if v.remote:
			var link := RemoteDriver.new()
			link.name = "Driver"
			v.add_child(link)
			if g.human:
				_name_tag(v)
		elif g.player and not Game.autopilot():
			var d := PlayerDriver.new()
			d.name = "Driver"
			v.add_child(d)
			player = v
		else:
			var ai := AIDriver.new()
			ai.name = "Driver"
			v.add_child(ai)
			var skill_range: Array = Game.difficulty().skill
			var skill := randf_range(skill_range[0], skill_range[1])
			if g.player:
				# Autopilot: DR_PLAYER_SKILL stands in for a human's pace in tests.
				skill = float(OS.get_environment("DR_PLAYER_SKILL")) if OS.has_environment("DR_PLAYER_SKILL") else 1.0
			ai.setup(self, skill, randf_range(-4.0, 4.0))
			if g.player:
				player = v
		var ea := EngineAudio.new()
		ea.name = "EngineAudio"
		v.add_child(ea)
		var fx := VehicleFx.new()
		fx.name = "Fx"
		fx.damp = float(track.env.get("wetness", 0.0))
		if terrain.growth_image:
			fx.terrain = terrain
		if track.env.has("dust_tint"):
			var tint: Array = track.env.dust_tint
			fx.dust_tint = Color(tint[0], tint[1], tint[2])
		v.add_child(fx)
		v.wrecked.connect(_on_wrecked.bind(v))
		v.landed.connect(_on_landed.bind(v))
		v.hit.connect(_on_hit.bind(v))
		vehicles.append(v)
		_state[v] = track.locate(v.global_position, {})
		_laps[v] = 0
		_sector[v] = 0
		_last_good[v] = _state[v]


func track_state(v: Vehicle) -> Dictionary:
	return _state.get(v, {})


func lap_of(v: Vehicle) -> int:
	return _laps.get(v, 0)


func best_lap(v: Vehicle) -> float:
	return _best_lap.get(v, 0.0)


## A manual reset: the nearest point of the road, keeping roughly the same lane, sat on the
## actual ground there.
func _reset_for(v: Vehicle) -> Transform3D:
	var st: Dictionary = _state[v]
	var line := track.line_of(st)
	var i: int = st.index
	var half := line.width[i] * 0.5 - 2.0
	var lat := clampf(track.lateral(v.global_position, st), -half, half)
	var f := line.frame(i)
	var p := f.origin + line.rights[i] * lat
	var flat_fwd := Vector3(-f.basis.z.x, 0.0, -f.basis.z.z).normalized()
	return terrain.stand_on(Transform3D(Basis.looking_at(flat_fwd, Vector3.UP), p), 0.15)


func _respawn_for(v: Vehicle) -> Transform3D:
	var st: Dictionary = _last_good.get(v, _state[v])
	# A few metres back from where it went wrong, so it doesn't land in the same hole...
	var shift := -4
	# ...unless it already came back here and failed again: then past the obstacle.
	var last: Array = _respawns.get(v, [-100.0, -1000])
	if race_time - float(last[0]) < 25.0 and absi(int(st.main) - int(last[1])) < 30:
		shift = 35
	var back := st.duplicate()
	if int(back.get("branch", -1)) >= 0:
		back.index = clampi(int(st.index) + shift, 0, track.line_of(st).size() - 1)
	else:
		back.index = track.main.at(int(st.index) + shift)
	_respawns[v] = [race_time, int(st.main) + maxi(shift, 0)]
	_last_good[v] = back
	return terrain.stand_on(track.respawn_transform(back, 0.0), 0.15)


func _physics_process(delta: float) -> void:
	if _countdown > 0.0:
		_tick_countdown(delta)
	elif started and not over:
		race_time = Net.sim_now - Net.go_at if _net else race_time + delta
	terrain.follow(camera.global_position)
	var n := track.main.size()
	for v in vehicles:
		var prev: Dictionary = _state[v]
		var st := track.locate(v.global_position, prev)
		_state[v] = st
		if _route_log and int(st.get("branch", -1)) != int(prev.get("branch", -1)):
			var b: int = st.get("branch", -1)
			print("  ROUTE t=%.0f %s (%s) %s at main %d" % [race_time, v.racer_name, v.def.id, "onto " + track.branches[b].name if b >= 0 else "back on the main line", st.main])
		v.frame_hint = st.main
		if v.remote:
			continue   # the machine that drives it counts its laps
		# Over the edge of a mountain: no road down there to drive back to.
		if _fall > 0.0 and not v.is_wrecked and v.global_position.y < track.line_of(st).points[st.index].y - _fall:
			v.wreck("fell")
		if v.grounded and not v.is_wrecked and absf(track.lateral(v.global_position, st)) < track.line_of(st).width[st.index] * 0.5 + 3.0:
			_last_good[v] = st
		# Lap counting: quarters must be passed in order, then crossing the line counts.
		var q := int(4.0 * st.main / n)
		if q == _sector[v] + 1:
			_sector[v] = q
		if _sector[v] == 3 and q == 0 and int(prev.main) > n * 3 / 4:
			_sector[v] = 0
			_complete_lap(v)
		v.progress = _laps[v] + float(st.main) / n if _sector[v] > 0 or st.main < n / 2 else _laps[v] + float(st.main) / n - 1.0
	if v_player_cooking():
		_overheat_beeps(delta)
	_catch_up(delta)
	if Game.demo():
		_demo_tick(delta)
	elif Game.autopilot():
		_autopilot_log(delta)
	if _net:
		_net_referee(delta)
	elif started and player and _finish.has(player):
		_after_finish += delta
		if not over and (_after_finish > 25.0 or _finish.size() == vehicles.size()):
			_end_race()


## A big "YOU" over your vehicle on the grid and for the first seconds of the race, so you
## know which of the eight is yours.
func _mark_player() -> void:
	var tag := Label3D.new()
	tag.text = "▼ YOU ▼"
	tag.font = preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
	tag.font_size = 96
	tag.pixel_size = 0.012
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.modulate = Color(0.95, 0.5, 0.15)
	tag.outline_modulate = Color(0.08, 0.05, 0.03)
	tag.outline_size = 18
	tag.position = Vector3.UP * (player.def.box.y + 1.8)
	player.add_child(tag)
	player.wrecked.connect(tag.hide.unbind(1))   # lets go by itself when the tag is freed
	var tw := tag.create_tween()
	tw.tween_interval(_countdown + 6.0)
	tw.tween_property(tag, "modulate:a", 0.0, 1.0)
	tw.tween_callback(tag.queue_free)


var _demo_t := 0.0
var _demo_i := 0
var _demo_label: Label


## Who that is, over the vehicles that other people drive.
func _name_tag(v: Vehicle) -> void:
	var tag := Label3D.new()
	tag.text = v.racer_name
	tag.font = preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
	tag.font_size = 64
	tag.pixel_size = 0.01
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color(0.95, 0.88, 0.74)
	tag.outline_modulate = Color(0.08, 0.05, 0.03)
	tag.outline_size = 14
	tag.position = Vector3.UP * (v.def.box.y + 1.5)
	tag.visibility_range_end = 140.0
	v.add_child(tag)
	v.wrecked.connect(tag.hide.unbind(1))
	v.respawned.connect(tag.show)


func _demo_setup() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_demo_label = Label.new()
	_demo_label.add_theme_font_override("font", preload("res://assets/fonts/BlackOpsOne-Regular.ttf"))
	_demo_label.add_theme_font_size_override("font_size", 46)
	_demo_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.74))
	_demo_label.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.05))
	_demo_label.add_theme_constant_override("outline_size", 8)
	preload("res://scripts/hud.gd").pin(_demo_label, Vector2(0.5, 1), Vector2(-700, -150), Vector2(1400, 60))
	_demo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_demo_label)
	_demo_i = vehicles.find(player)
	_demo_show()


## Follow the next racer: cycles through the field so every class and model gets screen time.
func _demo_tick(delta: float) -> void:
	_demo_t += delta
	var current: Vehicle = vehicles[_demo_i]
	if _demo_t > 12.0 and not current.is_wrecked:
		_demo_t = 0.0
		_demo_i = (_demo_i + 1) % vehicles.size()
		_demo_show()
	if over and _after_finish > 8.0:
		Game.start_race(Game.vehicle_id)


func _demo_show() -> void:
	var v: Vehicle = vehicles[_demo_i]
	camera.set_target(v)
	Music.attach_ship(v)
	_demo_label.text = "DEMO  ·  watching %s (%s)  ·  press ✕ / ENTER to play" % [v.racer_name, v.def.name]


var _log_t := 0.0


## Headless runs: a progress line every few seconds, and quit when told to.
func _autopilot_log(delta: float) -> void:
	_log_t += delta
	if _log_t >= 5.0:
		_log_t = 0.0
		var parts := []
		for v in standings():
			var st: Dictionary = _state[v]
			parts.append("%s[%s L%d %.2f %s%dkmh%s]" % [v.racer_name.substr(0, 6), v.def.id, _laps[v], v.progress, "B" if int(st.get("branch", -1)) >= 0 else "", int(absf(v.speed) * 3.6), " W" if v.is_wrecked else ""])
		print("t=%.0f fps=%d " % [race_time, Engine.get_frames_per_second()], " ".join(parts))
	var watch := OS.get_environment("DR_WATCH")
	if watch != "" and started and fmod(race_time, 0.5) < delta:
		for v in vehicles:
			if v.racer_name.begins_with(watch):
				var st: Dictionary = _state[v]
				var up := v.global_basis.y
				var lat := track.lateral(v.global_position, st)
				var ws := []
				for w in v.wheels:
					ws.append("%s%.2f/%.1f" % ["c" if w.contact else "-", w.comp, w.load])
				var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 3.0, v.global_position + Vector3.DOWN * 6.0, 0xFFFFFFFF)
				var hits := []
				var excl: Array[RID] = []
				for k in 4:
					q.exclude = excl
					var hh := get_world_3d().direct_space_state.intersect_ray(q)
					if hh.is_empty():
						break
					hits.append("%s@%.2f" % [hh.collider.name, hh.position.y])
					excl.append(hh.rid)
				print("    rays: ", hits, " terrain_h=", terrain.height_at(v.global_position.x, v.global_position.z))
				print("  %s idx=%d%s lat=%.1f spd=%.1f thr=%.1f brk=%.1f str=%.2f up=%.2f gnd=%d surf=%d slip=%.2f wheels=%s pos=%s" % [v.racer_name, st.index, "B" if int(st.get("branch", -1)) >= 0 else "", lat, v.speed, v.throttle_in, v.brake_in, v.steer_in, up.y, v.wheels_on_ground, v.surface, v.slip, " ".join(ws), v.global_position.snapped(Vector3.ONE * 0.1)])
	var quit_after := float(OS.get_environment("DR_QUIT_AFTER")) if OS.has_environment("DR_QUIT_AFTER") else 0.0
	# The race clock stops at the finish, so also quit a little after the results are up.
	if quit_after > 0.0 and (race_time > quit_after or (over and _after_finish > 30.0)):
		get_tree().quit()


const OVERHEAT_WARN := 0.65
var _beep_t := 0.0


func v_player_cooking() -> bool:
	return player != null and player.heat > OVERHEAT_WARN and not Game.demo()


## The engine is cooking: beeps that speed up and climb in pitch as the heat nears the top,
## with a rumble on each, so there's time to let go of the boost.
func _overheat_beeps(delta: float) -> void:
	var v := player
	if v == null or v.is_wrecked or v.heat < OVERHEAT_WARN:
		_beep_t = 0.0
		return
	var k := clampf((v.heat - OVERHEAT_WARN) / (1.0 - OVERHEAT_WARN), 0.0, 1.0)
	_beep_t -= delta
	if _beep_t <= 0.0:
		_beep_t = lerpf(0.42, 0.07, k)
		Sfx.play("overheat", 1.0 + k * 0.5, k * 4.0)
		if Settings.get_value("game/rumble"):
			Input.start_joy_vibration(0, 0.2 + 0.5 * k, 0.1 + 0.4 * k, 0.06)


## Catch-up, by difficulty: rivals well ahead of the player ease off, rivals well behind push
## a little, so the race stays a race. Nothing on Hard, nothing once the player has finished.
func _catch_up(delta: float) -> void:
	var d := Game.difficulty()
	var ease: float = d.get("ease", 0.0)
	var push: float = d.get("push", 0.0)
	var length := track.length()
	var from: float = d.get("from", 40.0)
	var full: float = d.get("full", 260.0)
	for v in vehicles:
		var ai := v.get_node_or_null("Driver") as AIDriver
		if ai == null or v == player:
			continue
		var target := 1.0
		var you := _nearest_player(v) if _net else player
		if you and started and not _finish.has(you) and not Game.demo():
			var gap := (v.progress - you.progress) * length   # metres, + ahead of the player
			if gap > 0.0:
				target = 1.0 - ease * smoothstep(from, full, gap)
			else:
				target = 1.0 + push * smoothstep(from, full, -gap)
		ai.pace = move_toward(ai.pace, target, delta * 0.05)


func _tick_countdown(delta: float) -> void:
	var before := ceili(_countdown)
	if _net:
		# Everyone stands on the grid until the last machine has loaded; Net then says when to go.
		if Net.go_at <= 0.0:
			return
		_countdown = minf(_countdown, Net.go_at - Net.sim_now)
	else:
		_countdown -= delta
	var now := ceili(_countdown)
	if now != before and now >= 1 and now <= 3:
		hud.note("", 0.0)
		Sfx.play("countdown_tick")
		hud.flash_countdown(str(now))
	if _countdown <= 0.0:
		started = true
		Sfx.play("countdown_go")
		hud.flash_countdown("GO!")
		scenery.festival.celebrate()
		for v in vehicles:
			v.controls_locked = false
			_lap_start[v] = 0.0


func _complete_lap(v: Vehicle) -> void:
	_laps[v] += 1
	var lap_time := race_time - float(_lap_start.get(v, 0.0))
	_lap_start[v] = race_time
	if not _best_lap.has(v) or lap_time < _best_lap[v]:
		_best_lap[v] = lap_time
	if v == player:
		Sfx.play("lap")
		hud.lap_done(_laps[v], lap_time)
	if _laps[v] >= track.laps and not _finish.has(v):
		_finish[v] = race_time
		if _net:
			Net.send_finish(vehicles.find(v), race_time, _best_lap[v])
		if v == player:
			Sfx.play("finish")
			hud.player_finished(position_of(v))
			if Game.autopilot():
				print("PLAYER FINISHED %d of %d in %.1f s" % [position_of(v), vehicles.size(), race_time])
			scenery.festival.celebrate(10)
			# Hand the wheel to the AI for the victory lap.
			var d := v.get_node_or_null("Driver")
			if d is PlayerDriver:
				d.queue_free()
				var ai := AIDriver.new()
				ai.name = "AutoDriver"
				v.add_child(ai)
				ai.setup(self, 0.85, 0.0)


func standings() -> Array[Vehicle]:
	if not _net_order.is_empty():
		return _net_order.duplicate()
	var list: Array[Vehicle] = vehicles.duplicate()
	list.sort_custom(func(a: Vehicle, b: Vehicle) -> bool:
		var fa := _finish.has(a)
		var fb := _finish.has(b)
		if fa and fb:
			return _finish[a] < _finish[b]
		if fa != fb:
			return fa
		return a.progress > b.progress)
	return list


func position_of(v: Vehicle) -> int:
	return standings().find(v) + 1


func finish_time(v: Vehicle) -> float:
	return _finish.get(v, -1.0)


func _end_race() -> void:
	over = true
	var results := []
	for v in standings():
		results.append({"name": v.racer_name, "class": v.def["class"], "time": _finish.get(v, -1.0), "best": _best_lap.get(v, 0.0), "player": v == player})
	Game.last_result = {"results": results, "position": position_of(player)}
	if _net:
		print("Result: ", ", ".join(results.map(func(r): return "%s %.2f" % [r.name, r.time])))
		hud.show_results(results, "Press ENTER / ✕ to go back to the lobby   ·   ESC to leave" if Net.is_host() else "Waiting for the host   ·   ESC to leave")
	else:
		hud.show_results(results)
	finished.emit(results)


func _on_wrecked(reason: String, v: Vehicle) -> void:
	if Game.autopilot() and not Game.demo():
		print("  WRECK %s (%s) %s at main %d" % [v.racer_name, v.def.id, reason, _state[v].main])
	var size: float = {"overheat": 1.5, "flipped": 0.7}.get(reason, 1.0)
	var where := v.husk.global_position if v.husk else v.global_position
	var watched := v == camera.target
	var tumble := v.husk.get_node("Tumble") as Tumble
	tumble.watched = watched
	tumble.dust_color = Tumble.airborne(v.dust_color)
	tumble.blew_up.connect(_blow_up.bind(size, tumble.dust_color, watched, reason))
	# The hit itself: metal folding up. The bang comes when the fuel catches.
	if reason != "overheat":
		var crunch := "rollover" if reason == "flipped" else "car_tbone"
		if v == player:
			Sfx.play(crunch, 0.9, 2.0)
		else:
			Sfx.play_at(crunch, where, 0.9, 0.0, 35.0)
	if v == player:
		hud.wrecked(reason)
	if watched:
		_slow_motion(0.3, 0.45)
	# Bits of the car coming back down a moment later.
	get_tree().create_timer(0.35).timeout.connect(func():
		Sfx.play_at("debris", where, 1.0, 0.0 if watched else -4.0, 25.0, 1.0 if size > 1.0 else 0.7, watched))


## The tank of a wrecked vehicle goes up.
func _blow_up(at: Vector3, going: Vector3, size: float, dust: Color, watched: bool, reason: String) -> void:
	var explosion := preload("res://scripts/explosion.gd").new()
	explosion.dust_color = dust
	explosion.drift = Vector3(going.x, maxf(going.y, 0.0) * 0.3, going.z).limit_length(22.0) * 0.6
	add_child(explosion)
	explosion.burst(at, size)
	var sound := "wreck" if reason == "overheat" else "explosion"
	if watched:
		Sfx.play(sound, 1.0, 0.0)
		_slow_motion(0.22, 0.55)
	else:
		Sfx.play_at(sound, at, 1.0, 1.0, 55.0)


var _slowmo: Tween


## The crash you're watching plays out in slow motion for a moment.
func _slow_motion(pace: float, hold: float) -> void:
	if _net:
		return   # the others' clocks go on
	if _slowmo and _slowmo.is_valid():
		_slowmo.kill()
	Engine.time_scale = pace
	_slowmo = create_tween().set_ignore_time_scale(true)
	_slowmo.tween_interval(hold)
	_slowmo.tween_method(func(t: float): Engine.time_scale = t, pace, 1.0, 0.8)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _on_landed(impact: float, v: Vehicle) -> void:
	if impact < 5.0:
		return
	var strength := clampf(impact / 20.0, 0.2, 1.0)
	var sound: String = {"rig": "landing_rig", "plugger": "landing_rig", "bike": "landing_bike", "atv": "landing_bike"}.get(VehicleDefs.kind(v.def), "landing")
	if v == player:
		Sfx.play(sound, 1.0, -4.0 + strength * 5.0, strength)
		camera.shake(0.25 + strength * 0.6)
	else:
		Sfx.play_at(sound, v.global_position, 1.0, -4.0 + strength * 4.0, 18.0, strength)


## Which crash sound fits what was hit, and how hard.
static func _hit_sound(v: Vehicle, strength: float) -> String:
	match v.hit_kind:
		"vehicle":
			return "car_tbone" if strength > 0.6 else "car_hit"
		"rock":
			return "rock_hit" if strength > 0.3 else "pebble"
		"metal":
			return "car_hit"
		"rubber":
			return "wheel_bounce"
		"wood":
			return "wall_hit" if strength > 0.3 else "body_thud"
	# The ground: only a hard one is worth a sound, and it's the body rolling over.
	return "rollover" if strength > 0.5 else ""


func _on_hit(strength: float, v: Vehicle) -> void:
	var sound := _hit_sound(v, strength)
	if sound == "":
		return
	if v == player:
		Sfx.play(sound, 1.0, -2.0 + strength * 6.0, strength)
		camera.shake(0.3 + strength * 0.8)
		if Settings.get_value("game/rumble"):
			Input.start_joy_vibration(0, 0.4 * strength, 0.8 * strength, 0.25)
	else:
		Sfx.play_at(sound, v.global_position, 1.0, -4.0 + strength * 6.0, 14.0, strength)


func _unhandled_input(event: InputEvent) -> void:
	if Game.demo():
		# Nobody drives in the demo: any button takes you to the garage to pick a vehicle.
		if (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
			Game.stop_demo()
			Game.to_garage()
		return
	if event.is_action_pressed("pause") and not over:
		var menu := preload("res://scripts/pause_menu.gd").new()
		add_child(menu)
	elif over and _net:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			Net.leave()
			Game.to_title()
		elif event.is_action_pressed("ui_accept") and Net.is_host():
			Net.return_to_lobby()
	elif over and (event.is_action_pressed("ui_accept") or event.is_action_pressed("pause")):
		Game.to_title()


# --- Network race: what the other machines tell this one (see Net) ----------------------

func net_state(v: Vehicle, s: Dictionary) -> void:
	(v.get_node("Driver") as RemoteDriver).receive(s)
	_laps[v] = s.laps
	v.progress = s.progress
	if s.best_lap > 0.0:
		_best_lap[v] = s.best_lap


func net_finish(v: Vehicle, time: float, best: float) -> void:
	if not _finish.has(v):
		_finish[v] = time
		_best_lap[v] = best
		if not over:
			hud.note("%s has finished" % v.racer_name, 3.0)


## Host: nobody waits for ever.
func _net_referee(delta: float) -> void:
	if over or not started or not Net.is_host():
		return
	var players := vehicles.filter(func(v): return Net.grid[vehicles.find(v)].human)
	if players.any(func(v): return _finish.has(v)):
		_net_wait += delta
	if players.all(func(v): return _finish.has(v)):
		_net_home += delta
	if _finish.size() == vehicles.size() or _net_home > NET_AI_LIMIT or _net_wait > NET_PLAYER_LIMIT:
		Net.send_over(standings().map(func(v): return [vehicles.find(v), _finish.get(v, -1.0), _best_lap.get(v, 0.0)]))


## The host has settled the order; everyone shows the same one.
func net_over(order: Array) -> void:
	if over or order.size() != vehicles.size():
		return
	_finish.clear()
	for row in order:
		var v := vehicles[clampi(int(row[0]), 0, vehicles.size() - 1)]
		_net_order.append(v)
		if row[1] >= 0.0:
			_finish[v] = float(row[1])
		_best_lap[v] = float(row[2])
	_end_race()


## Somebody left. The host's AI drives on; on the other machines nothing changes but the name on it.
func net_take_over(v: Vehicle) -> void:
	hud.note("%s has left the race" % v.racer_name)
	if not Net.is_host() or not v.remote:
		return
	v.set_remote(false)
	v.assisted = false
	var link := v.get_node("Driver")
	v.remove_child(link)
	link.queue_free()
	var ai := AIDriver.new()
	ai.name = "Driver"
	v.add_child(ai)
	ai.setup(self, Game.difficulty().skill[1], 0.0)
	# From here its laps are counted on this machine.
	_sector[v] = clampi(int(4.0 * fposmod(v.progress, 1.0)), 0, 3) if v.progress >= _laps[v] else 0
	_lap_start[v] = race_time


func net_joined(who: String) -> void:
	hud.note("%s has joined. Press ESC to start again together" % who, 8.0)


## The menu is open: the race goes on without anyone at the wheel.
func hold_controls(held: bool) -> void:
	var driver := player.get_node_or_null("Driver") as PlayerDriver
	if driver == null:
		return
	driver.set_physics_process(not held)
	if held:
		player.throttle_in = 0.0
		player.brake_in = 0.0
		player.steer_in = 0.0
		player.boost_in = false
		player.handbrake_in = false


func _nearest_player(v: Vehicle) -> Vehicle:
	var best: Vehicle = null
	for i in vehicles.size():
		var o := vehicles[i]
		if Net.grid.size() == vehicles.size() and Net.grid[i].human and not _finish.has(o) and (best == null or absf(o.progress - v.progress) < absf(best.progress - v.progress)):
			best = o
	return best
