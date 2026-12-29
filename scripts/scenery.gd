class_name Scenery
extends Node3D

## Everything that stands on the terrain: boulders (MultiMesh, with colliders for the big ones
## near the track), dead trees, snowy pine forests, tyre walls on the outside of corners, scrap barriers, flapping
## banners, rusted wrecks, and the start gantry. Positions come from the baker (track.json).

const TEX := "res://assets/textures/"

var race   ## the Race, or anything with `track` and `terrain`
var festival: Festival   ## the crowd, stage and camp at the start line
var _rock_mat: Material
var _rust_mat: StandardMaterial3D
var _iron_mat: StandardMaterial3D
var _rubber_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D


func build(p_race) -> void:
	race = p_race
	_materials()
	var props: Dictionary = race.track.props
	_boulders(props.get("boulder", []))
	_trees(props.get("deadtree", []))
	if race.terrain.growth_image:
		var woods := Woods.new()
		add_child(woods)
		woods.build(race)
		var meadow := Meadow.new()
		add_child(meadow)
		meadow.build(race)
		var streams := Streams.new()
		add_child(streams)
		streams.build(race)
		var life := Wildlife.new()
		add_child(life)
		life.build(race)
	else:
		_pines(props.get("pine", []))
	_tyres(props.get("tyres", []))
	_banners(props.get("banner", []))
	_scrapwalls(props.get("scrapwall", []))
	_wrecks(props.get("wreck", []))
	_gantry()
	var roadside := Roadside.new()
	add_child(roadside)
	roadside.build(race)
	var wayside := Wayside.new()
	add_child(wayside)
	wayside.build(race)
	festival = Festival.new()
	festival.name = "Festival"
	add_child(festival)
	festival.build(race)
	var mountain := Mountain.new()
	mountain.name = "Mountain"
	add_child(mountain)
	mountain.build(race, festival)


func _tex(name: String, map: String) -> Texture2D:
	return load(TEX + name + "/" + map + ".jpg")


func _pbr(name: String, scale: float, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(name, "diff")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(name, "nor_gl")
	m.roughness_texture = _tex(name, "rough")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _materials() -> void:
	if race.terrain.snowy:
		_rock_mat = null
	elif race.terrain.growth_image:
		_rock_mat = lichen_rock(race.terrain.snowline)
	else:
		_rock_mat = _pbr("rock_boulder_cracked", 6.0, WorldEnv._color(race.track.env, "rock_tint", Color(1.0, 0.92, 0.85)))
	_rust_mat = _pbr("rusty_metal_02", 2.5)
	_rust_mat.metallic = 0.4
	_iron_mat = _pbr("rusty_corrugated_iron", 3.0)
	_iron_mat.metallic = 0.3
	_rubber_mat = StandardMaterial3D.new()
	_rubber_mat.albedo_color = Color(0.06, 0.055, 0.05)
	_rubber_mat.roughness = 0.9
	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.33, 0.26, 0.2)
	_wood_mat.roughness = 1.0


static func lichen_rock(snowline: float, moss := 0.5) -> ShaderMaterial:
	return FxLib.shader("res://shaders/lichen_rock.gdshader", {
		"rock_albedo": load(TEX + "mossy_rock/diff.jpg"), "rock_normal": load(TEX + "mossy_rock/nor_gl.jpg"),
		"moss_albedo": load(TEX + "forrest_ground_01/diff.jpg"), "scale": 4.0, "moss": moss, "snowline": snowline})


