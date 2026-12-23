class_name FxLib
extends RefCounted

## Shared particle building blocks: a soft puff texture and billboard materials, so dust,
## smoke, fire and spray all come from the same few resources.

static var _puff: Texture2D
static var _noise: NoiseTexture2D
static var _materials := {}


static func puff_texture() -> Texture2D:
	if _puff:
		return _puff
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	_puff = t
	return t


## Seamless cloudy noise, shared by every shader that needs ragged edges.
static func noise() -> NoiseTexture2D:
	if _noise:
		return _noise
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.018
	n.fractal_octaves = 5
	n.fractal_gain = 0.55
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.noise = n
	return _noise


## Tell the dust where the sun is and how bright the day is (see puff.gdshader).
static func set_sun(sun: DirectionalLight3D, sky_light: Color) -> void:
	var c := sun.light_color.srgb_to_linear() * sun.light_energy
	for kind in ["dust", "splash"]:
		var m := billboard(kind) as ShaderMaterial
		m.set_shader_parameter("to_sun", sun.basis.z)
		m.set_shader_parameter("sun_light", Vector3(c.r, c.g, c.b))
		m.set_shader_parameter("sky_light", Vector3(sky_light.r, sky_light.g, sky_light.b))


## A material on one of the noise-driven effect shaders, with its parameters set.
static func shader(path: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("noise", noise())
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## Billboard quad material: "dust" (lit, torn puffs), "splash" (small clods and drops, seen up
## close too), "fire" (additive, HDR), "spark" and "flake" (plain soft dots).
static func billboard(kind: String) -> Material:
	if _materials.has(kind):
		return _materials[kind]
	match kind:
		"dust":
			_materials[kind] = shader("res://shaders/puff.gdshader")
			return _materials[kind]
		"splash":
			_materials[kind] = shader("res://shaders/puff.gdshader", {"near_fade": 2.0, "soft": 0.15, "ragged": 1.5, "through": 0.2, "dense": 2.0})
			return _materials[kind]
		"fire":
			_materials[kind] = shader("res://shaders/flame_puff.gdshader")
			return _materials[kind]
	var m := StandardMaterial3D.new()
	m.albedo_texture = puff_texture()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.disable_receive_shadows = true
	match kind:
		"spark":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(6.0, 3.5, 1.2)
		"flake":
			m.albedo_color = Color(1.4, 1.45, 1.5)
	_materials[kind] = m
	return m


static func quad(size: float, kind: String) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = billboard(kind)
	return q


static func ramp(colors: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func grow_curve(start: float, end: float) -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, start))
	c.add_point(Vector2(1.0, end))
	var t := CurveTexture.new()
	t.curve = c
	return t
