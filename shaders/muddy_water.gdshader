shader_type spatial;
// A brown, silty pool: opaque-ish, reflective at grazing angles, slow ripples.
render_mode blend_mix, depth_draw_always, cull_disabled;

uniform vec3 deep : source_color = vec3(0.16, 0.11, 0.07);
uniform vec3 shallow : source_color = vec3(0.42, 0.31, 0.2);

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz;
	float e = 0.15;
	float t = TIME * 0.4;
	float n0 = noise(p * 0.8 + t) + 0.5 * noise(p * 2.3 - t * 1.3);
	float nx = noise((p + vec2(e, 0)) * 0.8 + t) + 0.5 * noise((p + vec2(e, 0)) * 2.3 - t * 1.3);
	float nz = noise((p + vec2(0, e)) * 0.8 + t) + 0.5 * noise((p + vec2(0, e)) * 2.3 - t * 1.3);
	vec3 n = normalize(vec3((n0 - nx) * 0.6, 1.0, (n0 - nz) * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float edge = 1.0 - smoothstep(0.0, 1.0, length(UV - 0.5) * 2.0);
	ALBEDO = mix(shallow, deep, 0.6 + 0.4 * noise(p * 0.1));
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ALPHA = 0.88 * smoothstep(0.0, 0.25, edge);
}