## A lumpy rock: a sphere pushed in and out by noise, flattened a little, sitting on its base.
static func rock_mesh(seed: int, segments := 28) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 1.1
	noise.fractal_octaves = 4
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = segments
	sphere.rings = segments * 4 / 7
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var squash := Vector3(1.0 + 0.3 * sin(seed), 0.7 + 0.15 * cos(seed * 1.7), 1.0 + 0.25 * cos(seed))
	for i in verts.size():
		var v := verts[i]
		var d := 1.0 + 0.35 * noise.get_noise_3dv(v * 1.3) + 0.1 * noise.get_noise_3dv(v * 4.0)
		# Flat facets: snap the radius a little, like fractured stone.
		d = lerpf(d, snappedf(d, 0.12), 0.5)
		v = v * d * squash
		v.y = maxf(v.y, -0.35)
		verts[i] = v
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	st.create_from(tmp, 0)
	st.deindex()
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _boulders(list: Array) -> void:
	if list.is_empty():
		return
	var variants := 5
	var meshes: Array[ArrayMesh] = []
	for i in variants:
		meshes.append(rock_mesh(11 + i * 7, 20 if float(race.track.env.get("wild", 0.0)) > 0.0 else 28))
	var buckets: Array = []
	for i in variants:
		buckets.append([])
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("sound", "rock")
	add_child(body)
	# A wild mountain is strewn with thousands of small rocks: simpler meshes, in tiles that are
	# only drawn nearby.
	var strewn := {}
	var wild: bool = float(race.track.env.get("wild", 0.0)) > 0.0
	for i in list.size():
		var b: Array = list[i]
		if wild and b[3] < 2.0:
			var key := Vector3i(floori(b[0] / 128.0), floori(b[2] / 128.0), i % 3)
			if not strewn.has(key):
				strewn[key] = []
			strewn[key].append(b)
		else:
			buckets[i % variants].append(b)
	var small: Array[ArrayMesh] = []
	for i in (3 if wild else 0):
		small.append(rock_mesh(60 + i * 5, 12))
	for key in strewn:
		var tile := _rocks(small[key.z], strewn[key], body)
		tile.visibility_range_end = 420.0
		tile.visibility_range_end_margin = 40.0
	for i in variants:
		if not buckets[i].is_empty():
			_rocks(meshes[i], buckets[i], body)


## One MultiMesh of rocks, with colliders on `body` for the ones big enough to stop a car.
func _rocks(mesh: ArrayMesh, list: Array, body: StaticBody3D) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for j in list.size():
		var b: Array = list[j]
		var s: float = b[3]
		# On a slope the downhill side would hang in the air: bury steep-ground rocks deeper.
		var n: Vector3 = race.terrain.normal_at(b[0], b[2])
		var pos := Vector3(b[0], b[1] - s * (0.25 + 0.9 * (1.0 - n.y)), b[2])
		mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, b[4]).scaled(Vector3.ONE * s), pos))
		if s > 1.2:
			var cs := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = s * 0.8
			cs.shape = sh
			cs.position = pos + Vector3.UP * s * 0.1
			body.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _rock_mat if _rock_mat else _snow_rock_material()
	mmi.visibility_range_end = 1400.0
	add_child(mmi)
	return mmi


func _trees(list: Array) -> void:
	var mesh := _dead_tree_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for j in list.size():
		var b: Array = list[j]
		var basis := Basis(Vector3.UP, b[4]).scaled(Vector3.ONE * float(b[3]))
		mm.set_instance_transform(j, Transform3D(basis, Vector3(b[0], b[1] - 0.2, b[2])))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _wood_mat
	mmi.visibility_range_end = 900.0
	add_child(mmi)


## Grey alpine rock with snow lying on whatever faces up (shaders/snow_rock.gdshader).
func _snow_rock_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/snow_rock.gdshader")
	m.set_shader_parameter("rock_albedo", _tex("rock_face", "diff"))
	m.set_shader_parameter("rock_normal", _tex("rock_face", "nor_gl"))
	m.set_shader_parameter("snow_albedo", _tex("snow_02", "diff"))
	return m


## Pines: snow-laden trees, each with a trunk collider, since the forest comes close to the
## road in places. Thousands of them, so they're drawn as one MultiMesh per 96 m tile: a
## tile out of view, or out of shadow range, is skipped whole.
func _pines(list: Array) -> void:
	if list.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("sound", "wood")
	add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.4
	trunk.height = 6.0
	# Two shapes of tree: a tall narrow spruce and a fuller fir.
	# Near ones have needled boughs; past NEAR the plain ones stand in for them.
	var meshes := [pine_mesh(3, 0.32), pine_mesh(8, 0.42)]
	var full := [bough_pine_mesh(3, 0.3), bough_pine_mesh(8, 0.38)]
	const NEAR := 170.0
	const TILE := 96.0
	var tiles := {}   ## Vector3i(tile x, tile z, shape) -> [prop]
	for i in list.size():
		var b: Array = list[i]
		var key := Vector3i(floori(b[0] / TILE), floori(b[2] / TILE), i % 2)
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append(b)
	for key in tiles:
		var trees: Array = tiles[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = trees.size()
		for j in trees.size():
			var b: Array = trees[j]
			var s: float = b[3]
			var pos := Vector3(b[0], b[1] - 0.3, b[2])
			mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, b[4]).scaled(Vector3(s, s * (0.9 + 0.25 * fposmod(b[4] * 7.3, 1.0)), s)), pos))
			var cs := CollisionShape3D.new()
			cs.shape = trunk
			cs.position = pos + Vector3.UP * 3.0
			body.add_child(cs)
		var close := mm.duplicate() as MultiMesh
		close.mesh = full[key.z]
		for pair in [[mm, NEAR, 1300.0], [close, 0.0, NEAR]]:
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = pair[0]
			mmi.material_override = mat
			mmi.visibility_range_begin = pair[1]
			mmi.visibility_range_end = pair[2]
			add_child(mmi)


