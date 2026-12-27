class_name Wayside
extends Node3D

## What makes each track a place of its own, beside the road: a swamp's reeds, mossy cypresses
## and mist; sandstone hoodoos; saguaros, telegraph lines and nodding oil pumps; blocks of blue
## ice and marker poles. The track's env names its "wayside". All of it stands clear of every
## line through the track, and anything big enough to stop a car has a collider.

const TILE := 110.0

var race
var terrain: Terrain
var rng := RandomNumberGenerator.new()
var _bodies := {}


func build(p_race) -> void:
	race = p_race
	terrain = race.terrain
	name = "Wayside"
	rng.seed = hash(race.track.id) + 4
	match String(race.track.env.get("wayside", "")):
		"swamp": _swamp()
		"mesa": _mesa()
		"desert": _desert()
		"ice": _ice()


# --- where things may stand --------------------------------------------------------------------

## About `per_100m` spots for every 100 m of road and side, `near` to `far` metres from its edge,
## with nothing drivable within `clear` metres: [Vector3].
func _spots(per_100m: float, near: float, far: float, clear: float, steepest := 0.86, wet := false, bias := 1.6) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for line in [race.track.main] + race.track.branches:
		var pace: float = line.points[0].distance_to(line.points[1])
		for i in line.size():
			for side in [-1.0, 1.0]:
				if rng.randf() > per_100m * pace / 100.0:
					continue
				var off: float = line.width[i] * 0.5 + near + pow(rng.randf(), bias) * (far - near)
				var p: Vector3 = line.points[i] + line.rights[i] * side * off
				if _free(p, clear, steepest, wet):
					p.y = terrain.height_at(p.x, p.z)
					out.append(p)
	return out


func _free(p: Vector3, clear: float, steepest: float, wet: bool) -> bool:
	if terrain.normal_at(p.x, p.z).y < steepest:
		return false
	var y := terrain.height_at(p.x, p.z)
	if not wet and terrain.in_water(Vector3(p.x, y, p.z)):
		return false
	for k in 9:
		var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * (clear if k < 8 else 0.0)
		var s := terrain.splat_at(q.x, q.z)
		if s.r > 0.08 or s.g > (0.6 if wet else 0.08):
			return false
	# The festival and the spectators keep their ground.
	var main: Track.Line = race.track.main
	if Vector2(p.x - main.points[0].x, p.z - main.points[0].z).length() < 190.0:
		return false
	for s in race.track.props.get("spectators", []):
		if Vector2(p.x - s[0], p.z - s[2]).length() < 26.0:
			return false
	return true


func _body(sound: String) -> StaticBody3D:
	if not _bodies.has(sound):
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		b.set_meta("sound", sound)
		add_child(b)
		_bodies[sound] = b
	return _bodies[sound]


func _post(at: Vector3, radius: float, height: float, sound: String) -> void:
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = radius
	c.height = height
	cs.shape = c
	cs.position = at + Vector3.UP * height * 0.5
	_body(sound).add_child(cs)


## Many copies of `meshes` (picked at random), tiled so that what's out of view is skipped.
func _scatter(meshes: Array, mat: Material, xforms: Array, reach: float, shadows := true) -> void:
	var tiles := {}
	for x: Transform3D in xforms:
		var key := Vector3i(floori(x.origin.x / TILE), floori(x.origin.z / TILE), 0)
		# Two shapes to a tile, a different pair in the next: variety without a draw call for each.
		key.z = (absi(key.x * 3 + key.y * 5) + rng.randi() % 2) % meshes.size()
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append(x)
	for key in tiles:
		var list: Array = tiles[key]
		var mid := Vector3((key.x + 0.5) * TILE, list[0].origin.y, (key.y + 0.5) * TILE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i].translated(-mid))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.position = mid
		mmi.visibility_range_end = reach
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _turned(p: Vector3, size: float, lean := 0.0, sink := 0.0) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	if lean > 0.0:
		b = Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf() * lean) * b
	return Transform3D(b.scaled(Vector3.ONE * size), p - Vector3.UP * sink * size)


