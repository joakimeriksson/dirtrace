class_name VehicleMaterials
extends RefCounted

## The game's materials for vehicle models, by the role names the Blender scripts give their
## materials (see tools/blender/common.py). Textured with CC0 Poly Haven scans, mapped
## triplanar in object space because the models carry no UVs.

const TEX := "res://assets/textures/"
## Every material a vehicle can have, by number: the browser's models carry these (tools/bake_light.gd).
const ROLES := ["paint", "accent", "metal", "rust", "rubber", "chrome", "dark", "leather", "cloth", "skin", "bone", "lamp", "amber",
	"goggle", "white", "black", "plastic", "alloy", "gunmetal", "gold", "jersey", "jersey2", "pants", "kit_black", "glove", "strap",
	"boot", "boot2", "helmet", "helmet2", "glass", "taillamp"]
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


static func _glow(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := _flat(color, 0.0, 0.25)
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


static func _flat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


static func _worn(color: Color, metal: float, rough: float, edge_color: Color, edge_metal: float, edge: float, grime: float) -> ShaderMaterial:
	return FxLib.shader("res://shaders/worn_surface.gdshader", {"color": color, "metal": metal, "rough": rough,
			"edge_color": edge_color, "edge_metal": edge_metal, "edge": edge, "grime": grime})


## How much rust shows through the racers' paint (0 clean, 1 the shader's scrapyard default).
const PAINT_WEAR := 0.17


static func paint(color: Color, wear := PAINT_WEAR) -> Material:
	var key := "paint_%s_%.2f" % [color.to_html(), wear]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vehicle_paint.gdshader")
	m.set_shader_parameter("paint", color)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("albedo_tex", _tex("rusty_metal_02", "diff"))
	m.set_shader_parameter("normal_tex", _tex("rusty_metal_02", "nor_gl"))
	m.set_shader_parameter("rough_tex", _tex("rusty_metal_02", "rough"))
	_cache[key] = m
	return m


## The livery's second colour, picked to stand out against the paint: the complementary hue,
## bright; on greys, blacks and creams (no hue to speak of) a signal orange.
static func accent_color(color: Color) -> Color:
	if color.s < 0.3:
		return Color(0.95, 0.42, 0.05) if color.v > 0.25 else Color(0.95, 0.75, 0.1)
	var h := fposmod(color.h + 0.5, 1.0)
	return Color.from_hsv(h, clampf(color.s, 0.65, 0.9), 0.9)


static func accent(color: Color) -> Material:
	return paint(accent_color(color), 0.05)


static func cloth(color: Color, grime := 0.5) -> Material:
	return _surface("res://shaders/kit_cloth.gdshader", color, {"grime": grime})


static func plastic(color: Color, gloss := 0.45, wear := 0.5) -> Material:
	return _surface("res://shaders/race_plastic.gdshader", color, {"gloss": gloss, "wear": wear})


static func _surface(shader: String, color: Color, params: Dictionary) -> Material:
	var key := "%s_%s_%s" % [shader.get_file(), color.to_html(), params]
	if not _cache.has(key):
		var m := FxLib.shader(shader, params)
		m.set_shader_parameter("color", color)
		_cache[key] = m
	return _cache[key]


## What the riders and drivers wear, in the racer's colours; null if it isn't race kit.
static func kit(name: String, color: Color) -> Material:
	# Real kit is the team colour with white and black, not two bright colours.
	var second := Color(0.70, 0.68, 0.63) if color.v < 0.75 or color.s > 0.4 else Color(0.14, 0.14, 0.15)
	match name:
		"jersey":
			return cloth(color.lerp(Color(0.5, 0.48, 0.45), 0.12))
		"jersey2":
			return cloth(second)
		"pants":
			return cloth(Color(0.44, 0.42, 0.39), 0.75)
		"kit_black":
			return cloth(Color(0.085, 0.085, 0.09), 0.45)
		"glove":
			return cloth(Color(0.12, 0.12, 0.125), 0.6)
		"strap":
			return cloth(Color(0.16, 0.16, 0.17), 0.4)
		"boot":
			return plastic(Color(0.52, 0.5, 0.46), 0.3, 1.0)
		"boot2":
			return plastic(Color(0.1, 0.1, 0.105), 0.35, 0.8)
		"helmet":
			return plastic(Color(0.74, 0.73, 0.7).lerp(color, 0.12), 0.62, 0.35)
		"helmet2":
			return plastic(color, 0.62, 0.35)
	return null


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
			m = _worn(Color(0.03, 0.028, 0.027), 0.0, 0.86, Color(0.12, 0.11, 0.1), 0.0, 0.55, 0.8)
		"chrome":
			m = _worn(Color(0.62, 0.6, 0.57), 1.0, 0.26, Color(0.75, 0.73, 0.7), 1.0, 0.2, 0.7)
		"glass":
			# Tinted, and seen through: the cabins have seats and a driver in them.
			var g := _flat(Color(0.05, 0.065, 0.07, 0.42), 0.0, 0.05)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.metallic_specular = 0.9
			m = g
		"dark":
			m = _pbr("rusty_metal_02", 0.9, Color(0.22, 0.2, 0.19), 0.6)
		"leather":
			m = _worn(Color(0.17, 0.09, 0.05), 0.0, 0.6, Color(0.36, 0.23, 0.14), 0.0, 0.7, 0.7)
		"cloth":
			m = _flat(Color(0.32, 0.27, 0.2), 0.0, 0.95)
		"skin":
			m = _flat(Color(0.55, 0.38, 0.28), 0.0, 0.6)
		"bone":
			m = _flat(Color(0.85, 0.8, 0.68), 0.0, 0.55)
		"lamp":
			m = _glow(Color(1.0, 0.92, 0.75), Color(1.0, 0.88, 0.65), 3.5)
		"taillamp":
			m = _glow(Color(0.8, 0.05, 0.03), Color(1.0, 0.06, 0.03), 2.5)
		"amber":
			m = _glow(Color(1.0, 0.55, 0.08), Color(1.0, 0.5, 0.05), 2.5)
		"goggle":
			m = _flat(Color(0.5, 0.2, 0.04), 0.85, 0.12)
		"white":
			m = _worn(Color(0.7, 0.69, 0.66), 0.0, 0.5, Color(0.42, 0.4, 0.37), 0.0, 0.5, 0.75)
		"black":
			m = _worn(Color(0.028, 0.028, 0.03), 0.0, 0.5, Color(0.16, 0.155, 0.15), 0.0, 0.45, 0.6)
		"plastic":
			m = _worn(Color(0.05, 0.05, 0.053), 0.0, 0.66, Color(0.2, 0.19, 0.18), 0.0, 0.5, 0.7)
		"alloy":
			m = _worn(Color(0.5, 0.5, 0.505), 0.9, 0.46, Color(0.72, 0.71, 0.7), 1.0, 0.6, 0.85)
		"gunmetal":
			m = _worn(Color(0.13, 0.13, 0.138), 0.75, 0.44, Color(0.42, 0.41, 0.4), 1.0, 0.7, 0.75)
		"gold":
			m = _worn(Color(0.6, 0.4, 0.15), 0.95, 0.4, Color(0.7, 0.62, 0.48), 1.0, 0.45, 0.8)
		_:
			return null
	_cache[name] = m
	return m


## The material a model's `role` gets on a vehicle painted in `color`.
static func _for_role(role_name: String, color: Color, moulded: bool) -> Material:
	match role_name:
		"paint":
			return plastic(color) if moulded else paint(color)
		"accent":
			return plastic(Color(0.13, 0.13, 0.14)) if moulded else accent(color)
	var mat := kit(role_name, color)
	return mat if mat else role(role_name)


## All of them in one, for the browser's models (shaders/vehicle_light.gdshader). One for each
## vehicle, since it also holds how dirty that vehicle is.
static func light(color: Color, moulded: bool) -> ShaderMaterial:
	const SCANS := {"metal": Color(0.42, 0.41, 0.39), "rust": Color(0.36, 0.2, 0.12), "dark": Color(0.12, 0.105, 0.095)}   # what the textures come to
	var base := PackedVector4Array()
	var rim := PackedVector4Array()
	var kind := PackedVector4Array()
	for name in ROLES:
		var m := _for_role(name, color, moulded)
		var c := Color(0.5, 0.5, 0.5)
		var e := Color(0.4, 0.38, 0.35)
		var glow := 0.0
		var edge_metal := 0.0
		var k := Vector4(0.0, 0.6, 0.3, 0.6)
		if m is StandardMaterial3D:
			c = SCANS.get(name, m.albedo_color)
			k = Vector4(m.metallic, 0.7 if SCANS.has(name) else m.roughness, 0.3 if SCANS.has(name) else 0.0, 0.5)
			glow = m.emission_energy_multiplier if m.emission_enabled else 0.0
		elif m is ShaderMaterial:
			var get_or := func(key: String, other): return other if m.get_shader_parameter(key) == null else m.get_shader_parameter(key)
			c = get_or.call("paint", get_or.call("color", c))
			match m.shader.resource_path.get_file():
				"vehicle_paint.gdshader":
					k = Vector4(0.1, 0.42, 0.5, 0.45)
					c = c.lerp(Color(0.72, 0.68, 0.62), 0.14)   # the worn sheet shows through
					e = Color(0.34, 0.24, 0.18)
				"race_plastic.gdshader":
					k = Vector4(0.0, 0.85 - float(get_or.call("gloss", 0.45)) * 0.8, 0.3, 0.5)
					e = c.lerp(Color(0.6, 0.58, 0.55), 0.4)
				"kit_cloth.gdshader":
					k = Vector4(0.0, 0.95, 0.0, float(get_or.call("grime", 0.5)))
				_:
					k = Vector4(get_or.call("metal", 0.0), get_or.call("rough", 0.5), get_or.call("edge", 0.5), get_or.call("grime", 0.6))
					e = get_or.call("edge_color", e)
					edge_metal = get_or.call("edge_metal", 0.0)
		c = c.srgb_to_linear()
		e = e.srgb_to_linear()
		base.append(Vector4(c.r, c.g, c.b, glow))
		rim.append(Vector4(e.r, e.g, e.b, edge_metal))
		kind.append(k)
	base.resize(40)
	rim.resize(40)
	kind.resize(40)
	return FxLib.shader("res://shaders/vehicle_light.gdshader", {"base": base, "rim": rim, "kind": kind})


## Swap a model's imported materials for the game's, painting the body in `color` and the
## livery's `accent` parts in a colour that contrasts with it.
static func apply(root: Node, color: Color) -> void:
	# Bikes and quads wear moulded plastic; only sheet metal is painted and rusts.
	var moulded := root.find_child("rider_torso", true, false) != null
	var whole: ShaderMaterial = null
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var src := mesh.surface_get_material(s)
			if src == null:
				continue
			var role_name := src.resource_name.get_slice(".", 0)
			var mat: Material
			if role_name == "merged":
				if whole == null:
					whole = light(color, moulded)
					root.set_meta("light", whole)
				mat = whole
			else:
				mat = _for_role(role_name, color, moulded)
			if mat:
				(mi as MeshInstance3D).set_surface_override_material(s, mat)
