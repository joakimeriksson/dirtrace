shader_type spatial;
// Boulders on a snow track: grey rock (triplanar, world space, so every instance is different)
// with snow lying on whatever faces up, thicker where a slow noise says the drift is deep.
render_mode diffuse_burley;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 5.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec3 bw = pow(abs(wnrm), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 rock = texture(rock_albedo, wpos.zy / scale).rgb * bw.x
		+ texture(rock_albedo, wpos.xz / scale).rgb * bw.y
		+ texture(rock_albedo, wpos.xy / scale).rgb * bw.z;
	vec3 nx = texture(rock_normal, wpos.zy / scale).xyz * 2.0 - 1.0;
	vec3 ny = texture(rock_normal, wpos.xz / scale).xyz * 2.0 - 1.0;
	vec3 nz = texture(rock_normal, wpos.xy / scale).xyz * 2.0 - 1.0;
	vec3 n = normalize(wnrm + (vec3(0.0, nx.y, nx.x) * sign(wnrm.x) * bw.x
		+ vec3(ny.x, 0.0, ny.y) * sign(wnrm.y) * bw.y
		+ vec3(nz.x, nz.y, 0.0) * sign(wnrm.z) * bw.z) * 0.9);
	float drift = vnoise(wpos.xz / 3.0) * 0.5 + vnoise(wpos.xz * 1.7) * 0.15;
	float snow = smoothstep(0.35, 0.6, n.y + drift * 0.45 - 0.2);
	vec3 s = texture(snow_albedo, wpos.xz / 3.0).rgb;
	ALBEDO = mix(rock * vec3(0.8, 0.82, 0.86), s, snow);
	ROUGHNESS = mix(0.85, 0.7, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(n, wnrm, snow * 0.7), 0.0)).xyz);
}