## A pine about 11 m tall: a dark trunk and stacked, drooping tiers of needles, each with snow
## lying on its upper side and darker green underneath. `width` is the tiers' spread per metre
## of height below the top.
static func pine_mesh(seed: int, width: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.16, 0.11, 0.08)
	var sides := 6
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var r := 0.32
		var b0 := Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var b1 := Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var t0 := Vector3(b0.x * 0.4, 4.0, b0.z * 0.4)
		var t1 := Vector3(b1.x * 0.4, 4.0, b1.z * 0.4)
		for v in [b0, t0, b1, b1, t0, t1]:
			st.set_color(bark)
			st.add_vertex(v)
	var height := 11.0
	var tiers := 6
	var needle := Color(0.06, 0.13, 0.08)
	var under := Color(0.03, 0.07, 0.045)
	var snow := Color(0.86, 0.9, 0.96)
	var segs := 9
	for t in tiers:
		var f := float(t) / tiers
		var top := height - f * (height - 2.4) * 0.92
		var bottom := top - (height - 1.6) / tiers * 1.6
		var radius := (height - bottom) * width * rng.randf_range(0.9, 1.1)
		var tip := Vector3(0.0, top, 0.0)
		var rim: Array[Vector3] = []
		for k in segs:
			var a := TAU * (k + rng.randf_range(-0.15, 0.15)) / segs + t * 0.7
			var rr := radius * rng.randf_range(0.82, 1.08)
			rim.append(Vector3(cos(a) * rr, bottom + rng.randf_range(-0.25, 0.2), sin(a) * rr))
		var hub := Vector3(0.0, bottom + (top - bottom) * 0.35, 0.0)
		for k in segs:
			var a := rim[k]
			var b := rim[(k + 1) % segs]
			# Upper side: snow from the tip down, patchy toward the drooping edge.
			var edge := snow.lerp(needle, rng.randf_range(0.25, 0.75))
			st.set_color(snow)
			st.add_vertex(tip)
			st.set_color(edge)
			st.add_vertex(b)
			st.set_color(snow.lerp(needle, rng.randf_range(0.2, 0.7)))
			st.add_vertex(a)
			# Underside, up to the hub on the trunk.
			st.set_color(under)
			st.add_vertex(hub)
			st.add_vertex(a)
			st.add_vertex(b)
	st.generate_normals()
	return st.commit()


