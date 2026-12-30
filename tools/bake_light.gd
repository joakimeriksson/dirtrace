extends SceneTree
## Vehicles for browsers: every mesh becomes one surface (its lenses and glass stay apart) that
## carries its materials' numbers in the vertex colour's blue, with about half the triangles. Damage
## shapes are kept. Drawn with shaders/vehicle_light.gdshader. Run by tools/web_build.sh:
##   godot --headless --path build/web_src -s tools/bake_light.gd

const APART := ["glass", "taillamp"]
const KEEP := 0.55      # share of the triangles that stay


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://models/vehicles_light"))
	for file in DirAccess.get_files_at("res://models/vehicles"):
		if file.get_extension() != "glb":
			continue
		var root: Node = load("res://models/vehicles/" + file).instantiate()
		root.scene_file_path = ""
		var was := [0, 0]
		var now := [0, 0]
		var done := {}
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_count(mi.mesh, was)
			if not done.has(mi.mesh):
				done[mi.mesh] = _light(mi.mesh)
			mi.mesh = done[mi.mesh]
			_count(mi.mesh, now)
		for n in root.find_children("*", "", true, false):
			n.owner = root
		var scene := PackedScene.new()
		var err := scene.pack(root)
		if err == OK:
			err = ResourceSaver.save(scene, "res://models/vehicles_light/%s.scn" % file.get_basename(), ResourceSaver.FLAG_COMPRESS)
		print("light %s: %d surfaces, %d triangles -> %d, %d  %s" % [file, was[0], was[1], now[0], now[1], error_string(err)])
		root.free()
	quit()


func _count(mesh: Mesh, sum: Array) -> void:
	for i in mesh.get_surface_count():
		sum[0] += 1
		sum[1] += mesh.surface_get_array_index_len(i) / 3


func _light(mesh: ArrayMesh) -> ArrayMesh:
	var groups := {}      # material name for a surface that stays apart, "merged" for the rest -> surfaces
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		var role := m.resource_name.get_slice(".", 0) if m else ""
		var key := role if role in APART or not role in VehicleMaterials.ROLES else "merged"
		groups.get_or_add(key, []).append([i, maxi(VehicleMaterials.ROLES.find(role), 0)])
	var out := ImporterMesh.new()
	out.set_blend_shape_mode(mesh.blend_shape_mode)
	for b in mesh.get_blend_shape_count():
		out.add_blend_shape(mesh.get_blend_shape_name(b))
	for key in groups:
		var got := _join(mesh, groups[key])
		got = _thin(got[0], got[1], mesh)
		var m := StandardMaterial3D.new()
		m.resource_name = key
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, got[0], got[1], {}, m, key)
	out.generate_lods(60.0, 25.0, [])
	return out.get_mesh()


## The surfaces as one: [arrays, blend shapes' arrays].
func _join(mesh: ArrayMesh, surfaces: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var index := PackedInt32Array()
	var shapes := []
	for b in mesh.get_blend_shape_count():
		shapes.append([PackedVector3Array(), PackedVector3Array()])
	for s in surfaces:
		var a := mesh.surface_get_arrays(s[0])
		var from := v.size()
		var count: int = a[Mesh.ARRAY_VERTEX].size()
		v.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		for i in count:
			var wear: Color = a[Mesh.ARRAY_COLOR][i] if a[Mesh.ARRAY_COLOR] else Color.WHITE
			c.append(Color(wear.r, wear.g, float(s[1]) / 63.0))
		for i in a[Mesh.ARRAY_INDEX]:
			index.append(from + i)
		var bent := mesh.surface_get_blend_shape_arrays(s[0])
		for b in shapes.size():
			shapes[b][0].append_array(bent[b][Mesh.ARRAY_VERTEX])
			shapes[b][1].append_array(bent[b][Mesh.ARRAY_NORMAL])
	return _pack(v, n, c, index, shapes)


func _pack(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, index: PackedInt32Array, shapes: Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = index
	var bent: Array[Array] = []
	for s in shapes:
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = s[0]
		b[Mesh.ARRAY_NORMAL] = s[1]
		bent.append(b)
	return [a, bent]


## The first coarser version with about KEEP of the triangles, without the corners it doesn't use.
func _thin(a: Array, bent: Array[Array], mesh: ArrayMesh) -> Array:
	var trial := ImporterMesh.new()
	trial.set_blend_shape_mode(mesh.blend_shape_mode)
	for b in mesh.get_blend_shape_count():
		trial.add_blend_shape(mesh.get_blend_shape_name(b))
	trial.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, bent)
	trial.generate_lods(60.0, 25.0, [])
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for l in trial.get_surface_lod_count(0):
		var lod := trial.get_surface_lod_indices(0, l)
		if lod.size() >= a[Mesh.ARRAY_INDEX].size() * KEEP * 0.75:
			index = lod
	var place := {}
	var order := PackedInt32Array()
	var packed := PackedInt32Array()
	for i in index:
		if not place.has(i):
			place[i] = order.size()
			order.append(i)
		packed.append(place[i])
	var pick := func(from, into):
		for i in order:
			into.append(from[i])
		return into
	var shapes := []
	for b in bent:
		shapes.append([pick.call(b[Mesh.ARRAY_VERTEX], PackedVector3Array()), pick.call(b[Mesh.ARRAY_NORMAL], PackedVector3Array())])
	return _pack(pick.call(a[Mesh.ARRAY_VERTEX], PackedVector3Array()), pick.call(a[Mesh.ARRAY_NORMAL], PackedVector3Array()),
		pick.call(a[Mesh.ARRAY_COLOR], PackedColorArray()), packed, shapes)