# --- the swamp ---------------------------------------------------------------------------------

func _swamp() -> void:
	var level := float(race.track.env.get("swamp_level", 19.0)) + 5.0
	var plant := FxLib.shader("res://shaders/ground_plant.gdshader", {"reach": 170.0, "gust": 0.9})
	var reeds := []
	for c in _spots(34.0, 1.2, 34.0, 1.2, 0.9, true):
		if c.y > level:
			continue
		for k in rng.randi_range(4, 11):   # reeds grow in beds
			var q := c + Vector3(rng.randfn(0.0, 2.0), 0, rng.randfn(0.0, 2.0))
			var s := terrain.splat_at(q.x, q.z)
			if s.r > 0.1:
				continue
			q.y = terrain.height_at(q.x, q.z)
			reeds.append(_turned(q, rng.randf_range(0.7, 1.25), 0.12, 0.05))
	_scatter([_reed_mesh(1), _reed_mesh(2), _reed_mesh(3)], plant, reeds, 180.0, false)

	var trees := []
	for p in _spots(22.0, 5.0, 85.0, 4.0, 0.88, true, 1.35):
		if p.y > level + 6.0:
			continue
		var s := rng.randf_range(0.7, 1.3)
		trees.append(_turned(p, s, 0.1, 0.3))
		_post(p, 0.55 * s, 7.0, "wood")
	var wood := FxLib.shader("res://shaders/tree.gdshader", {"sway": 0.7})
	_scatter([_cypress_mesh(1, true), _cypress_mesh(2, true), _cypress_mesh(3, false), _cypress_mesh(4, true)], wood, trees, 520.0)

	var logs := []
	for p in _spots(3.0, 4.0, 26.0, 5.5, 0.93, true):
		if p.y < level + 4.0:
			logs.append(_turned(p, rng.randf_range(0.8, 1.3), 0.06, 0.0))
			var cs := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.38
			cap.height = 7.5
			cs.shape = cap
			cs.transform = logs[-1].orthonormalized() * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.25, 0))
			_body("wood").add_child(cs)
	_scatter([_log_mesh(1), _log_mesh(2)], wood, logs, 260.0)
	_mist(level)


