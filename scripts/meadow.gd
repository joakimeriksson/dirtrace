class_name Meadow
extends Node3D

## Deep grass, heather and flowers over a whole mountain, for the cost of what's near the
## camera. Three sets of tiles, each coarser and reaching further than the last, follow the
## camera on their own grids; shaders/meadow_grass.gdshader stands the blades on the ground and
## leaves out those the growth map has no room for. Vehicles press the grass down around them.

## [tile m, reach m, blades per m2, width m, segments, share of flowers]
const SETS := [
	[12.0, 34.0, 26.0, 0.024, 2, 0.03],
	[24.0, 92.0, 8.0, 0.058, 1, 0.022],
	[48.0, 215.0, 1.7, 0.17, 1, 0.012],
]
const CELL := 12

var race
var terrain: Terrain
var _sets: Array = []          ## [{size, reach, tiles: [MeshInstance3D], at: Vector2i}]
var _lush := PackedByteArray() ## per CELL x CELL metres: does anything grow here?
var _side := 0
var _near: ShaderMaterial


func build(p_race) -> void:
	race = p_race
	terrain = race.terrain
	name = "Meadow"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if terrain.growth_image == null:
		set_process(false)
		return
	_survey()
	var inner := 0.0
	for s in SETS:
		var m := FxLib.shader("res://shaders/meadow_grass.gdshader", {
			"height_fine": terrain.height_texture(), "growth": ImageTexture.create_from_image(terrain.growth_image),
			"fine_size": float(terrain.fine_size), "snowline": terrain.snowline,
			"far_from": s[1] * 0.82, "far_gone": s[1], "near_from": inner * 0.8, "near_full": inner, "pushed": inner == 0.0})
		if inner == 0.0:
			_near = m
		inner = s[1]
		var mesh := _tile(s[0], int(s[0] * s[0] * s[2]), s[3], s[4], s[5])
		mesh.surface_set_material(0, m)
		_sets.append({"size": s[0], "reach": s[1], "inner": m.get_shader_parameter("near_from"), "mesh": mesh, "tiles": [], "at": Vector2i(99999, 0)})


## Which patches of the map have anything growing in them.
func _survey() -> void:
	var img := terrain.growth_image
	_side = ceili(float(terrain.fine_size) / CELL)
	_lush.resize(_side * _side)
	for j in _side:
		for i in _side:
			var most := 0.0
			for v in 4:
				for u in 4:
					var c := img.get_pixel(mini(i * CELL + u * 3 + 1, terrain.fine_size - 1), mini(j * CELL + v * 3 + 1, terrain.fine_size - 1))
					most = maxf(most, maxf(c.r, c.b))
			_lush[j * _side + i] = 1 if most > 0.06 else 0


func _grows_in(x: float, z: float, size: float) -> bool:
	var half := terrain.fine_size * 0.5
	for j in range(floori((z + half) / CELL), ceili((z + size + half) / CELL)):
		for i in range(floori((x + half) / CELL), ceili((x + size + half) / CELL)):
			if i >= 0 and j >= 0 and i < _side and j < _side and _lush[j * _side + i]:
				return true
	return false


