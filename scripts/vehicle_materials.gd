class_name VehicleMaterials
extends RefCounted

## The game's materials for vehicle models, by the role names the Blender scripts give their
## materials (see tools/blender/common.py). Textured with CC0 Poly Haven scans, mapped
## triplanar in object space because the models carry no UVs.

const TEX := "res://assets/textures/"
static var _cache := {}


static func _tex(name: String, map: String) -> Texture2D:
	return load(TEX + name + "/" + map + ".jpg")


static func _pbr(name: String, scale: float, tint := Color.WHITE, metallic := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(name, "diff")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(name, "nor_gl")
	m.roughness_texture = _tex(name, "rough")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _flat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


static func paint(color: Color) -> Material:
	var key := "paint_" + color.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vehicle_paint.gdshader")
	m.set_shader_parameter("paint", color)
	m.set_shader_parameter("albedo_tex", _tex("rusty_metal_02", "diff"))
	m.set_shader_parameter("normal_tex", _tex("rusty_metal_02", "nor_gl"))
	m.set_shader_parameter("rough_tex", _tex("rusty_metal_02", "rough"))
	_cache[key] = m
	return m


static func role(name: String) -> Material:
	if _cache.has(name):
		return _cache[name]
	var m: Material
	match name:
		"metal":
			m = _pbr("metal_plate", 0.8, Color(0.75, 0.75, 0.72), 0.7)
		"rust":
			m = _pbr("rust_coarse_01", 1.2, Color.WHITE, 0.25)
		"rubber":
			m = _flat(Color(0.035, 0.032, 0.03), 0.0, 0.93)
		"chrome":
			m = _flat(Color(0.75, 0.73, 0.7), 1.0, 0.22)
		"glass":
			m = _flat(Color(0.06, 0.07, 0.07), 0.2, 0.05)
		"dark":
			m = _pbr("rusty_metal_02", 0.9, Color(0.22, 0.2, 0.19), 0.6)
		"leather":
			m = _flat(Color(0.2, 0.11, 0.06), 0.0, 0.65)
		"cloth":
			m = _flat(Color(0.32, 0.27, 0.2), 0.0, 0.95)
		"skin":
			m = _flat(Color(0.55, 0.38, 0.28), 0.0, 0.6)
		"bone":
			m = _flat(Color(0.85, 0.8, 0.68), 0.0, 0.55)
		"lamp":
			var lm := _flat(Color(1.0, 0.85, 0.55), 0.0, 0.3)
			lm.emission_enabled = true
			lm.emission = Color(1.0, 0.8, 0.5)
			lm.emission_energy_multiplier = 3.0
			m = lm
		_:
			return null
	_cache[name] = m
	return m


## Swap a model's imported materials for the game's, painting the body in `color`.
static func apply(root: Node, color: Color) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var src := mesh.surface_get_material(s)
			if src == null:
				continue
			var role_name := src.resource_name.get_slice(".", 0)
			var mat: Material = paint(color) if role_name == "paint" else role(role_name)
			if mat:
				(mi as MeshInstance3D).set_surface_override_material(s, mat)