## A clump of tall reeds, a few of them bulrushes with their brown heads.
static func _reed_mesh(seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 13:
		var a := r.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var across := Vector3(-out.z, 0, out.x) * r.randf_range(0.014, 0.024)
		var root := Vector3(r.randfn(0, 0.16), -0.1, r.randfn(0, 0.16))
		var tall := r.randf_range(1.2, 2.3)
		var bend := r.randf_range(0.05, 0.5)
		var low := Color(0.17, 0.19, 0.08, 0.0)
		var tip := Color(0.5, 0.47, 0.22, 1.0).lerp(Color(0.33, 0.42, 0.16, 1.0), r.randf())
		var pts := [root, root + out * bend * 0.12 + Vector3.UP * tall * 0.4, root + out * bend * 0.45 + Vector3.UP * tall * 0.75, root + out * bend + Vector3.UP * tall * 0.98]
		st.set_normal(out)
		for k in 3:
			var c0 := low.lerp(tip, k / 3.0)
			var c1 := low.lerp(tip, (k + 1) / 3.0)
			var w0 := across * (1.0 - k * 0.25)
			var w1 := across * (1.0 - (k + 1) * 0.31)
			for v in [[pts[k] - w0, c0], [pts[k] + w0, c0], [pts[k + 1] + w1, c1], [pts[k] - w0, c0], [pts[k + 1] + w1, c1], [pts[k + 1] - w1, c1]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
		if i % 4 == 0:   # a bulrush head near the top of its stem
			var foot: Vector3 = pts[2]
			var up: Vector3 = (pts[3] - pts[2]).normalized()
			var brown := Color(0.25, 0.14, 0.07, 0.8)
			for k in 5:
				var o0 := Vector3(cos(k * TAU / 5), 0, sin(k * TAU / 5)) * 0.032
				var o1 := Vector3(cos((k + 1) * TAU / 5), 0, sin((k + 1) * TAU / 5)) * 0.032
				st.set_color(brown)
				st.set_normal(o0.normalized())
				for v in [foot + o0, foot + o1, foot + o1 + up * 0.24, foot + o0, foot + o1 + up * 0.24, foot + o0 + up * 0.24]:
					st.add_vertex(v)
	return st.commit()


## A bald cypress: a trunk flaring into buttress roots, a few heavy limbs, thin foliage and long
## beards of moss. Drawn by tree.gdshader (UV2.x: 0 bark, 2 leaves).
static func _cypress_mesh(seed_: int, leafy: bool) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tall := r.randf_range(10.0, 15.0)
	var sides := 14
	var phase := r.randf() * TAU
	var lean := Vector3(r.randf_range(-0.9, 0.9), 0, r.randf_range(-0.9, 0.9))
	var rings := []
	for i in 11:
		var t := i / 10.0
		var row := []
		for k in sides + 1:
			var a := TAU * k / sides
			var flare := exp(-t * 11.0)
			var rad := 0.36 * (1.0 - t * 0.8) + flare * (0.55 + 0.5 * maxf(cos(a * 5.0 + phase), -0.3))
			rad *= 1.0 + 0.07 * sin(a * 3.0 + i * 1.7)
			row.append(Vector3(cos(a) * rad, tall * t, sin(a) * rad) + lean * t * t)
		rings.append(row)
	for i in 10:
		for k in sides:
			var damp := clampf(1.0 - i / 3.0, 0.0, 1.0)
			var bark := Color(0.12, 0.105, 0.085).lerp(Color(0.045, 0.045, 0.028), damp)
			_face(st, rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k], bark, float(k) / sides, i / 10.0)
	# Knees: stubs of root standing up round the foot.
	for k in 6:
		var a := r.randf() * TAU
		var foot := Vector3(cos(a), 0, sin(a)) * r.randf_range(1.2, 2.3)
		_limb(st, foot - Vector3.UP * 0.2, foot + Vector3(r.randf_range(-0.1, 0.1), r.randf_range(0.3, 0.8), 0.05), 0.15, 0.04, Color(0.06, 0.055, 0.04))
	for k in 9:
		var t := r.randf_range(0.42, 0.98)
		var a := k * 2.4 + r.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), r.randf_range(0.05, 0.45), sin(a)).normalized()
		var from := Vector3.UP * tall * t + lean * t * t
		var elbow := from + out * r.randf_range(1.1, 2.3) * (1.25 - t * 0.6)
		var to := elbow + (out + Vector3(r.randf_range(-0.5, 0.5), r.randf_range(-0.3, 0.4), r.randf_range(-0.5, 0.5))).normalized() * r.randf_range(0.8, 1.7)
		_limb(st, from, elbow, 0.13 * (1.3 - t * 0.6), 0.075, Color(0.115, 0.1, 0.08))
		_limb(st, elbow, to, 0.075, 0.025, Color(0.115, 0.1, 0.08))
		for j in (7 if leafy else 1):
			var at := from.lerp(elbow, r.randf_range(0.5, 1.0)) if j % 2 else elbow.lerp(to, r.randf_range(0.2, 1.1))
			_card(st, at + Vector3(r.randf_range(-0.5, 0.5), r.randf_range(-0.1, 0.5), r.randf_range(-0.5, 0.5)), Vector3(r.randf_range(-1, 1), r.randf_range(-0.3, 0.3), r.randf_range(-1, 1)).normalized() * 0.85, Vector3(r.randf_range(-0.7, 0.7), r.randf_range(0.2, 0.7), r.randf_range(-0.7, 0.7)).normalized() * 0.75, Color(0.075, 0.1, 0.03).lerp(Color(0.13, 0.12, 0.04), r.randf()), r.randf())
		for j in 4:   # moss
			var at := from.lerp(elbow, r.randf_range(0.35, 1.0)) if j % 2 else elbow.lerp(to, r.randf())
			var long := r.randf_range(0.6, 1.7)
			var w := r.randf() * TAU
			_card(st, at - Vector3.UP * long * 0.95, Vector3(cos(w), 0, sin(w)) * r.randf_range(0.14, 0.3), Vector3.UP * long, Color(0.15, 0.165, 0.115), r.randf())
	return st.commit()


