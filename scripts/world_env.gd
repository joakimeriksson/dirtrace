class_name WorldEnv
extends RefCounted

## The look of a track: sky, sun and haze. The defaults are Rustback Ridge's (dusty sky, low
## warm sun with long shadows, ochre haze); a track's `env` (from its JSON) overrides them.

static func _color(look: Dictionary, key: String, fallback: Color) -> Color:
	if look.has(key):
		var c: Array = look[key]
		return Color(c[0], c[1], c[2])
	return fallback


static func build(parent: Node, look: Dictionary = {}) -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/desert_sky.gdshader")
	sky.sky_material = sky_mat
	for key in ["zenith", "horizon", "haze"]:
		if look.has(key):
			sky_mat.set_shader_parameter(key, _color(look, key, Color.WHITE))
	sky_mat.set_shader_parameter("cumulus", float(look.get("cumulus", 0.45)))
	if look.has("cloud_shade"):
		sky_mat.set_shader_parameter("cloud_shade", _color(look, "cloud_shade", Color.WHITE))
	sky_mat.set_shader_parameter("overcast", float(look.get("clouds", 0.0)))
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(look.get("ambient", 0.9))
	# Light in the shadows. A deep blue or purple sky overhead gives almost none (its colour,
	# in linear light, is a few percent), so shadowed ground came out black; real shadows on
	# a desert are lit by the glowing haze and the sunlit ground all around. Half the ambient
	# comes from a warm bounce colour instead of the sky.
	env.ambient_light_color = _color(look, "bounce_color", Color(0.78, 0.6, 0.48))
	env.ambient_light_sky_contribution = float(look.get("sky_ambient", 0.45))
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(look.get("exposure", 1.0))
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = _color(look, "fog_color", Color(0.78, 0.68, 0.6))
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.35
	env.fog_density = float(look.get("fog_density", 0.00045))
	env.fog_aerial_perspective = 0.7
	env.fog_sky_affect = 0.25
	env.fog_height = 30.0
	env.fog_height_density = 0.004
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = float(look.get("saturation", 1.06))
	# Split toning: cool the shadows, warm the lights, so a track that is all one earth colour
	# still has two sides to its picture.
	var tone := Gradient.new()
	tone.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	tone.colors = PackedColorArray([Color(0.0, 0.006, 0.02), _color(look, "tone_shadow", Color(0.275, 0.3, 0.335)), Color(0.71, 0.7, 0.685), Color(1.0, 0.985, 0.95)])
	var lut := GradientTexture1D.new()
	lut.gradient = tone
	env.adjustment_color_correction = lut
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = _color(look, "sun_color", Color(1.0, 0.86, 0.68))
	sun.light_energy = float(look.get("sun_energy", 2.4))
	sun.rotation_degrees = Vector3(-float(look.get("sun_elevation", 24.0)), float(look.get("sun_azimuth", -125.0)), 0.0)
	apply_shadows(sun, Settings.get_value("video/shadows"))
	parent.add_child(sun)
	var sky_light := env.ambient_light_color.srgb_to_linear().lerp(_color(look, "horizon", Color(0.92, 0.72, 0.52)).srgb_to_linear(), 0.4)
	FxLib.set_sun(sun, sky_light * env.ambient_light_energy * 0.7)
	# Fill: soft light from the sky on the side away from the sun, no shadows, so things in
	# shadow keep their shape instead of going flat.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.light_color = _color(look, "fill_color", Color(0.7, 0.72, 0.85))
	fill.light_energy = float(look.get("fill", 0.3))
	fill.shadow_enabled = false
	fill.light_specular = 0.2
	fill.rotation_degrees = Vector3(-50.0, float(look.get("sun_azimuth", -125.0)) + 180.0, 0.0)
	parent.add_child(fill)


## Sun shadows by the quality setting: 0 off, 1 low (two cascades to 200 m), 2 high (four
## cascades to 450 m). Shadows are the second-biggest cost in a frame after the terrain.
static func apply_shadows(sun: DirectionalLight3D, level: int) -> void:
	if Lite.on:
		level = mini(level, 1)
	sun.shadow_enabled = level > 0
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04          # tight, or a wheel's shadow starts beside it and it seems to float
	sun.shadow_normal_bias = 0.8
	if level >= 2:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 450.0
		sun.directional_shadow_split_1 = 0.04
		sun.directional_shadow_split_2 = 0.14
		sun.directional_shadow_split_3 = 0.4
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 200.0
		sun.directional_shadow_split_1 = 0.15
