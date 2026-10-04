class_name Scenery
extends Node3D

## Everything that stands on the terrain: boulders (MultiMesh, with colliders for the big ones
## near the track), dead trees, tyre walls on the outside of corners, scrap barriers, flapping
## banners, rusted wrecks, and the start gantry. Positions come from the baker (track.json).

const TEX := "res://assets/textures/"

var race   ## the Race, or anything with `track` and `terrain`
var festival: Festival   ## the crowd, stage and camp at the start line
var _rock_mat: StandardMaterial3D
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
	_tyres(props.get("tyres", []))
	_banners(props.get("banner", []))
	_scrapwalls(props.get("scrapwall", []))
	_wrecks(props.get("wreck", []))
	_gantry()
	festival = Festival.new()
	festival.name = "Festival"
	add_child(festival)
	festival.build(race)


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
	_rock_mat = _pbr("rock_boulder_cracked", 6.0, Color(1.0, 0.92, 0.85))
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


## A lumpy rock: a sphere pushed in and out by noise, flattened a little, sitting on its base.
static func rock_mesh(seed: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 1.1
	noise.fractal_octaves = 4
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 28
	sphere.rings = 16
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
		meshes.append(rock_mesh(11 + i * 7))
	var buckets: Array = []
	for i in variants:
		buckets.append([])
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("sound", "rock")
	add_child(body)
	for i in list.size():
		var b: Array = list[i]
		buckets[i % variants].append(b)
	for i in variants:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[i]
		mm.instance_count = buckets[i].size()
		for j in buckets[i].size():
			var b: Array = buckets[i][j]
			var s: float = b[3]
			# On a slope the downhill side would hang in the air: bury steep-ground rocks deeper.
			var n: Vector3 = race.terrain.normal_at(b[0], b[2])
			var pos := Vector3(b[0], b[1] - s * (0.25 + 0.9 * (1.0 - n.y)), b[2])
			var basis := Basis(Vector3.UP, b[4]).scaled(Vector3.ONE * s)
			mm.set_instance_transform(j, Transform3D(basis, pos))
			if s > 1.2:
				var cs := CollisionShape3D.new()
				var sh := SphereShape3D.new()
				sh.radius = s * 0.8
				cs.shape = sh
				cs.position = pos + Vector3.UP * s * 0.1
				body.add_child(cs)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _rock_mat
		mmi.visibility_range_end = 1400.0
		add_child(mmi)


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
		area.collision_mask = 2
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
	var defs := VehicleDefs.ALL
	var i := 0
	for b in list:
		var d: Dictionary = defs[i % 2]   # buggies and rigs; a dead bike just looks like scrap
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
		node.position = Vector3(b[0], b[1] - 0.3, b[2])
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
