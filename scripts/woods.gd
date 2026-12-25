class_name Woods
extends Node3D

## The forest on a mountain where things grow: spruces and old pines with birches among them,
## bushes and saplings at their feet, fallen logs and stumps. The trees are those of Neon
## Velocity's forest circuit: cards of foliage cut out by shaders/tree.gdshader. The baker says
## where they stand (track.json, "pine", "log", "stump").

const NEAR := 150.0   ## metres to the last fully drawn tree
const TILE := 96.0

var terrain: Terrain


func build(p_race) -> void:
	name = "Woods"
	terrain = p_race.terrain
	var props: Dictionary = p_race.track.props
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tree.gdshader")
	mat.set_shader_parameter("snowline", terrain.snowline)
	var full := [_spruce_mesh(41, 14.4, 1.0, 0.2), _spruce_mesh(42, 11.0, 0.95, 0.0), _spruce_mesh(43, 16.5, 0.8, 0.7), _tall_pine_mesh(), _birch_mesh()]
	var far := [_spruce_mesh(41, 14.4, 1.0, 0.2, true), _spruce_mesh(42, 11.0, 0.95, 0.0, true), _spruce_mesh(43, 16.5, 0.8, 0.7, true), _tall_pine_mesh(true), _birch_mesh(true)]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("sound", "wood")
	add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.35
	trunk.height = 6.0
	var tiles := {}   ## Vector3i(tile x, tile z, shape) -> [Transform3D]
	var bushes := {}
	for b in props.get("pine", []):
		var pick := fposmod(b[4] * 61.7, 1.0)
		# Birches keep to the lower slopes.
		var kind := 0 if pick < 0.36 else 1 if pick < 0.66 else 2 if pick < 0.82 else 3 if pick < 0.92 or b[1] > 185.0 else 4
		var s: float = b[3]
		var pos := Vector3(b[0], b[1] - 0.3, b[2])
		var tile := Vector2i(floori(pos.x / TILE), floori(pos.z / TILE))
		_into(tiles, Vector3i(tile.x, tile.y, kind), Transform3D(Basis(Vector3.UP, b[4]).scaled(Vector3(s, s * (0.9 + 0.3 * fposmod(pick * 9.0, 1.0)), s)), pos))
		var cs := CollisionShape3D.new()
		cs.shape = trunk
		cs.position = pos + Vector3.UP * 3.0
		body.add_child(cs)
		if fposmod(pick * 7.0, 1.0) < 0.6:
			var q := pos + Vector3(cos(pick * 40.0), 0, sin(pick * 40.0)) * 2.4 * s
			if terrain.splat_at(q.x, q.z).r < 0.25:
				q.y = terrain.height_at(q.x, q.z) - 0.12
				_into(bushes, Vector2i(tile.x, tile.y), Transform3D(Basis(Vector3.UP, pick * 20.0).scaled(Vector3.ONE * (0.5 + 0.6 * pick)), q))
	for key in tiles:
		_stand(full[key.z], tiles[key], mat, 0.0, NEAR, true)
		_stand(far[key.z], tiles[key], mat, NEAR, 1500.0, false)
	var bush := _undergrowth_mesh()
	for key in bushes:
		_stand(bush, bushes[key], mat, 0.0, 190.0, false)
	_deadwood(props, body)


static func _into(d: Dictionary, key, x: Transform3D) -> void:
	if not d.has(key):
		d[key] = []
	d[key].append(x)


func _stand(mesh: Mesh, spots: Array, mat: Material, from: float, to: float, shadows: bool) -> void:
	# Measured from the middle of its own trees, so a tile changes over at the right distance.
	var mid := Vector3.ZERO
	for x in spots:
		mid += x.origin / spots.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i].translated(-mid))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.position = mid
	mmi.visibility_range_begin = from
	mmi.visibility_range_end = to
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Fallen trunks, mossy on top, and the stumps of others.
func _deadwood(props: Dictionary, body: StaticBody3D) -> void:
	var mat := FxLib.shader("res://shaders/lichen_rock.gdshader", {
		"rock_albedo": Woods.bark(), "rock_normal": load("res://assets/textures/mossy_rock/nor_gl.jpg"),
		"moss_albedo": load("res://assets/textures/forrest_ground_01/diff.jpg"), "scale": 1.6, "moss": 0.75, "snowline": terrain.snowline})
	for b in props.get("log", []):
		var long := 9.0 * float(b[3])
		var dir := Vector3(cos(b[4]), 0, sin(b[4]))
		var mid := Vector3(b[0], 0, b[2])
		var a := mid - dir * long * 0.5
		var c := mid + dir * long * 0.5
		if terrain.splat_at(a.x, a.z).r > 0.1 or terrain.splat_at(c.x, c.z).r > 0.1:
			continue
		var r := 0.36 * float(b[3])
		a.y = terrain.height_at(a.x, a.z) + r * 0.55
		c.y = terrain.height_at(c.x, c.z) + r * 0.45
		_log(a, c, r, mat, int(b[0]))
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = r
		cap.height = long
		cs.shape = cap
		cs.transform = Transform3D(Basis(Quaternion(Vector3.UP, (c - a).normalized())), (a + c) * 0.5)
		body.add_child(cs)
	for b in props.get("stump", []):
		var at := Vector3(b[0], b[1] - 0.2, b[2])
		_log(at, at + Vector3(0.05, 0.75 * float(b[3]), 0.03), 0.38 * float(b[3]), mat, int(b[2]))


