class_name Roadside
extends Node3D

## Small things that make the ground beside the road a place: dry grass, scrub and stones in
## clumps, frosted grass and saplings on snow, dust devils wandering far off, and grit on the
## wind. Nothing here collides. Everything is placed from the track and the terrain, the same
## way every time.

const TILE := 40.0
const REACH := 150.0

var race
var _mats := {}


func build(p_race) -> void:
	race = p_race
	name = "Roadside"
	var snowy: bool = race.terrain.snowy
	var look: Dictionary = race.track.env
	var lush := float(look.get("plants", 1.0))
	_scatter(snowy, lush)
	var devils := int(look.get("dust_devils", 0 if snowy else 3))
	for i in devils:
		_dust_devil(i, devils)


# --- plants and stones -------------------------------------------------------------------------

func _scatter(snowy: bool, lush: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(race.track.id)
	var clump := FastNoiseLite.new()
	clump.seed = 5
	clump.frequency = 0.035
	var kinds := {}   ## kind -> {Vector2i tile: [Transform3D]}
	for line in [race.track.main] + race.track.branches:
		for i in line.size():
			var half: float = line.width[i] * 0.5
			for side in [-1.0, 1.0]:
				for k in 7:
					# Thick by the road, thinning out away from it.
					var off: float = half + 1.0 + pow(rng.randf(), 1.8) * 42.0
					var p: Vector3 = line.points[i] + line.rights[i] * side * off + line.tangents[i] * rng.randf_range(-1.0, 1.0)
					var roll := rng.randf()
					var turn := rng.randf() * TAU
					var size := rng.randf_range(0.65, 1.35)
					var here := clump.get_noise_2d(p.x, p.z) * 0.5 + 0.5
					if roll > (0.25 + here * 0.9) * lush:
						continue
					var s: Color = race.terrain.splat_at(p.x, p.z)
					if s.r > 0.25 or s.g > 0.2:
						continue
					var n: Vector3 = race.terrain.normal_at(p.x, p.z)
					if n.y < 0.84:
						continue
					p.y = race.terrain.height_at(p.x, p.z)
					if race.terrain.in_water(p):
						continue
					var kind := "grass"
					var pick := fposmod(roll * 37.0, 1.0)
					if pick > 0.86:
						kind = "scrub"
					elif pick > 0.62:
						kind = "stone"
						size *= rng.randf_range(0.5, 1.6)
					if race.terrain.growth_image and kind != "stone":
						# Meadow grows the grass here; only heath has scrub, and snow has nothing.
						if race.terrain.growth_at(p.x, p.z).b < 0.25 or p.y > race.terrain.snowline - 20.0:
							continue
						kind = "scrub"
					var b := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
					if kind == "stone":
						b = Basis(Quaternion(Vector3.UP, n)) * b
					var tile := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
					if not kinds.has(kind):
						kinds[kind] = {}
					if not kinds[kind].has(tile):
						kinds[kind][tile] = []
					kinds[kind][tile].append(Transform3D(b, p - Vector3.UP * 0.04))
	var meshes := {"grass": _grass_mesh(), "scrub": _scrub_mesh(), "stone": _stone_mesh()}
	for kind in kinds:
		for tile in kinds[kind]:
			_tile(meshes[kind], _material(kind, snowy), kinds[kind][tile], tile, kind == "scrub")


func _tile(mesh: Mesh, mat: Material, spots: Array, tile: Vector2i, shadows: bool) -> void:
	var origin: Vector3 = Vector3((tile.x + 0.5) * TILE, spots[0].origin.y, (tile.y + 0.5) * TILE)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i].translated(-origin))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.position = origin
	mmi.visibility_range_end = REACH + TILE * 0.75
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _material(kind: String, snowy: bool) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground_plant.gdshader")
	m.set_shader_parameter("reach", REACH)
	m.set_shader_parameter("gust", 0.0 if kind == "stone" else 1.6 if snowy else 1.0)
	if snowy:
		m.set_shader_parameter("frost", Color(0.86, 0.9, 0.97))
		m.set_shader_parameter("frosted", 0.9)
	elif race.track.env.get("wayside", "") == "swamp" and kind != "stone":
		m.set_shader_parameter("frost", Color(0.42, 0.47, 0.2))   # nothing is dry down here
		m.set_shader_parameter("frosted", 0.8)
	_mats[kind] = m
	return m


