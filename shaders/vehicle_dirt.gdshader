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
	float grain = noise(local_pos * 71.0);
	// Low on the body and facing down or sideways collects first; tops stay cleaner.
	float height = clamp(1.25 - local_pos.y * 0.75, 0.0, 1.0);
	float exposure = height * 0.75 + (1.0 - abs(local_nrm.y)) * 0.25 + 0.15 + (1.0 - COLOR.r) * 0.45;   // it packs into the corners
	float dust_mask = smoothstep(1.12 - dirt * 0.95, 1.5 - dirt * 0.95, n * exposure * 1.25 + fine * 0.22 + grain * 0.12);
	// A film of fine dust over everything, thicker on whatever faces the sky, rubbed thin in places.
	float film = dirt * (0.14 + 0.26 * clamp(local_nrm.y, 0.0, 1.0)) * smoothstep(0.2, 0.7, n + (grain - 0.5) * 0.6);
	// Runs: streaks thrown back along the body from the wheels.
	float streak = noise(vec3(local_pos.x * 14.0, local_pos.y * 26.0, local_pos.z * 1.6));
	streak = smoothstep(0.62, 0.95, streak) * height * smoothstep(0.1, 0.7, dirt);
	// Splats, ragged-edged: caked clods low down, smaller blobs, and a fine spray round them.
	float wet = smoothstep(0.0, 0.3, mud);
	vec3 torn = local_pos + (vec3(fine, grain, noise(local_pos * 29.0 + 4.0)) - 0.5) * 0.07;
	float splat = smoothstep(0.98, 1.1, noise(torn * 7.0 + 3.1) * (0.45 + 0.55 * height) + mud * 0.42);
	splat = max(splat, 0.9 * smoothstep(0.90, 0.98, noise(torn * 21.0 + 8.7) * (0.5 + 0.5 * height) + mud * 0.17));
	splat = max(splat, 0.8 * smoothstep(0.86, 0.95, noise(local_pos * 58.0) * (0.6 + 0.4 * height) + mud * 0.13));
	float mud_mask = splat * wet;
	float soot = smoothstep(0.35, 0.65, n + charred * 0.6 - 0.45) * charred;

	vec3 col = dust_color * (0.72 + 0.35 * fine + 0.12 * grain);
	float a = max(max(dust_mask * 0.66, film), streak * 0.4);
	// Mud dries pale at the edges and stays dark where it's thick.
	col = mix(col, mix(mud_color * 1.7, mud_color, smoothstep(0.3, 1.0, mud_mask * (0.5 + fine))), mud_mask);
	a = max(a, mud_mask * 0.96);
	col = mix(col, vec3(0.03, 0.025, 0.02), soot);
	a = max(a, soot * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(1.0, 0.5, mud_mask * smoothstep(0.4, 0.9, mud));
	SPECULAR = mix(0.1, 0.45, mud_mask);
	ALPHA = a;
}