func _log(a: Vector3, b: Vector3, r: float, mat: Material, seed_: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var up := (b - a).normalized()
	var u := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := up.cross(u)
	const SIDES := 10
	var rings := 7
	for i in rings:
		var t := float(i) / (rings - 1)
		for k in SIDES:
			var w := TAU * k / SIDES
			var rr := r * lerpf(1.1, 0.75, t) * rng.randf_range(0.9, 1.1)
			var end := rng.randf_range(-0.25, 0.25) * r if i == 0 or i == rings - 1 else 0.0
			st.add_vertex(a.lerp(b, t) + (u * cos(w) + v * sin(w)) * rr + up * end)
	st.add_vertex(a)
	st.add_vertex(b)
	for i in rings - 1:
		for k in SIDES:
			var p := i * SIDES + k
			var q := i * SIDES + (k + 1) % SIDES
			for x in [p, q, p + SIDES, q, q + SIDES, p + SIDES]:
				st.add_index(x)
	for k in SIDES:
		var q := (k + 1) % SIDES
		for x in [rings * SIDES, q, k, rings * SIDES + 1, (rings - 1) * SIDES + k, (rings - 1) * SIDES + q]:
			st.add_index(x)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_end = 260.0
	add_child(mi)


## Grey-brown bark, streaked and cracked.
static func bark() -> NoiseTexture2D:
	var f := FastNoiseLite.new()
	f.frequency = 0.03
	f.fractal_octaves = 5
	var n := NoiseTexture2D.new()
	n.noise = f
	n.seamless = true
	n.width = 256
	n.height = 256
	n.generate_mipmaps = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.11, 0.085, 0.065))
	ramp.set_color(1, Color(0.42, 0.35, 0.28))
	n.color_ramp = ramp
	return n


# --- the trees -------------------------------------------------------------------------

## One foliage card: a quad from `a` (the stem end) out to `b`, `across` wide, for tree.gdshader.
## `heart` is the middle of the crown; the normals point away from it so the tree shades as a mass.
static func _card(st: SurfaceTool, a: Vector3, b: Vector3, across: Vector3, heart: Vector3, color: Color, kind: float, seed_value: float) -> void:
	var corners := [a - across, a + across, b + across, b - across]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(color)
		st.set_uv(uvs[k])
		st.set_uv2(Vector2(kind, seed_value))
		st.set_normal(((corners[k] as Vector3) - heart + Vector3.UP * 0.6).normalized())
		st.add_vertex(corners[k])


static func _trunk(st: SurfaceTool, sides: int, r0: float, r1: float, height: float, lean: Vector3, color: Color) -> void:
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var top := Vector3.UP * height + lean
		var quad := [[p0 * r0, p0, Vector2(float(k) / sides, 0)], [p1 * r0, p1, Vector2(float(k + 1) / sides, 0)],
			[p1 * r1 + top, p1, Vector2(float(k + 1) / sides, 1)], [p0 * r1 + top, p0, Vector2(float(k) / sides, 1)]]
		for c: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(color)
			st.set_uv(quad[c][2])
			st.set_uv2(Vector2.ZERO)
			st.set_normal(quad[c][1])
			st.add_vertex(quad[c][0])


