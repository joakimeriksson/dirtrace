class_name Lite
## The light picture for browsers, where every draw call is dear: vehicles without the dirt layer,
## one simple shadow for each part, scenery that ends sooner, and fewer rivals. Off on the desktop.

static var on := OS.has_feature("web") or OS.has_environment("DR_LITE")
const RIVALS := 5
const SIGHT := 260.0      # metres to which ordinary scenery is drawn
static var _shadows := {}   # mesh -> the same shape as a single surface


## The browser's version of a vehicle model (tools/bake_light.gd).
static func model(path: String) -> String:
	return path.replace("/vehicles/", "/vehicles_light/").replace(".glb", ".scn")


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
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or mi.mesh == null:
			continue
		var small := mi.mesh.get_aabb().get_longest_axis_size() < 0.7
		if mi.mesh.get_surface_count() < 2 and not small:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if small:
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


## Draw everything on the track once, from above and behind a dark screen, before the start: a
## browser prepares things the first time it draws them, which otherwise freezes the race half a
## second when the festival comes into sight.
static func rehearse(race: Node3D, scenery_root: Node) -> void:
	var ranges := {}
	for node: GeometryInstance3D in scenery_root.find_children("*", "GeometryInstance3D", true, false):
		ranges[node] = node.visibility_range_end
		node.visibility_range_end = 0.0
	var before := race.get_viewport().get_camera_3d()
	var cover := CanvasLayer.new()
	cover.layer = 90
	var dark := ColorRect.new()
	dark.color = Color(0.05, 0.035, 0.025)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(dark)
	race.add_child(cover)
	var above := Camera3D.new()
	above.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	above.far = 5000.0
	above.fov = 80.0
	above.rotation_degrees.x = -90.0
	race.add_child(above)
	var middle := AABB()
	for node in ranges:
		var at: Vector3 = node.global_position
		middle = AABB(at, Vector3.ZERO) if middle.position == Vector3.ZERO and middle.size == Vector3.ZERO else middle.expand(at)
	for height: float in [1100.0, 420.0]:
		above.position = middle.get_center() + Vector3.UP * height
		above.make_current()
		for i in 3:
			await race.get_tree().process_frame
			if not is_instance_valid(race) or not race.is_inside_tree():
				return
	for node in ranges:
		if is_instance_valid(node):
			node.visibility_range_end = ranges[node]
	if is_instance_valid(before):
		before.make_current()
	above.queue_free()
	cover.queue_free()