## The same tree seen close: whorls of separate drooping boughs, each a ridged spray of
## needles with a toothed edge and a cushion of snow along its spine.
static func bough_pine_mesh(seed: int, width: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height := 11.0
	for k in 7:
		var a0 := TAU * k / 7.0
		var a1 := TAU * (k + 1) / 7.0
		st.set_color(Color(0.15, 0.1, 0.075))
		for v in [Vector3(cos(a0) * 0.3, 0.0, sin(a0) * 0.3), Vector3(0, height * 0.9, 0), Vector3(cos(a1) * 0.3, 0.0, sin(a1) * 0.3)]:
			st.add_vertex(v)
	var dark := Color(0.025, 0.06, 0.04)
	var green := Color(0.07, 0.15, 0.095)
	var snow := Color(0.88, 0.92, 0.98)
	var whorls := 13
	for t in whorls:
		var f := float(t) / (whorls - 1)
		var y := lerpf(height - 0.35, 1.7, pow(f, 0.92))
		var reach := maxf((height - y) * width, 0.3)
		var boughs := 5 + int(f * 4.0)
		for k in boughs:
			var a := TAU * (k + rng.randf_range(-0.25, 0.25)) / boughs + t * 0.9
			var out := Vector3(cos(a), 0.0, sin(a))
			var across := Vector3(-out.z, 0.0, out.x)
			var long := reach * rng.randf_range(0.8, 1.12)
			var droop := long * rng.randf_range(0.28, 0.5)
			var wide := long * 0.3 + 0.08
			var white := rng.randf_range(0.55, 1.0)
			var root := Vector3(0.0, y + long * 0.12, 0.0)
			# The spine: out and down, lifting a little at the tip.
			var mid := out * long * 0.55 + Vector3.UP * (y - droop * 0.45)
			var tip := out * long + Vector3.UP * (y - droop * 0.8)
			for s in [-1.0, 1.0]:
				var e1: Vector3 = out * long * 0.32 + across * s * wide * 0.8 + Vector3.UP * (y - droop * 0.55)
				var notch: Vector3 = out * long * 0.5 + across * s * wide * 0.5 + Vector3.UP * (y - droop * 0.62)
				var e2: Vector3 = out * long * 0.74 + across * s * wide * 0.72 + Vector3.UP * (y - droop * 1.0)
				var ridge := green.lerp(snow, white)
				for tri in [[root, ridge, mid, ridge, e1, green], [e1, green, mid, ridge, notch, dark], [notch, dark, mid, ridge, e2, green], [e2, green, mid, ridge, tip, green.lerp(snow, white * 0.6)]]:
					var order := [0, 1, 2] if s < 0.0 else [0, 2, 1]
					for o in order:
						st.set_color(tri[o * 2 + 1])
						st.add_vertex(tri[o * 2])
	st.generate_normals()
	return st.commit()


## A bleached dead tree: a crooked trunk splitting into a few bare branches.
static func _dead_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_branch(st, rng, Vector3.ZERO, Vector3(0.1, 1, 0).normalized(), 3.2, 0.28, 0)
	st.generate_normals()
	return st.commit()


static func _branch(st: SurfaceTool, rng: RandomNumberGenerator, from: Vector3, dir: Vector3, length: float, radius: float, depth: int) -> void:
	var to := from + dir * length
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var side2 := dir.cross(side).normalized()
	var sides := 6
	var r2 := radius * 0.6
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var o0 := side * cos(a0) + side2 * sin(a0)
		var o1 := side * cos(a1) + side2 * sin(a1)
		st.add_vertex(from + o0 * radius)
		st.add_vertex(to + o0 * r2)
		st.add_vertex(from + o1 * radius)
		st.add_vertex(from + o1 * radius)
		st.add_vertex(to + o0 * r2)
		st.add_vertex(to + o1 * r2)
	if depth < 3:
		for i in (2 if depth > 0 else 3):
			var nd := (dir + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.1, 0.5), rng.randf_range(-0.9, 0.9))).normalized()
			_branch(st, rng, to, nd, length * rng.randf_range(0.5, 0.75), r2, depth + 1)


## Tyre walls on the outside of corners. They stand as one cheap multimesh with a solid
## collider; when a vehicle comes within reach of one, that wall turns into loose tyres
## (rigid bodies) so the vehicle ploughs through, slows down and sends them bouncing.
func _tyres(list: Array) -> void:
	_tyre_mesh = TorusMesh.new()
	_tyre_mesh.inner_radius = 0.28
	_tyre_mesh.outer_radius = 0.55
	_tyre_mesh.rings = 16
	_tyre_mesh.ring_segments = 8
	_tyre_mm = MultiMesh.new()
	_tyre_mm.transform_format = MultiMesh.TRANSFORM_3D
	_tyre_mm.mesh = _tyre_mesh
	var xforms: Array[Transform3D] = []
	for b in list:
		var basis := Basis(Vector3.UP, b[4])
		var origin := Vector3(b[0], b[1], b[2])
		var first := xforms.size()
		# A short wall of tyre stacks along the edge of the road.
		for k in range(-3, 4):
			var stack_pos := origin + basis.z * k * 1.15
			var h: float = race.terrain.height_at(stack_pos.x, stack_pos.z)
			for level in 3 + (k + 7) % 2:
				xforms.append(Transform3D(Basis(), Vector3(stack_pos.x, h + 0.13 + level * 0.25, stack_pos.z)))
		var wall := StaticBody3D.new()
		wall.set_meta("sound", "rubber")
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.1, 1.0, 8.0)
		cs.shape = box
		cs.transform = Transform3D(basis, origin + Vector3.UP * 0.5)
		wall.add_child(cs)
		add_child(wall)
		# A slightly bigger trigger: the wall comes apart just before anything touches it.
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 2 | Vehicle.REMOTE_LAYER
		var acs := CollisionShape3D.new()
		var abox := BoxShape3D.new()
		abox.size = Vector3(4.0, 3.0, 10.0)
		acs.shape = abox
		acs.transform = Transform3D(basis, origin + Vector3.UP * 0.8)
		area.add_child(acs)
		add_child(area)
		area.body_entered.connect(_on_tyre_wall_hit.bind(wall, area, first, xforms.size()), CONNECT_ONE_SHOT)
	_tyre_xforms = xforms
	_tyre_mm.instance_count = xforms.size()
	for i in xforms.size():
		_tyre_mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _tyre_mm
	mmi.material_override = _rubber_mat
	add_child(mmi)


