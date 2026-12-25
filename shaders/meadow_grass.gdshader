// Meadow grass and flowers, stood on the ground here in the vertex shader: every blade reads the
// height map under its root, and the growth map says whether it is there at all, how tall, and
// whether it is grass or heather. Tiles of blades simply follow the camera (scripts/meadow.gd).
//   UV2 the root in the tile, VERTEX the blade around its root, UV (across, up the blade),
//   COLOR (which growth it needs, height, hue, phase); UV.x >= 2 is a flower's head.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D height_fine : filter_linear_mipmap, repeat_disable;
uniform sampler2D growth : filter_linear, repeat_disable;
uniform float fine_size = 1536.0;
uniform float near_from = 0.0;    // blades grow in over these metres from the camera (a coarser
uniform float near_full = 0.0;    // set takes over from a finer one)
uniform float far_from = 28.0;    // and shrink away over these
uniform float far_gone = 34.0;
uniform float snowline = 100000.0;
uniform bool pushed = false;
uniform vec4 pushers[8];          // vehicles: x, y, z, radius

varying vec3 tint;
varying float up_blade;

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

float ground(vec2 p) {
	return textureLod(height_fine, (p + vec2(fine_size * 0.5)) / fine_size, 0.0).r;
}

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz + UV2;
	vec3 g = textureLod(growth, (root + vec2(fine_size * 0.5)) / fine_size, 0.0).rgb;
	float d = distance(root, CAMERA_POSITION_WORLD.xz);
	float lush = max(g.r, g.b * 0.8);
	float here = step(COLOR.r, lush * 1.15 - 0.06);
	here *= (1.0 - smoothstep(far_from, far_gone, d)) * (near_full > 0.0 ? smoothstep(near_from, near_full, d) : 1.0);
	if (pushed) {
		here *= smoothstep(1.0, 3.2, d);   // none right across the lens
	}
	bool flower = UV.x > 1.5;
	if (flower) {
		// Flowers come in drifts.
		here *= step(0.52, vnoise(root / 11.0) * 0.65 + vnoise(root / 3.1) * 0.35) * step(g.b, 0.3);
	}
	if (here <= 0.001) {
		VERTEX = vec3(0.0, -1e5, 0.0);
	} else {
		float y = ground(root);
		float moor = step(g.r, g.b);
		float rank = vnoise(root / 16.0 + 7.0);   // knee-deep here, cropped there
		float tall = here * mix(0.45, 1.2, lush) * mix(0.55, 1.25, rank) * mix(1.0, 0.55, moor) * (1.0 - 0.6 * smoothstep(snowline - 60.0, snowline, y));
		vec3 v = VERTEX * vec3(1.0, tall, 1.0);
		float bend = UV.y * UV.y;
		// Gusts run across the meadow in waves; every blade also shivers on its own.
		vec2 wind = normalize(vec2(0.86, 0.5));
		float wave = vnoise(root / 13.0 - wind * TIME * 0.62) * 0.75 + vnoise(root / 4.0 - wind * TIME * 0.9) * 0.25;
		float lean = (0.10 + 0.62 * smoothstep(0.3, 0.8, wave)) * bend + 0.05 * sin(TIME * 5.0 + COLOR.a * 40.0) * bend;
		v.xz += wind * lean * tall * 0.75;
		v.y -= lean * lean * tall * 0.25;
		if (pushed) {
			for (int i = 0; i < 8; i++) {
				vec2 away = root - pushers[i].xz;
				float r = length(away);
				float f = (1.0 - smoothstep(pushers[i].w * 0.55, pushers[i].w, r)) * step(abs(y - pushers[i].y), 2.6);
				v.y *= 1.0 - 0.85 * f;
				v.xz += away / max(r, 0.05) * f * 0.5 * UV.y;
			}
		}
		VERTEX = vec3(UV2.x + v.x, y - MODEL_MATRIX[3].y + v.y - 0.03, UV2.y + v.z);
		float dry = vnoise(root / 19.0 + 4.0) * 0.6 + vnoise(root / 63.0) * 0.4;   // as the turf below
		vec3 fresh = mix(vec3(0.085, 0.165, 0.028), vec3(0.15, 0.235, 0.045), COLOR.b);
		vec3 straw = mix(vec3(0.20, 0.215, 0.055), vec3(0.36, 0.31, 0.12), COLOR.b);
		tint = mix(fresh, straw, clamp(smoothstep(0.42, 0.82, dry) * 0.75 + step(0.9, COLOR.b) * 0.5, 0.0, 1.0));
		tint = mix(tint, mix(vec3(0.075, 0.07, 0.03), vec3(0.23, 0.085, 0.15), step(0.35, COLOR.b) * smoothstep(0.3, 0.9, UV.y)), moor);
		if (flower) {
			float sort_ = hash12(floor(root / 7.0) + 3.0) * 0.7 + COLOR.b * 0.3;
			tint = sort_ < 0.3 ? vec3(0.80, 0.78, 0.68) : sort_ < 0.55 ? vec3(0.86, 0.56, 0.05) : sort_ < 0.8 ? vec3(0.34, 0.16, 0.62) : vec3(0.72, 0.14, 0.34);
		}
		tint *= 0.85 + 0.35 * smoothstep(0.35, 0.8, wave);   // bent blades catch the light
	}
	up_blade = UV.x > 1.5 ? 1.0 : UV.y;
	vec2 e = vec2(1.5, 0.0);
	vec3 n = normalize(vec3(ground(root - e) - ground(root + e), 3.0, ground(root - e.yx) - ground(root + e.yx)));
	NORMAL = normalize(n + NORMAL * 0.35);
}

void fragment() {
	// Dark down among the roots.
	ALBEDO = tint * mix(0.5, 1.25, up_blade);
	BACKLIGHT = tint * 0.9 * up_blade;
	ROUGHNESS = 0.9;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	AO = mix(0.45, 1.0, up_blade);
}
