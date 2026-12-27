class_name Terrain
extends Node3D

## The baked terrain of a track (see tools/track/bake_track.py): a heightmap collider for the
## arena, and a camera-following clipmap that the terrain shader displaces from the same
## heights, out to the far mountains. Also answers "what's the ground here?" for the tyres.

## The visible ground is a geometry clipmap: nested square grids around the camera, each with
## twice the spacing of the one inside it (1 m, 2 m, 4 m ... 64 m).
const CELLS := 160           ## cells per side of each level; a multiple of 4
const LEVELS := 7            ## the outermost reaches CELLS / 2 * 64 m = 5 km
## The heightmap's samples sit at half-metre positions (k + 0.5), and so do the vertices of
## the finest level: under the camera the drawn ground is exactly the ground the wheels feel.
const LATTICE_ORIGIN := 0.5

var fine_size := 1536
var far_size := 1024
var far_res := 8.0
var heights := PackedFloat32Array()
var splat_image: Image
var growth_image: Image     ## r grass, g forest floor, b heather; null where nothing much grows
var water: Array = []       ## [{center: Vector3, radius: float}]
## A snow track ("snow": true in its env): snow textures, and the road is packed snow, the
## ground off it powder, and the mud channel of the splat map is ice.
var snowy := false
var snowline := INF         ## above this, the ground off the road is snow
var decks: Array = []       ## bridges: [{a, b, width}], ends of the deck's centre line at road level
var _levels: Array[MeshInstance3D] = []
var _material: ShaderMaterial


func load_track(dir: String, info: Dictionary) -> void:
	fine_size = int(info.get("fine_size", 1536))
	far_size = int(info.get("far_size", 1024))
	far_res = float(info.get("far_res", 8.0))
	snowy = bool(info.get("env", {}).get("snow", false))
	heights = FileAccess.get_file_as_bytes(dir.path_join("height.bin")).to_float32_array()
	var far := FileAccess.get_file_as_bytes(dir.path_join("far.bin")).to_float32_array()
	var splat_tex := load(dir.path_join("splat.png")) as Texture2D
	splat_image = splat_tex.get_image()
	if splat_image.is_compressed():
		splat_image.decompress()
	for w in info.get("water", []):
		water.append({"center": Vector3(w.center[0], w.center[1], w.center[2]), "radius": float(w.radius), "stream": bool(w.get("stream", false))})
	if ResourceLoader.exists(dir.path_join("growth.png")):
		growth_image = (load(dir.path_join("growth.png")) as Texture2D).get_image()
	snowline = float(info.get("env", {}).get("snowline", INF))
	for d in info.get("bridges", []):
		decks.append({"a": Vector3(d.a[0], d.a[1], d.a[2]), "b": Vector3(d.b[0], d.b[1], d.b[2]), "width": float(d.width), "natural": bool(d.get("natural", false))})
	_build_collision()
	_build_mesh(far, splat_tex, info.merged({"dir": dir}))


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	var mat := PhysicsMaterial.new()
	mat.friction = 0.8
	body.physics_material_override = mat
	var shape := HeightMapShape3D.new()
	shape.map_width = fine_size
	shape.map_depth = fine_size
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("terrain", self)
	add_child(body)