var _tyre_mesh: TorusMesh
var _tyre_mm: MultiMesh
var _tyre_xforms: Array[Transform3D] = []


func _on_tyre_wall_hit(_body: Node3D, wall: StaticBody3D, area: Area3D, from: int, to: int) -> void:
	_scatter_tyres.call_deferred(wall, area, from, to)


func _scatter_tyres(wall: StaticBody3D, area: Area3D, from: int, to: int) -> void:
	wall.queue_free()
	area.queue_free()
	var debris := Debris.of(get_tree())
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.5
	mat.friction = 0.8
	var shape := CylinderShape3D.new()
	shape.radius = 0.55
	shape.height = 0.27
	for i in range(from, to):
		var t: Transform3D = _tyre_xforms[i]
		_tyre_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), t.origin))
		var b := RigidBody3D.new()
		# On the husk layer: vehicles collide with loose tyres and shove them about.
		b.collision_layer = Wreckage.LAYER_HUSK
		b.collision_mask = 1 | 2 | Wreckage.LAYER_HUSK
		b.mass = 14.0
		b.physics_material_override = mat
		b.set_meta("sound", "rubber")
		var cs := CollisionShape3D.new()
		cs.shape = shape
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = _tyre_mesh
		mi.material_override = _rubber_mat
		b.add_child(mi)
		debris.add(b, t, "wheel", 40.0 + randf() * 10.0)
		b.body_entered.connect(_kick_tyre.bind(b))


## A vehicle ploughing into a loose tyre sends it flying: up, ahead and spinning.
func _kick_tyre(other: Node, tyre: RigidBody3D) -> void:
	var v := other as Vehicle
	if v == null or tyre.has_meta("kicked") or v.linear_velocity.length() < 6.0:
		return
	tyre.set_meta("kicked", true)
	var vel := v.linear_velocity
	var side := Vector3(-vel.z, 0.0, vel.x).normalized() * randf_range(-4.0, 4.0)
	tyre.linear_velocity = vel * randf_range(0.7, 1.15) + Vector3.UP * randf_range(3.0, 8.0) * clampf(vel.length() / 25.0, 0.4, 1.3) + side
	tyre.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))


func _banners(list: Array) -> void:
	var cloth := ShaderMaterial.new()
	cloth.shader = load("res://shaders/banner.gdshader")
	var colors := [Color(0.75, 0.2, 0.08), Color(0.85, 0.65, 0.2), Color(0.15, 0.13, 0.12), Color(0.9, 0.85, 0.72)]
	var i := 0
	for b in list:
		var root := Node3D.new()
		root.position = Vector3(b[0], b[1], b[2])
		root.rotation.y = b[4]
		add_child(root)
		for side in [-1.0, 1.0]:
			var pole := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.08
			cyl.bottom_radius = 0.1
			cyl.height = 6.0
			pole.mesh = cyl
			pole.material_override = _rust_mat
			pole.position = Vector3(side * 3.0, 3.0, 0.0)
			root.add_child(pole)
		var flag := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(5.8, 2.2)
		q.subdivide_width = 16
		q.subdivide_depth = 6
		q.orientation = PlaneMesh.FACE_Z
		flag.mesh = q
		var m := cloth.duplicate() as ShaderMaterial
		m.set_shader_parameter("base", colors[i % colors.size()])
		m.set_shader_parameter("seed", float(i))
		flag.material_override = m
		flag.position = Vector3(0.0, 4.6, 0.0)
		root.add_child(flag)
		i += 1


