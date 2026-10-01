shader_type spatial;
// Overlay on every vehicle mesh: dust that builds up from the bottom and the wheel arches,
// wet mud splattered on top, and scorching after a wreck. Amounts come per instance from Vehicle.
render_mode blend_mix, depth_draw_never, cull_back;

instance uniform float dirt = 0.0;
instance uniform float mud = 0.0;
instance uniform float charred = 0.0;

uniform vec3 dust_color : source_color = vec3(0.58, 0.47, 0.35);
uniform vec3 mud_color : source_color = vec3(0.17, 0.12, 0.08);

varying vec3 local_pos;
varying vec3 local_nrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
				   mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
				   mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
}

void fragment() {
	float n = fbm(local_pos * 2.7);
	float fine = noise(local_pos * 23.0);
	// Low on the body and facing down/sideways collects first; tops stay cleaner.
	float height = clamp(1.25 - local_pos.y * 0.75, 0.0, 1.0);
	float exposure = height * 0.75 + (1.0 - abs(local_nrm.y)) * 0.25 + 0.15;
	float dust_mask = smoothstep(1.0 - dirt * 1.3, 1.15 - dirt * 1.3, n * exposure + fine * 0.15);
	float splat = smoothstep(0.62, 0.7, noise(local_pos * 5.5 + 3.1) * height + mud * 0.55);
	float mud_mask = splat * smoothstep(0.0, 0.3, mud);
	float soot = smoothstep(0.35, 0.65, n + charred * 0.6 - 0.45) * charred;

	vec3 col = dust_color * (0.8 + 0.3 * fine);
	float a = dust_mask * 0.92;
	col = mix(col, mud_color, mud_mask);
	a = max(a, mud_mask);
	col = mix(col, vec3(0.03, 0.025, 0.02), soot);
	a = max(a, soot * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.35, mud_mask);
	SPECULAR = mix(0.2, 0.6, mud_mask);
	ALPHA = a;
}