func _build_mesh(far: PackedFloat32Array, splat_tex: Texture2D, info: Dictionary) -> void:
	var fine_img := Image.create_from_data(fine_size, fine_size, false, Image.FORMAT_RF, heights.to_byte_array())
	var far_img := Image.create_from_data(far_size, far_size, false, Image.FORMAT_RF, far.to_byte_array())
	# Mip pyramids: each coarser level reads heights pre-filtered to its own spacing.
	fine_img.generate_mipmaps()
	far_img.generate_mipmaps()
	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/terrain.gdshader")
	_material.set_shader_parameter("height_fine", ImageTexture.create_from_image(fine_img))
	_material.set_shader_parameter("height_far", ImageTexture.create_from_image(far_img))
	_material.set_shader_parameter("splat", splat_tex)
	var set_prefix := "snow_" if snowy else ""
	_material.set_shader_parameter("albedo_rough", load("res://assets/terrain/%salbedo_rough.png" % set_prefix))
	_material.set_shader_parameter("normals", load("res://assets/terrain/%snormal.png" % set_prefix))
	_material.set_shader_parameter("snowy", snowy)
	_material.set_shader_parameter("fine_size", float(fine_size))
	_material.set_shader_parameter("far_size", float(far_size))
	_material.set_shader_parameter("far_res", far_res)
	_material.set_shader_parameter("grid_half", CELLS / 2.0)
	var look: Dictionary = info.get("env", {})
	for key in ["strata_tint", "ground_tint", "road_tint", "far_color", "band_pale", "band_deep"]:
		if look.has(key):
			_material.set_shader_parameter(key, Color(look[key][0], look[key][1], look[key][2]))
	if look.has("tint_strength"):
		_material.set_shader_parameter("tint_strength", float(look.tint_strength))
	for key in ["wetness", "bands", "snowline", "wild", "swamp", "swamp_level", "cracked", "ice_walls"]:
		if look.has(key):
			_material.set_shader_parameter(key, float(look[key]))
	if growth_image:
		_material.set_shader_parameter("green", true)
		_material.set_shader_parameter("growth", load(info.dir.path_join("growth.png")))
		for pair in [["turf", "aerial_grass_rock"], ["forest", "forrest_ground_01"], ["lichen", "mossy_rock"]]:
			_material.set_shader_parameter(pair[0] + "_albedo", load("res://assets/textures/%s/diff.jpg" % pair[1]))
			_material.set_shader_parameter(pair[0] + "_normal", load("res://assets/textures/%s/nor_gl.jpg" % pair[1]))
	var full := _level_mesh(false)
	var ring := _level_mesh(true)
	for level in LEVELS:
		var mi := MeshInstance3D.new()
		mi.name = "Level%d" % level
		mi.mesh = full if level == 0 else ring
		mi.material_override = _material
		# The shader sets every vertex's height, so the real bounds are unknown: never cull it.
		var half := CELLS / 2.0 + 1.0
		mi.custom_aabb = AABB(Vector3(-half, -300.0, -half), Vector3(half * 2.0, 1500.0, half * 2.0))
		# Sun shadows end 450 m out; the last two levels start past 600 m and only cost time there.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level < LEVELS - 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The levels jump from one lattice position to the next: never slide between them.
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.set_instance_shader_parameter("morph", 1.0 if level < LEVELS - 1 else 0.0)
		add_child(mi)
		_levels.append(mi)
	follow(Vector3.ZERO)


## One clipmap level: a regular grid of CELLS x CELLS unit cells centred on the origin, scaled
## to the level's spacing by its node. Rings leave out the middle, which the finer level
## always covers. The diagonal runs the same way as the physics heightfield's triangles.
func _level_mesh(ring: bool) -> ArrayMesh:
	var n := CELLS + 1
	var half := CELLS / 2
	var verts := PackedVector3Array()
	verts.resize(n * n)
	for j in n:
		for i in n:
			verts[j * n + i] = Vector3(i - half, 0.0, j - half)
	# The finer level spans the middle half, give or take one cell depending on how the two
	# levels are snapped; cells further in than that are never seen.
	var keep_out := CELLS / 4 - 2
	var idx := PackedInt32Array()
	for j in CELLS:
		for i in CELLS:
			if ring and i - half >= -keep_out and i - half < keep_out and j - half >= -keep_out and j - half < keep_out:
				continue
			var a0 := j * n + i
			var a1 := a0 + 1
			var b0 := a0 + n
			var b1 := b0 + 1
			idx.append_array([a0, a1, b1, a0, b1, b0])
	var normals := PackedVector3Array()
	normals.resize(n * n)
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Centre the clipmap on the camera. Level L's vertices only ever sit on its own lattice
## (LATTICE_ORIGIN + k * spacing), and it moves in steps of two cells so that lattice lines up
## with the next coarser level: a vertex shows the same height wherever the camera is, so
## nothing changes shape as you drive.
func follow(camera_pos: Vector3) -> void:
	var prev_center := Vector2.ZERO
	var prev_half := 0.0
	for level in _levels.size():
		var spacing := float(1 << level)
		var step := spacing * 2.0
		var center := Vector2(
			LATTICE_ORIGIN + roundf((camera_pos.x - LATTICE_ORIGIN) / step) * step,
			LATTICE_ORIGIN + roundf((camera_pos.z - LATTICE_ORIGIN) / step) * step)
		var mi: MeshInstance3D = _levels[level]
		mi.transform = Transform3D(Basis.from_scale(Vector3(spacing, 1.0, spacing)), Vector3(center.x, 0.0, center.y))
		# The part of this level that the finer one covers is not drawn. The finer level's
		# border vertices match this level's surface exactly, and the hole stops a hair short
		# of that border so no gap can open between the two.
		var hole := Vector4(1.0, 1.0, -1.0, -1.0)
		if level > 0:
			var inner := prev_half - spacing * 0.125
			hole = Vector4(prev_center.x - inner, prev_center.y - inner, prev_center.x + inner, prev_center.y + inner)
		mi.set_instance_shader_parameter("hole", hole)
		prev_center = center
		prev_half = CELLS / 2.0 * spacing