## Fences of rusted corrugated sheet along the roadside, leaning at odd angles. They run
## parallel to the road (the prop's z axis is the road's direction), well back from its edge.
func _scrapwalls(list: Array) -> void:
	var body := StaticBody3D.new()
	body.set_meta("sound", "metal")
	add_child(body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for b in list:
		var root := Node3D.new()
		root.position = Vector3(b[0], b[1], b[2])
		root.rotation.y = b[4]
		add_child(root)
		for k in range(-2, 3):
			var sheet := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.06, 2.6, 2.4)
			sheet.mesh = bm
			sheet.material_override = _iron_mat
			var at := root.to_global(Vector3(0.0, 0.0, k * 2.2))
			var ground: float = race.terrain.height_at(at.x, at.z)
			sheet.position = Vector3(rng.randf_range(-0.2, 0.2), ground - root.position.y + 1.2, k * 2.2)
			sheet.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.15, 0.15))
			root.add_child(sheet)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.6, 2.6, 11.0)
		cs.shape = box
		cs.transform = Transform3D(Basis(Vector3.UP, b[4]), root.position + Vector3.UP * 1.3)
		body.add_child(cs)


func _wrecks(list: Array) -> void:
	var sunk := 0.4 if race.track.env.get("wayside", "") == "swamp" else 0.0   # the mud has had them a while
	var i := 0
	for b in list:
		# Cars and trucks; a dead bike just looks like scrap.
		var d: Dictionary = VehicleDefs.by_id(["buggy", "rally", "plugger", "rally", "rig"][i % 5])
		i += 1
		var path: String = d.model
		var node: Node3D
		if ResourceLoader.exists(path):
			node = (load(path) as PackedScene).instantiate()
		else:
			node = MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = d.box
			(node as MeshInstance3D).mesh = bm
		node.position = Vector3(b[0], b[1] - (0.3 if sunk == 0.0 else sunk * float(d.box.y)), b[2])
		node.rotation = Vector3(randf_range(-0.3, 0.3), b[4], PI if i % 3 == 0 else randf_range(-0.4, 0.4))
		add_child(node)
		_burnt(node)


func _burnt(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _rust_mat


## Start/finish: two stacks of rusted containers with a girder and a banner across the track.
func _gantry() -> void:
	var f: Transform3D = race.track.main.frame(0)
	var half: float = race.track.main.width[0] * 0.5 + 3.0
	var root := Node3D.new()
	var flat := Vector3(-f.basis.z.x, 0.0, -f.basis.z.z).normalized()
	root.transform = Transform3D(Basis.looking_at(flat, Vector3.UP), f.origin)
	add_child(root)
	var body := StaticBody3D.new()
	body.set_meta("sound", "metal")
	root.add_child(body)
	for side in [-1.0, 1.0]:
		for level in 3:
			var c := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(2.6, 2.6, 6.0)
			c.mesh = bm
			c.material_override = _iron_mat
			c.position = Vector3(side * (half + 1.3), 1.3 + level * 2.6, 0.0)
			c.rotation.y = randf_range(-0.08, 0.08)
			root.add_child(c)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.6, 7.8, 6.0)
		cs.shape = box
		cs.position = Vector3(side * (half + 1.3), 3.9, 0.0)
		body.add_child(cs)
	var beam := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(half * 2.0 + 5.2, 0.8, 1.0)
	beam.mesh = bb
	beam.material_override = _rust_mat
	beam.position = Vector3(0.0, 8.2, 0.0)
	root.add_child(beam)
	var sign := Label3D.new()
	sign.text = "DIRTRACE"
	sign.font = preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
	sign.font_size = 360
	sign.pixel_size = 0.01
	sign.modulate = Color(0.95, 0.5, 0.15)
	sign.outline_modulate = Color(0.08, 0.05, 0.03)
	sign.outline_size = 40
	sign.double_sided = false   # each face reads the right way round from its own side
	sign.position = Vector3(0.0, 9.9, 0.55)   # faces back down the grid
	root.add_child(sign)
	var sign2 := sign.duplicate() as Label3D
	sign2.position = Vector3(0.0, 9.9, -0.55)
	sign2.rotation.y = PI
	root.add_child(sign2)
	var board := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(half * 1.5, 2.6, 0.3)
	board.mesh = pb
	board.material_override = _iron_mat
	board.position = Vector3(0.0, 9.9, 0.0)
	root.add_child(board)
	# Chequered line painted in the dirt.
	var line := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(half * 2.0 - 6.0, 2.0)
	line.mesh = pm
	var lm := ShaderMaterial.new()
	lm.shader = load("res://shaders/checker_decal.gdshader")
	line.material_override = lm
	line.position = Vector3(0.0, 0.08, 0.0)
	root.add_child(line)
