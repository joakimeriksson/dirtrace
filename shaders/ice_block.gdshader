// Blocks of old ice: deep blue where you look into them, white where they are bruised or have
// caught the snow.
shader_type spatial;
render_mode diffuse_burley;

varying vec3 wp;
varying vec3 wn;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float n = noise(wp * 1.3) * 0.6 + noise(wp * 4.1) * 0.4;
	float vein = smoothstep(0.04, 0.0, abs(noise(wp * vec3(1.1, 0.5, 1.1) + 9.0) - 0.5));
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 ice = mix(vec3(0.46, 0.60, 0.68), vec3(0.13, 0.27, 0.36), face * (0.45 + 0.55 * n));
	ice = mix(ice, vec3(0.62, 0.74, 0.8), vein * 0.6 + smoothstep(0.62, 0.8, n) * 0.5);
	float snow = smoothstep(0.35, 0.7, wn.y + (n - 0.5) * 0.7);
	ALBEDO = mix(ice, vec3(0.8, 0.84, 0.9), snow);
	ROUGHNESS = mix(0.12 + 0.35 * n, 0.9, snow);
	SPECULAR = 0.5;
	EMISSION = ice * 0.10 * (1.0 - snow);
}