## A fallen trunk half in the mud, its root plate torn up at one end.
static func _log_mesh(seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.075, 0.062, 0.045)
	var pts := []
	for i in 6:
		pts.append(Vector3(r.randf_range(-0.12, 0.12), 0.24 + r.randf_range(-0.05, 0.05), lerpf(-3.8, 3.8, i / 5.0)))
	for i in 5:
		_limb(st, pts[i], pts[i + 1], 0.42 - i * 0.045, 0.375 - i * 0.045, bark.lerp(Color(0.06, 0.08, 0.025), r.randf() * 0.6))
	for k in 11:
		var a := r.randf() * TAU
		_limb(st, pts[0], pts[0] + Vector3(cos(a) * 1.1, sin(a) * 1.0, r.randf_range(-0.7, 0.1)) * r.randf_range(0.7, 1.2), 0.15, 0.02, bark * 0.8)
	for k in 5:
		var from: Vector3 = pts[2 + k % 4]
		_limb(st, from, from + Vector3(r.randf_range(-0.8, 0.8), r.randf_range(0.5, 1.5), r.randf_range(0.0, 0.7)), 0.09, 0.02, bark * 1.3)
	return st.commit()


## A four-sided face for tree.gdshader, wound outward from the y axis, with smooth normals.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, u: float, v: float) -> void:
	var mid := Vector3(0, 0, 0)
	st.set_color(col)
	st.set_uv2(Vector2(0, 0.3))
	for q in [[a, 0, 0], [c, 1, 1], [b, 1, 0], [a, 0, 0], [d, 0, 1], [c, 1, 1]]:
		var p: Vector3 = q[0]
		st.set_normal(Vector3(p.x - mid.x, 0.1, p.z - mid.z).normalized())
		st.set_uv(Vector2(u + q[1] * 0.07, v + q[2] * 0.1))
		st.add_vertex(p)


static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	st.set_color(col)
	st.set_uv2(Vector2(0, 0.6))
	for k in 7:
		var o0 := x * cos(k * TAU / 7) + z * sin(k * TAU / 7)
		var o1 := x * cos((k + 1) * TAU / 7) + z * sin((k + 1) * TAU / 7)
		for q in [[a + o0 * r0, o0, 0], [a + o1 * r0, o1, 0], [b + o1 * r1, o1, 1], [a + o0 * r0, o0, 0], [b + o1 * r1, o1, 1], [b + o0 * r1, o0, 1]]:
			st.set_normal(q[1])
			st.set_uv(Vector2(k / 7.0, q[2]))
			st.add_vertex(q[0])


## A card of leaves standing on `foot`, `half` to each side and `up` tall.
static func _card(st: SurfaceTool, foot: Vector3, half: Vector3, up: Vector3, col: Color, seed_: float) -> void:
	st.set_color(col)
	st.set_uv2(Vector2(2.0, seed_))
	var n := (Vector3(foot.x, 0.0, foot.z) * 0.3 + Vector3.UP).normalized()
	for q in [[foot - half, 0, 0], [foot + half, 1, 0], [foot + half + up, 1, 1], [foot - half, 0, 0], [foot + half + up, 1, 1], [foot - half + up, 0, 1]]:
		st.set_normal(n)
		st.set_uv(Vector2(q[1], q[2]))
		st.add_vertex(q[0])


## Banks of mist lying over the low ground, drifting slowly.
func _mist(level: float) -> void:
	var at := []
	for p in _spots(3.6, 6.0, 70.0, 1.0, 0.9, true, 1.0):
		if p.y < level:
			at.append(p)
	if at.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(34.0, 7.5)
	mm.mesh = q
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.4)), at[i] + Vector3.UP * 1.6))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Mist"
	mmi.multimesh = mm
	mmi.material_override = FxLib.shader("res://shaders/mist_bank.gdshader")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# --- rock: hoodoos, slabs, ice -----------------------------------------------------------------