func height_at(x: float, z: float) -> float:
	var fx := x + (fine_size - 1) * 0.5
	var fz := z + (fine_size - 1) * 0.5
	var i := clampi(int(floor(fx)), 0, fine_size - 2)
	var j := clampi(int(floor(fz)), 0, fine_size - 2)
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var h00 := heights[j * fine_size + i]
	var h10 := heights[j * fine_size + i + 1]
	var h01 := heights[(j + 1) * fine_size + i]
	var h11 := heights[(j + 1) * fine_size + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.0
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()


## A transform standing on the ground at `t`'s position, `lift` metres up, tilted to the slope
## and keeping `t`'s heading: where to put a vehicle so it starts on its wheels, already settled.
func stand_on(t: Transform3D, lift: float) -> Transform3D:
	var p := t.origin
	var deck := deck_at(p)
	var up := normal_at(p.x, p.z)
	if deck > -INF:
		up = Vector3.UP
	var fwd := -t.basis.z
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var right := fwd.cross(up)
	return Transform3D(Basis(right, up, -fwd), Vector3(p.x, maxf(height_at(p.x, p.z), deck) + lift + (0.15 if deck > -INF else 0.0), p.z))


## The splat at a world position: r road, g mud, b across-track, a rock line.
func splat_at(x: float, z: float) -> Color:
	var px := clampi(int(x + fine_size * 0.5), 0, fine_size - 1)
	var pz := clampi(int(z + fine_size * 0.5), 0, fine_size - 1)
	return splat_image.get_pixel(px, pz)


## What grows at a world position: r grass, g forest floor, b heather.
func growth_at(x: float, z: float) -> Color:
	if growth_image == null:
		return Color(0, 0, 0)
	return growth_image.get_pixel(clampi(int(x + fine_size * 0.5), 0, fine_size - 1), clampi(int(z + fine_size * 0.5), 0, fine_size - 1))


## The height map as a texture, for things that stand on the ground in a shader (Meadow).
func height_texture() -> Texture2D:
	return _material.get_shader_parameter("height_fine")


## The height of the bridge deck at `p`, or -INF where there's no bridge (or `p` is well below it).
func deck_at(p: Vector3) -> float:
	for d in decks:
		var a: Vector3 = d.a
		var along: Vector3 = d.b - a
		var flat := Vector2(along.x, along.z)
		var rel := Vector2(p.x - a.x, p.z - a.z)
		var k := rel.dot(flat) / flat.length_squared()
		if k < 0.0 or k > 1.0 or absf(rel.cross(flat.normalized())) > d.width * 0.5 + 0.5:
			continue
		var y := a.y + along.y * k
		if p.y > y - 3.0:
			return y
	return -INF


func in_water(p: Vector3) -> bool:
	for w in water:
		var c: Vector3 = w.center
		if p.y < c.y + 0.25 and Vector2(p.x - c.x, p.z - c.z).length() < w.radius:
			return true
	return false


func surface_at(p: Vector3) -> int:
	if in_water(p):
		return Vehicle.Surface.WATER
	if not decks.is_empty() and deck_at(p) > -INF:
		return Vehicle.Surface.ROCK   # planks: hard, and nothing to dig into
	var s := splat_at(p.x, p.z)
	if snowy:
		if s.g > 0.45:
			return Vehicle.Surface.ICE
		if s.r > 0.5:
			return Vehicle.Surface.ROCK if s.a > 0.5 else Vehicle.Surface.SNOW
		if normal_at(p.x, p.z).y < 0.8:
			return Vehicle.Surface.ROCK
		return Vehicle.Surface.POWDER
	if s.g > 0.45:
		return Vehicle.Surface.MUD
	if s.r > (0.28 if growth_image else 0.5):   # the turf over a trail is as firm as the trail
		return Vehicle.Surface.ROCK if s.a > 0.5 else Vehicle.Surface.DIRT
	if normal_at(p.x, p.z).y < 0.8:
		return Vehicle.Surface.ROCK
	if p.y > snowline + 8.0 and s.r < 0.3:
		return Vehicle.Surface.SNOW
	return Vehicle.Surface.SAND if s.r < 0.1 else Vehicle.Surface.GRAVEL
