class_name Lite
## The light picture for browsers, where every draw call is dear: vehicles without the dirt layer,
## one simple shadow for each part, scenery that ends sooner, and fewer rivals. Off on the desktop.

static var on := OS.has_feature("web") or OS.has_environment("DR_LITE")
const RIVALS := 5
const SIGHT := 260.0      # metres to which ordinary scenery is drawn
static var _shadows := {}   # mesh -> the same shape as a single surface


static func rivals(all: Array) -> Array:
	return all.slice(0, RIVALS) if on else all


## All of a mesh's surfaces as one, for the shadow alone: one draw call instead of a dozen.
static func _shadow_mesh(mesh: Mesh) -> Mesh:
	if not _shadows.has(mesh):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in mesh.get_surface_count():
			st.append_from(mesh, i, Transform3D.IDENTITY)
		_shadows[mesh] = st.commit()
	return _shadows[mesh]


static func vehicle(meshes: Array) -> void:
	for mi: MeshInstance3D in meshes:
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or mi.mesh == null or mi.mesh.get_surface_count() < 2:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh.get_aabb().get_longest_axis_size() < 0.7:
			continue
		var s := MeshInstance3D.new()
		s.name = "fx_shadow"
		s.mesh = _shadow_mesh(mi.mesh)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mi.add_child(s)


## Small things stop sooner than big ones, and only what's large throws a shadow.
static func scenery(root: Node) -> void:
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if node is GPUParticles3D:
			continue
		var size := node.get_aabb().get_longest_axis_size()
		var sight := clampf(size * 45.0, 60.0, SIGHT) if size < 25.0 else 1200.0
		node.visibility_range_end = minf(node.visibility_range_end, sight) if node.visibility_range_end > 0.0 else sight
		if size < 2.0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
