class_name Terrain
extends Node3D

## The baked terrain of a track (see tools/track/bake_track.py): a heightmap collider for the
## arena, and a camera-following grid mesh that the terrain shader displaces from the same
## heights, out to the far mountains. Also answers "what's the ground here?" for the tyres.

const GRID := 384          ## grid cells per side
const NEAR_SPACING := 1.0  ## metres between vertices under the camera
const REACH := 3800.0      ## metres from the camera to the grid's edge

var fine_size := 1536
var far_size := 1024
var far_res := 8.0
var heights := PackedFloat32Array()
var splat_image: Image
var water: Array = []       ## [{center: Vector3, radius: float}]
var _mesh: MeshInstance3D
var _material: ShaderMaterial


func load_track(dir: String, info: Dictionary) -> void:
	fine_size = int(info.get("fine_size", 1536))
	far_size = int(info.get("far_size", 1024))
	far_res = float(info.get("far_res", 8.0))
	heights = FileAccess.get_file_as_bytes(dir.path_join("height.bin")).to_float32_array()
	var far := FileAccess.get_file_as_bytes(dir.path_join("far.bin")).to_float32_array()
	var splat_tex := load(dir.path_join("splat.png")) as Texture2D
	splat_image = splat_tex.get_image()
	if splat_image.is_compressed():
		splat_image.decompress()
	for w in info.get("water", []):
		water.append({"center": Vector3(w.center[0], w.center[1], w.center[2]), "radius": float(w.radius)})
	_build_collision()
	_build_mesh(far, splat_tex)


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


func _build_mesh(far: PackedFloat32Array, splat_tex: Texture2D) -> void:
	var fine_img := Image.create_from_data(fine_size, fine_size, false, Image.FORMAT_RF, heights.to_byte_array())
	var far_img := Image.create_from_data(far_size, far_size, false, Image.FORMAT_RF, far.to_byte_array())
	# Mip pyramids: distant vertices read pre-filtered heights (see the shader's fine_h/far_h).
	fine_img.generate_mipmaps()
	far_img.generate_mipmaps()
	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/terrain.gdshader")
	_material.set_shader_parameter("height_fine", ImageTexture.create_from_image(fine_img))
	_material.set_shader_parameter("height_far", ImageTexture.create_from_image(far_img))
	_material.set_shader_parameter("splat", splat_tex)
	_material.set_shader_parameter("albedo_rough", load("res://assets/terrain/albedo_rough.png"))
	_material.set_shader_parameter("normals", load("res://assets/terrain/normal.png"))
	_material.set_shader_parameter("fine_size", float(fine_size))
	_material.set_shader_parameter("far_size", float(far_size))
	_material.set_shader_parameter("far_res", far_res)
	_material.set_shader_parameter("grid_reach", REACH)
	_material.set_shader_parameter("grid_half", GRID / 2.0)
	_material.set_shader_parameter("grid_near", NEAR_SPACING)
	_mesh = MeshInstance3D.new()
	_mesh.name = "TerrainMesh"
	_mesh.mesh = _grid_mesh()
	_mesh.material_override = _material
	# The shader moves every vertex, so the real bounds are unknown: never cull it.
	_mesh.custom_aabb = AABB(Vector3(-REACH, -200.0, -REACH), Vector3(REACH * 2.0, 1200.0, REACH * 2.0))
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mesh)


## A square grid whose spacing grows with distance from the centre: 1 m under the camera,
## tens of metres at the horizon. Vertex positions are warped, the topology is regular.
func _grid_mesh() -> ArrayMesh:
	var n := GRID + 1
	var half := GRID / 2.0
	var a := NEAR_SPACING * half / REACH
	var verts := PackedVector3Array()
	verts.resize(n * n)
	for j in n:
		var v := (j - half) / half
		var z := signf(v) * (a * absf(v) + (1.0 - a) * pow(absf(v), 3.0)) * REACH
		for i in n:
			var u := (i - half) / half
			var x := signf(u) * (a * absf(u) + (1.0 - a) * pow(absf(u), 3.0)) * REACH
			verts[j * n + i] = Vector3(x, 0.0, z)
	var idx := PackedInt32Array()
	idx.resize(GRID * GRID * 6)
	var k := 0
	for j in GRID:
		for i in GRID:
			var a0 := j * n + i
			var a1 := a0 + 1
			var b0 := a0 + n
			var b1 := b0 + 1
			# Alternate the diagonal for a less directional look.
			if (i + j) % 2 == 0:
				idx[k] = a0; idx[k + 1] = a1; idx[k + 2] = b1
				idx[k + 3] = a0; idx[k + 4] = b1; idx[k + 5] = b0
			else:
				idx[k] = a0; idx[k + 1] = a1; idx[k + 2] = b0
				idx[k + 3] = a1; idx[k + 4] = b1; idx[k + 5] = b0
			k += 6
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


## Keep the grid centred under the camera, snapped to the far map's spacing so the coarse
## vertices don't swim as it moves.
func follow(camera_pos: Vector3) -> void:
	if _mesh:
		var snap := far_res
		_mesh.global_position = Vector3(snappedf(camera_pos.x, snap), 0.0, snappedf(camera_pos.z, snap))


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


## The splat at a world position: r road, g mud, b across-track, a rock line.
func splat_at(x: float, z: float) -> Color:
	var px := clampi(int(x + fine_size * 0.5), 0, fine_size - 1)
	var pz := clampi(int(z + fine_size * 0.5), 0, fine_size - 1)
	return splat_image.get_pixel(px, pz)


func in_water(p: Vector3) -> bool:
	for w in water:
		var c: Vector3 = w.center
		if p.y < c.y + 0.25 and Vector2(p.x - c.x, p.z - c.z).length() < w.radius:
			return true
	return false


func surface_at(p: Vector3) -> int:
	if in_water(p):
		return Vehicle.Surface.WATER
	var s := splat_at(p.x, p.z)
	if s.g > 0.45:
		return Vehicle.Surface.MUD
	if s.r > 0.5:
		return Vehicle.Surface.ROCK if s.a > 0.5 else Vehicle.Surface.DIRT
	if normal_at(p.x, p.z).y < 0.8:
		return Vehicle.Surface.ROCK
	return Vehicle.Surface.SAND if s.r < 0.1 else Vehicle.Surface.GRAVEL