## A tuft of dry grass: thin bent blades fanning out from one root, pale at the tips.
static func _grass_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := Color(0.23, 0.19, 0.09, 0.0)
	var tip := Color(0.74, 0.62, 0.34, 1.0)
	for i in 15:
		var a := TAU * i / 15.0 + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0.0, sin(a))
		var across := Vector3(-out.z, 0.0, out.x) * 0.022
		var tall := rng.randf_range(0.32, 0.72)
		var bend := rng.randf_range(0.12, 0.42)
		var p0 := out * rng.randf_range(0.0, 0.1)
		var p1 := p0 + out * bend * 0.35 + Vector3.UP * tall * 0.62
		var p2 := p0 + out * bend + Vector3.UP * tall
		var mid := root.lerp(tip, 0.6)
		st.set_normal(across.cross(Vector3.UP).normalized())
		for v in [[p0 - across, root], [p0 + across, root], [p1 + across * 0.8, mid], [p0 - across, root], [p1 + across * 0.8, mid], [p1 - across * 0.8, mid], [p1 - across * 0.8, mid], [p1 + across * 0.8, mid], [p2, tip]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	return st.commit()


## Desert scrub: woody stems with small grey-green leaves around them.
static func _scrub_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color(0.2, 0.14, 0.09)
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var top := out * rng.randf_range(0.3, 0.75) + Vector3.UP * rng.randf_range(0.45, 0.95)
		var across := Vector3(-out.z, 0.0, out.x) * 0.02
		st.set_normal(out)
		for v in [[-across, 0.0], [across, 0.0], [top, 0.8]]:
			st.set_color(Color(wood, v[1]))
			st.add_vertex(v[0])
		for k in 13:
			var f := rng.randf_range(0.35, 1.05)
			var c := top * f + Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.1, 0.12), rng.randf_range(-0.14, 0.14))
			var d1 := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1), rng.randf_range(-1, 1)).normalized()
			var d2 := d1.cross(Vector3(rng.randf_range(-1, 1), 0.3, rng.randf_range(-1, 1))).normalized()
			var leaf := Color(0.31, 0.34, 0.2).lerp(Color(0.52, 0.49, 0.3), rng.randf())
			leaf.a = clampf(f, 0.0, 1.0)
			st.set_color(leaf)
			st.set_normal((c * Vector3(1, 0.6, 1)).normalized())
			for v in [c - d2 * 0.045, c + d2 * 0.045, c + d1 * 0.17]:
				st.add_vertex(v)
	return st.commit()


static func _stone_mesh() -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.9
	var sphere := SphereMesh.new()
	sphere.radial_segments = 9
	sphere.rings = 5
	sphere.radius = 0.2
	sphere.height = 0.26
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	for i in verts.size():
		verts[i] *= 1.0 + 0.5 * noise.get_noise_3dv(verts[i] * 9.0)
		colors.append(Color(0.47, 0.36, 0.28, clampf(verts[i].y * 6.0, 0.0, 1.0)))
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


# --- dust devils -------------------------------------------------------------------------------

func _dust_devil(i: int, count: int) -> void:
	var line: Track.Line = race.track.main
	var at := line.at(int(line.size() * (i + 0.35) / count))
	var side := 1.0 if i % 2 else -1.0
	var p: Vector3 = line.points[at] + line.rights[at] * side * (75.0 + 35.0 * i)
	p.y = race.terrain.height_at(p.x, p.z)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dust_devil.gdshader")
	var tall := 30.0 + 9.0 * i
	m.set_shader_parameter("height", tall)
	m.set_shader_parameter("girth", 4.0 + i)
	var e := GPUParticles3D.new()
	e.amount = 150
	e.lifetime = 4.5
	e.preprocess = 4.5
	e.process_material = m
	e.draw_pass_1 = FxLib.quad(3.2, "dust")
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, tall + 15, 40))
	e.position = p
	add_child(e)
	# It wanders a slow loop, never as far as the road.
	var tw := e.create_tween().set_loops()
	for k in 4:
		var q := p + Vector3(cos(k * PI / 2.0), 0.0, sin(k * PI / 2.0)) * 28.0
		q.y = race.terrain.height_at(q.x, q.z)
		tw.tween_property(e, "position", q, 9.0).set_trans(Tween.TRANS_SINE)