## Triplanar rock, tinted by the mesh's own bands.
func _stone_material(tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = tint
	m.albedo_texture = load("res://assets/textures/rock_face/diff.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/rock_face/nor_gl.jpg")
	m.roughness = 0.95
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 5.0
	return m


func _mesa() -> void:
	var env: Dictionary = race.track.env
	var pale := WorldEnv._color(env, "band_pale", Color(0.93, 0.7, 0.52))
	var deep := WorldEnv._color(env, "band_deep", Color(0.44, 0.22, 0.24))
	var stone := _stone_material(Color(1.95, 2.35, 2.6))
	var spires := []
	for p in _spots(5.0, 8.0, 85.0, 6.0, 0.88, false, 1.1):
		for k in rng.randi_range(1, 4):   # they stand in families
			var q := p + Vector3(rng.randfn(0, 4.5), 0, rng.randfn(0, 4.5)) if k > 0 else p
			if k > 0 and not _free(q, 6.0, 0.85, false):
				continue
			q.y = terrain.height_at(q.x, q.z)
			var s := rng.randf_range(0.35, 1.0) if k > 0 else rng.randf_range(0.6, 1.35)
			spires.append(_turned(q, s, 0.05, 0.4))
			_post(q, 1.5 * s, 10.0 * s, "rock")
	_scatter([_hoodoo_mesh(1, pale, deep), _hoodoo_mesh(2, pale, deep), _hoodoo_mesh(3, pale, deep), _hoodoo_mesh(4, pale, deep)], stone, spires, 800.0)
	var slabs := []
	for p in _spots(16.0, 2.0, 40.0, 1.8, 0.8):
		slabs.append(_turned(p, 0.25 + 0.9 * pow(rng.randf(), 2.5), 0.25, 0.12))
		if slabs[-1].basis.get_scale().x > 0.75:
			_post(p, 1.0, 0.9, "rock")
	_scatter([_slab_mesh(1, pale, deep), _slab_mesh(2, pale, deep), _slab_mesh(3, pale, deep)], stone, slabs, 220.0, false)


## A column of soft banded stone under a harder cap, about 11 m tall.
static func _hoodoo_mesh(seed_: int, pale: Color, deep: Color) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 31
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 0.35
	var tall := r.randf_range(8.0, 12.5)
	var rows := 34
	var sides := 18
	var grid := []
	var cols := []
	for i in rows + 1:
		var t := float(i) / rows
		var y := t * tall
		var bed := noise.get_noise_1d(y * 1.7) * 0.6 + noise.get_noise_1d(y * 5.0 + 50.0) * 0.4 + 0.5
		var girth := lerpf(2.3, 1.05, smoothstep(0.0, 0.8, t)) * lerpf(0.8, 1.12, smoothstep(0.25, 0.75, bed))
		if t > 0.82:
			girth = lerpf(1.45, 0.35, pow(smoothstep(0.84, 1.0, t), 2.0))   # the cap overhangs its neck
		var row := []
		for k in sides:
			var a := TAU * k / sides
			var d := Vector3(cos(a), 0, sin(a))
			var g := girth * (1.0 + 0.6 * noise.get_noise_3d(d.x * 3.0, y * 0.45, d.z * 3.0) + 0.16 * noise.get_noise_3d(d.x * 9.0, y * 3.0, d.z * 9.0))
			row.append(d * g + Vector3(sin(t * 2.0 + seed_) * 0.5 * t, y, cos(t * 1.7 + seed_) * 0.4 * t))
		grid.append(row)
		cols.append(deep.lerp(pale, smoothstep(0.2, 0.55, bed) * 0.8 + 0.2).lerp(pale, 0.35 if t > 0.82 else 0.0))
	return _skin(grid, cols)


## A broken plate of sandstone.
static func _slab_mesh(seed_: int, pale: Color, deep: Color) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 13
	var sides := 9
	var rim := []
	for k in sides:
		rim.append(r.randf_range(0.75, 1.35))
	var grid := []
	var cols := []
	for h in [[-0.3, 1.02], [0.12, 1.0], [0.2, 0.93], [0.42, 0.98], [0.62, 0.9], [0.68, 0.72], [0.7, 0.05]]:
		var row := []
		for k in sides:
			var a := TAU * k / sides
			row.append(Vector3(cos(a) * rim[k] * 1.5, 0, sin(a) * rim[k]) * h[1] + Vector3(0, h[0] + r.randf_range(-0.03, 0.03), 0))
		grid.append(row)
		cols.append(deep.lerp(pale, r.randf_range(0.3, 1.0)))
	return _skin(grid, cols)


## Rows of points, bottom to top, closed round into a faceted skin.
static func _skin(grid: Array, cols: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = grid[0].size()
	for i in grid.size() - 1:
		for k in n:
			var j := (k + 1) % n
			for q in [[i, k], [i + 1, j], [i, j], [i, k], [i + 1, k], [i + 1, j]]:
				st.set_color(cols[q[0]])
				st.add_vertex(grid[q[0]][q[1]])
	st.generate_normals()
	return st.commit()


func _ice() -> void:
	var glass := FxLib.shader("res://shaders/ice_block.gdshader")
	var blocks := []
	for p in _spots(5.0, 5.0, 55.0, 4.5, 0.84):
		for k in rng.randi_range(1, 4):
			var q := p + Vector3(rng.randfn(0, 2.4), 0, rng.randfn(0, 2.4)) if k > 0 else p
			if k > 0 and not _free(q, 4.5, 0.8, false):
				continue
			q.y = terrain.height_at(q.x, q.z)
			var s := rng.randf_range(0.35, 1.0) if k > 0 else rng.randf_range(0.8, 1.9)
			blocks.append(_turned(q, s, 0.4, 0.35))
			if s > 0.6:
				_post(q, 1.0 * s, 2.0 * s, "rock")
	_scatter([_ice_mesh(1), _ice_mesh(2), _ice_mesh(3), _ice_mesh(4)], glass, blocks, 300.0)
	# Snow poles down both sides of the road: orange, with a white band.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in [[-0.4, 1.5, Color(0.8, 0.2, 0.03)], [1.5, 1.72, Color(0.9, 0.9, 0.88)], [1.72, 2.1, Color(0.8, 0.2, 0.03)]]:
		_limb(st, Vector3.UP * b[0], Vector3.UP * b[1], 0.035, 0.035, b[2])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	var poles := []
	var line: Track.Line = race.track.main
	for i in range(0, line.size(), 11):
		for side in [-1.0, 1.0]:
			var p: Vector3 = line.points[i] + line.rights[i] * side * (line.width[i] * 0.5 + 2.6)
			if _free(p, 1.0, 0.8, false):
				p.y = terrain.height_at(p.x, p.z)
				poles.append(_turned(p, 1.0, 0.16))
	_scatter([st.commit()], mat, poles, 240.0, false)


## A tilted block of ice: a few big flat faces.
static func _ice_mesh(seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 7
	var grid := []
	var rim := []
	for k in 6:
		rim.append(r.randf_range(0.75, 1.15))
	var lean := Vector3(r.randf_range(-0.5, 0.5), 0, r.randf_range(-0.5, 0.5))
	for h in [[-0.4, 1.0], [0.9, 1.0], [2.0, 0.8], [2.5, 0.42], [2.62, 0.02]]:
		var row := []
		for k in 6:
			var a := TAU * k / 6
			row.append(Vector3(cos(a), 0, sin(a) * 0.8) * rim[k] * h[1] + lean * h[0] * 0.5 + Vector3.UP * (h[0] + r.randf_range(-0.22, 0.22) * (1.0 if h[0] > 1.0 else 0.0)))
		grid.append(row)
	return _skin(grid, [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])


# --- the desert --------------------------------------------------------------------------------

func _desert() -> void:
	var cacti := []
	for p in _spots(14.0, 4.5, 80.0, 3.5, 0.9, false, 1.2):
		var s := rng.randf_range(0.55, 1.25)
		cacti.append(_turned(p, s, 0.05, 0.1))
		_post(p, 0.3 * s, 4.0 * s, "wood")
	var green := StandardMaterial3D.new()
	green.vertex_color_use_as_albedo = true
	green.roughness = 0.85
	_scatter([_saguaro_mesh(1), _saguaro_mesh(2), _saguaro_mesh(3), _saguaro_mesh(4)], green, cacti, 420.0)
	_telegraph()
	var n := 0
	for p in _spots(1.6, 26.0, 75.0, 9.0, 0.95, false, 0.8):
		if n == 6:
			break
		n += 1
		_pump(p)


## A saguaro: a ribbed column with arms that reach out and turn up.
static func _saguaro_mesh(seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tall := r.randf_range(3.6, 6.0)
	var trunk := []
	for i in 9:
		var t := i / 8.0
		trunk.append([Vector3(sin(t * 2.0) * 0.08, tall * t - 0.2, 0), 0.27 * (0.82 + 0.3 * sin(t * PI))])
	_ribbed(st, trunk)
	for k in r.randi_range(1, 4):
		var a := k * 2.2 + r.randf()
		var out := Vector3(cos(a), 0, sin(a))
		var y := tall * r.randf_range(0.32, 0.62)
		var reach := r.randf_range(0.5, 0.75)
		var up := r.randf_range(0.8, 2.0)
		_ribbed(st, [[Vector3.UP * y, 0.13], [Vector3.UP * (y + 0.02) + out * reach * 0.6, 0.15], [Vector3.UP * (y + 0.12) + out * reach * 0.92, 0.16], [Vector3.UP * (y + 0.4) + out * reach, 0.165], [Vector3.UP * (y + up * 0.7) + out * reach, 0.17], [Vector3.UP * (y + up) + out * reach, 0.13]])
	return st.commit()


static func _ribbed(st: SurfaceTool, path: Array) -> void:
	const SIDES := 24
	var rows := []
	var last: Array = path[-1]
	var dir: Vector3 = (last[0] - path[-2][0]).normalized()
	path = path + [[last[0] + dir * last[1] * 0.7, last[1] * 0.65], [last[0] + dir * last[1], 0.005]]
	for i in path.size():
		var y: Vector3 = (path[mini(i + 1, path.size() - 1)][0] - path[maxi(i - 1, 0)][0]).normalized()
		var x := y.cross(Vector3(0.31, 0.12, 0.94)).normalized()
		var z := x.cross(y)
		var row := []
		for k in SIDES:
			var a := TAU * k / SIDES
			var d := x * cos(a) + z * sin(a)
			row.append([path[i][0] + d * path[i][1] * (1.0 if k % 2 else 0.84), d, k % 2])
		rows.append(row)
	for i in rows.size() - 1:
		for k in SIDES:
			var j := (k + 1) % SIDES
			for q in [[i, k], [i, j], [i + 1, j], [i, k], [i + 1, j], [i + 1, k]]:
				var v: Array = rows[q[0]][q[1]]
				st.set_color(Color(0.16, 0.2, 0.085) if v[2] else Color(0.05, 0.075, 0.035))
				st.set_normal(v[1])
				st.add_vertex(v[0])


## A line of old telegraph poles beside the road, some leaning, the wires sagging between them.
func _telegraph() -> void:
	var line: Track.Line = race.track.main
	var pace: float = line.points[0].distance_to(line.points[1])
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.2, 0.15, 0.115)
	wood.roughness = 1.0
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(0.03, 0.03, 0.03)
	var kit := Festival.Kit.new()
	var last := []
	var count := 0
	for i in range(0, line.size(), maxi(int(38.0 / pace), 1)):
		var p: Vector3 = line.points[i] + line.rights[i] * (line.width[i] * 0.5 + 9.0)
		var tops := []
		if _free(p, 5.0, 0.88, false):
			p.y = terrain.height_at(p.x, p.z)
			var lean := Vector3(rng.randfn(0, 0.05), 1, rng.randfn(0, 0.05)).normalized()
			var top := p + lean * 7.6
			var arm: Vector3 = line.rights[i]
			kit.materials["wood"] = wood
			kit.materials["wire"] = wire
			kit.tube("wood", p - lean * 0.6, top, 0.13)
			kit.tube("wood", top - lean * 0.6 - arm * 1.1, top - lean * 0.6 + arm * 1.1, 0.065)
			_post(p, 0.2, 7.0, "wood")
			for x in [-1.0, 0.45, 1.0]:
				tops.append(top - lean * 0.45 + arm * x)
			if not last.is_empty() and last[0].distance_to(tops[0]) < 60.0:
				for w in 3:
					if rng.randf() < 0.12:
						continue
					var from: Vector3 = last[w]
					for k in 8:
						var a: Vector3 = from.lerp(tops[w], k / 8.0) - Vector3.UP * 4.4 * (k / 8.0) * (1.0 - k / 8.0)
						var b: Vector3 = from.lerp(tops[w], (k + 1) / 8.0) - Vector3.UP * 4.4 * ((k + 1) / 8.0) * (1.0 - (k + 1) / 8.0)
						kit.tube("wire", a, b, 0.016)
			count += 1
		last = tops
		if count >= 8 and not kit.tools.is_empty():
			_add_kit(kit)
			kit = Festival.Kit.new()
			count = 0
	if not kit.tools.is_empty():
		_add_kit(kit)


func _add_kit(kit: Festival.Kit) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.visibility_range_end = 900.0
	add_child(mi)


## An oil pump, still nodding after everyone has gone.
func _pump(at: Vector3) -> void:
	var rust := StandardMaterial3D.new()
	rust.albedo_texture = load("res://assets/textures/rusty_metal_02/diff.jpg")
	rust.uv1_triplanar = true
	rust.uv1_scale = Vector3.ONE * 0.6
	rust.roughness = 0.85
	var root := Node3D.new()
	root.position = at
	root.rotation.y = rng.randf() * TAU
	add_child(root)
	var kit := Festival.Kit.new()
	kit.materials["r"] = rust
	kit.box("r", Transform3D(Basis(), Vector3(0, 0.1, 0.6)), Vector3(1.8, 0.5, 8.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			kit.tube("r", Vector3(sx * 0.8, 0.2, sz * 1.3), Vector3(sx * 0.12, 4.6, 0), 0.11)
	kit.box("r", Transform3D(Basis(), Vector3(0, 0.95, 3.4)), Vector3(1.1, 1.3, 1.6))
	kit.tube("r", Vector3(0, 0, -3.1), Vector3(0, 1.7, -3.1), 0.14)
	var still := MeshInstance3D.new()
	still.mesh = kit.commit()
	root.add_child(still)
	var beam := Node3D.new()
	beam.position = Vector3(0, 4.7, 0)
	root.add_child(beam)
	var kb := Festival.Kit.new()
	kb.materials["r"] = rust
	kb.box("r", Transform3D(), Vector3(0.36, 0.5, 6.4))
	for k in 5:   # the horse head
		var a := lerpf(-0.6, 0.6, k / 4.0)
		kb.box("r", Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, sin(a) * 1.2, -3.1 - cos(a) * 0.35)), Vector3(0.4, 0.62, 0.75))
	kb.box("r", Transform3D(Basis(), Vector3(0, -0.5, 3.0)), Vector3(1.3, 1.1, 0.7))
	kb.tube("r", Vector3(0, -0.3, -3.6), Vector3(0, -3.2, -3.4), 0.03)
	var bm := MeshInstance3D.new()
	bm.mesh = kb.commit()
	beam.add_child(bm)
	var tw := beam.create_tween().set_loops()
	beam.rotation.x = -0.22
	tw.tween_property(beam, "rotation:x", 0.22, rng.randf_range(2.0, 2.8)).set_trans(Tween.TRANS_SINE)
	tw.tween_property(beam, "rotation:x", -0.22, rng.randf_range(2.0, 2.8)).set_trans(Tween.TRANS_SINE)
	_post(at, 2.6, 4.0, "metal")
