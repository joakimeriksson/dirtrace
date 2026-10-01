shader_type spatial;
// Scrapyard paint: a white-painted rusty sheet texture tinted with the team colour, so the rust
// blooms come through the paint. Object-space triplanar (the models have no UVs) so it sticks
// to the body as it moves.

uniform vec3 paint : source_color = vec3(0.6, 0.3, 0.1);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 2.2;
uniform float wear = 0.5;

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy / scale) * w.x + texture(t, p.xz / scale) * w.y + texture(t, p.xy / scale) * w.z;
}

// Blurred (high mip) sample: the rust mask in broad patches rather than speckle.
vec4 tri_soft(sampler2D t, vec3 p, vec3 w) {
	float b = 3.5;
	return texture(t, p.zy / scale, b) * w.x + texture(t, p.xz / scale, b) * w.y + texture(t, p.xy / scale, b) * w.z;
}

void fragment() {
	vec3 w = pow(abs(onrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 tex = tri(albedo_tex, opos, w).rgb;
	float rough = tri(rough_tex, opos, w).g;
	vec3 tn = tri(normal_tex, opos, w).rgb;
	// White paint is grey (red ~ blue); rust is orange (red well above blue).
	vec3 soft = tri_soft(albedo_tex, opos, w).rgb;
	float rusty = (soft.r - soft.b) / max(soft.r, 0.02);
	float fine_rust = (tex.r - tex.b) / max(tex.r, 0.02);
	float painted = 1.0 - smoothstep(0.55 + (1.0 - wear) * 0.2, 0.75 + (1.0 - wear) * 0.15, rusty);
	painted *= 1.0 - smoothstep(0.75, 0.9, fine_rust) * 0.7;   // keep the sharp pits
	float lum = dot(tex, vec3(0.3, 0.55, 0.15));
	vec3 col = mix(tex * vec3(0.9, 0.8, 0.75), paint * (0.55 + 0.6 * lum), painted);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.45, painted * 0.5);
	METALLIC = mix(0.35, 0.15, painted);
	NORMAL_MAP = tn;
	NORMAL_MAP_DEPTH = 0.6;
}