static func _tile(size: float, count: int, width: float, segments: int, flowers: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(size)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var put := func(p: Vector3, n: Vector3, t: Vector2, root: Vector2, c: Color) -> void:
		verts.append(p)
		normals.append(n)
		uv.append(t)
		uv2.append(root)
		colors.append(c)
	var clump := Vector2.ZERO
	for i in count:
		# Tufts: a few blades share a root, the way grass grows.
		if i % 5 == 0:
			clump = Vector2(rng.randf(), rng.randf()) * size
		var root := clump + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (0.10 + width * 2.0)
		var a := rng.randf() * TAU
		var side := Vector3(cos(a), 0, sin(a))
		var face := Vector3(-side.z, 0, side.x)
		var tall := rng.randf_range(0.36, 0.85) * (1.0 + width * 2.2)
		var curl := face * rng.randf_range(0.05, 0.3) * tall
		var c := Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())
		var w := width * rng.randf_range(0.7, 1.25)
		var base := verts.size()
		if rng.randf() < flowers:
			# A stem, and a head of five petals turned up to the sky.
			tall *= 1.15
			var top := Vector3.UP * tall + curl * 0.5
			put.call(-side * w * 0.3, face, Vector2(0, 0), root, c)
			put.call(side * w * 0.3, face, Vector2(1, 0), root, c)
			put.call(top, face, Vector2(0.5, 1), root, c)
			idx.append_array([base, base + 1, base + 2])
			var r := 0.026 + width * 0.75
			put.call(top + Vector3.UP * r * 0.2, Vector3.UP, Vector2(2, 1), root, c)
			for k in 5:
				var b := TAU * k / 5.0
				put.call(top + Vector3(cos(b) * r, r * (0.35 + 0.4 * sin(b + a)), sin(b) * r), Vector3.UP, Vector2(2, 1), root, c)
			for k in 5:
				idx.append_array([base + 3, base + 4 + k, base + 4 + (k + 1) % 5])
			continue
		for s in segments:
			var t := float(s) / segments
			var p := Vector3.UP * tall * t + curl * t * t
			put.call(p - side * w * (1.0 - t * 0.45), face, Vector2(0, t), root, c)
			put.call(p + side * w * (1.0 - t * 0.45), face, Vector2(1, t), root, c)
		put.call(Vector3.UP * tall + curl, face, Vector2(0.5, 1), root, c)
		for s in segments - 1:
			var q := base + s * 2
			idx.append_array([q, q + 1, q + 2, q + 1, q + 3, q + 2])
		var last := base + (segments - 1) * 2
		idx.append_array([last, last + 1, last + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	for s in _sets:
		var step: float = s.size * 0.5
		var at := Vector2i(floori(eye.x / step), floori(eye.z / step))
		if at != s.at:
			s.at = at
			_lay(s, eye)
	if _near:
		var list: Array[Vector4] = []
		if race.get("vehicles") != null:
			for v in race.vehicles:
				if list.size() < 8 and is_instance_valid(v) and v.global_position.distance_squared_to(eye) < 2500.0:
					var p: Vector3 = v.global_position
					list.append(Vector4(p.x, p.y, p.z, 1.2 if v.def.get("bike", false) else 2.1))
		while list.size() < 8:
			list.append(Vector4(0, -9999, 0, 0.01))
		_near.set_shader_parameter("pushers", list)


## Put a set's tiles where the camera is: each on the set's own grid, so a blade never moves.
func _lay(s: Dictionary, eye: Vector3) -> void:
	var size: float = s.size
	var reach: float = s.reach + size * 0.36
	var n := ceili(reach / size)
	var ci := floori(eye.x / size)
	var cj := floori(eye.z / size)
	var used := 0
	for j in range(cj - n, cj + n + 1):
		for i in range(ci - n, ci + n + 1):
			var x := i * size
			var z := j * size
			var near := Vector2(maxf(maxf(x - eye.x, eye.x - x - size), 0.0), maxf(maxf(z - eye.z, eye.z - z - size), 0.0)).length()
			var far := Vector2(maxf(absf(x - eye.x), absf(x + size - eye.x)), maxf(absf(z - eye.z), absf(z + size - eye.z))).length()
			if near > s.reach or far < s.inner or not _grows_in(x, z, size):
				continue
			if used == s.tiles.size():
				var mi := MeshInstance3D.new()
				mi.mesh = s.mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				s.tiles.append(mi)
			var mi: MeshInstance3D = s.tiles[used]
			used += 1
			var lo := INF
			var hi := -INF
			for c in 9:
				var h := terrain.height_at(x + size * 0.5 * (c % 3), z + size * 0.5 * (c / 3))
				lo = minf(lo, h)
				hi = maxf(hi, h)
			mi.position = Vector3(x, 0.0, z)
			mi.custom_aabb = AABB(Vector3(-0.5, lo - size * 0.3, -0.5), Vector3(size + 1.0, hi - lo + size * 0.6 + 1.0, size + 1.0))
			mi.visible = true
	for k in range(used, s.tiles.size()):
		s.tiles[k].visible = false