## A spruce, clothed to the ground: whorls of drooping boughs, each with its twigs hanging under it
## like a curtain, so it is as full from the side as from above. `full` is its width, `ragged` how
## much age and wind have taken.
static func _spruce_mesh(seed_value: int, tall: float, full: float, ragged: float, far := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	_trunk(st, 5, 0.2, 0.03, tall - 0.6, Vector3.ZERO, Color(0.085, 0.065, 0.052))
	var whorls := 7 if far else 13
	for w in whorls:
		var u := float(w) / (whorls - 1)
		var y := lerpf(1.1, tall - 1.1, pow(u, 0.9))
		var reach := lerpf(3.2 * full, 0.6, pow(u, 0.9))
		var boughs := 4 if far else (7 if w < 5 else (6 if w < 9 else 5))
		for k in boughs:
			if r.randf() < ragged * 0.3:
				continue
			var a := TAU * (k + 0.5 * (w % 2)) / boughs + r.randf_range(-0.25, 0.25)
			var out := Vector3(cos(a), 0, sin(a))
			var length := minf(reach * r.randf_range(1.0 - 0.3 - ragged * 0.25, 1.05), 3.35)
			var from := Vector3(0, y + 0.2, 0)
			var droop := length * r.randf_range(0.28, 0.5)
			var to := out * length + Vector3(0, y - droop, 0)
			var across := out.cross(Vector3.UP)
			var tint := Color(0.028, 0.062, 0.04).lerp(Color(0.062, 0.115, 0.055), u * 0.5 + r.randf() * 0.5)
			var heart := Vector3(0, y - 1.4, 0)
			_card(st, from, to, across * length * (0.85 if far else 0.52) + Vector3.UP * r.randf_range(-0.2, 0.2), heart, tint, 1.0, r.randf())
			if far:
				continue
			# The curtain of twigs under it, a little askew.
			_card(st, from + Vector3.DOWN * 0.25, to + Vector3.DOWN * 0.2, Vector3.UP * lerpf(0.95, 0.5, u) + across * r.randf_range(-0.35, 0.35), heart, tint * 0.8, 1.0, r.randf())
	for a: float in [0.2, 1.8]:
		_card(st, Vector3(0, tall - 1.9, 0), Vector3(0, tall + 0.5, 0), Vector3(cos(a), 0, sin(a)) * 0.55, Vector3(0, tall - 3.0, 0), Color(0.065, 0.12, 0.055), 1.0, a)
	return st.commit()


## Leaf sprays all over a clump: the crowns of pines, birches and broadleaves, and bushes.
static func _clump(st: SurfaceTool, r: RandomNumberGenerator, c: Vector3, size: Vector3, cards: int, heart: Vector3, dark: Color, light: Color, far := false) -> void:
	for _k in (ceili(cards * 0.3) if far else cards):
		var dir := Vector3(r.randfn(), r.randfn() * 0.8, r.randfn()).normalized()
		var p := c + dir * size * r.randf_range(0.4, 0.8)
		var u := dir.cross(Vector3(r.randfn(), r.randfn(), r.randfn())).normalized()
		var v := (u.cross(dir) + dir * r.randf_range(-0.5, 0.5)).normalized()
		var half := (size.x + size.y) * 0.5 * r.randf_range(0.4, 0.55) * (1.6 if far else 1.0)
		var lit := clampf(0.45 + dir.y * 0.45, 0.0, 1.0) * r.randf_range(0.7, 1.0)
		_card(st, p - v * half, p + v * half, u * half, heart, dark.lerp(light, lit), 2.0, r.randf())


## An old pine: a long bare trunk, red towards the top, under a few flat clouds of needles.
static func _tall_pine_mesh(far := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 73
	var lean := Vector3(0.7, 0, 0.3)
	_trunk(st, 6, 0.27, 0.13, 13.0, lean, Color(0.12, 0.082, 0.062))
	for c: Array in [[Vector3(0.7, 14.2, 0.3), 1.9], [Vector3(-0.9, 12.6, 0.6), 1.5], [Vector3(1.7, 12.2, -0.6), 1.5], [Vector3(0.5, 10.7, -1.4), 1.2], [Vector3(-0.6, 9.4, -0.7), 0.9]]:
		var at: Vector3 = c[0]
		_clump(st, r, at, Vector3(c[1], float(c[1]) * 0.55, c[1]), 12, at + Vector3.DOWN * 0.8, Color(0.03, 0.06, 0.035), Color(0.085, 0.13, 0.06), far)
	return st.commit()


## A birch: a thin white trunk and light, hanging foliage.
static func _birch_mesh(far := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 21
	_trunk(st, 5, 0.17, 0.05, 11.0, Vector3(0.4, 0, -0.3), Color(0.62, 0.6, 0.56))
	for c: Array in [[Vector3(0.4, 11.2, -0.3), 1.3], [Vector3(1.1, 9.6, 0.4), 1.4], [Vector3(-0.8, 9.0, -0.5), 1.4], [Vector3(0.3, 7.6, -1.2), 1.3], [Vector3(-0.3, 6.6, 1.0), 1.2]]:
		var at: Vector3 = c[0]
		_clump(st, r, at, Vector3(c[1], float(c[1]) * 1.25, c[1]), 11, Vector3(0.2, 8.0, 0), Color(0.09, 0.13, 0.035), Color(0.24, 0.3, 0.09), far)
	return st.commit()


## What grows between the trees: a bush or two and a knee-high spruce.
static func _undergrowth_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for c: Array in [[Vector3(0, 0.6, 0), 1.2], [Vector3(1.4, 0.45, 0.8), 0.9], [Vector3(-1.1, 0.4, 1.2), 0.8]]:
		_clump(st, r, c[0], Vector3(c[1], float(c[1]) * 0.8, c[1]), 7, Vector3(0, -0.6, 0), Color(0.05, 0.08, 0.025), Color(0.16, 0.2, 0.06))
	for k in 6:
		var out := Vector3(cos(k * 1.05), 0, sin(k * 1.05))
		var at := Vector3(-0.6, 0, -1.2)
		_card(st, at + Vector3(0, 2.4, 0), at + out * 0.95 + Vector3(0, 0.1, 0), out.cross(Vector3.UP) * 0.6, at, Color(0.05, 0.1, 0.05), 1.0, k * 0.17)
	return st.commit()
