shader_type sky;
// Hot, dusty desert sky: bleached blue overhead, a thick ochre haze band on the horizon,
// a hard sun with a wide glare, and thin high streaks of cloud.

uniform vec3 zenith : source_color = vec3(0.30, 0.48, 0.70);
uniform vec3 horizon : source_color = vec3(0.92, 0.72, 0.52);
uniform vec3 haze : source_color = vec3(0.85, 0.58, 0.38);
uniform vec3 ground_col : source_color = vec3(0.42, 0.3, 0.22);
uniform float sun_size = 0.9995;
uniform float sun_glare = 8.0;
uniform float cumulus = 0.45;   // heaped clouds, lit by the sun: 0 none, 1 building into storms
uniform vec3 cloud_shade : source_color = vec3(0.52, 0.48, 0.55);
uniform float overcast = 0.0;   // 0 thin high streaks, 1 a low grey deck that hides the sun

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.1 + vec2(3.1, 1.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col;
	if (h >= 0.0) {
		float t = pow(1.0 - h, 4.0);
		col = mix(zenith, horizon, t);
		col = mix(col, haze, pow(1.0 - h, 18.0) * 0.8);
		// High streaky cirrus.
		vec2 uv = d.xz / (h + 0.12) * 0.6;
		float c = fbm(uv * vec2(1.0, 3.5) + vec2(TIME * 0.003, 0.0));
		c = smoothstep(0.55, 0.85, c) * smoothstep(0.0, 0.25, h);
		col = mix(col, vec3(1.0, 0.95, 0.9), c * 0.45 * (1.0 - overcast));
		if (cumulus > 0.0 && overcast < 0.9 && h > 0.015) {
			vec2 cuv = d.xz / (h + 0.16) * 0.95 + vec2(TIME * 0.002, 3.0);
			vec2 toward = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001)) * 0.09;
			float here = fbm(cuv);
			float cover = 0.70 - 0.24 * cumulus;
			float thick = smoothstep(cover, cover + 0.2, here);
			float lit = clamp(0.55 + (here - fbm(cuv + toward)) * 4.5, 0.0, 1.0);
			vec3 cloud = mix(cloud_shade, mix(vec3(1.0), LIGHT0_COLOR, 0.45) * 1.15, lit);
			// Silver edges where the sun is behind.
			cloud += LIGHT0_COLOR * pow(max(dot(d, LIGHT0_DIRECTION), 0.0), 12.0) * (1.0 - thick) * 0.6;
			cloud = mix(cloud, horizon, pow(1.0 - h, 7.0) * 0.75);
			col = mix(col, cloud, thick * smoothstep(0.015, 0.12, h) * 0.92 * (1.0 - overcast));
		}
		if (overcast > 0.0) {
			float deck = fbm(d.xz / (h + 0.25) * 1.3 + vec2(TIME * 0.006, 0.0));
			vec3 grey = mix(horizon * 0.72, horizon * 1.08, smoothstep(0.3, 0.75, deck));
			col = mix(col, grey, overcast * (0.55 + 0.45 * smoothstep(0.25, 0.6, deck)));
		}
	} else {
		col = mix(haze, ground_col, smoothstep(0.0, 0.2, -h));
	}
	float sd = dot(d, LIGHT0_DIRECTION);
	if (LIGHT0_ENABLED) {
		col += LIGHT0_COLOR * pow(max(sd, 0.0), sun_glare) * 0.35;
		col += LIGHT0_COLOR * pow(max(sd, 0.0), 200.0) * 0.8;
		col += LIGHT0_COLOR * smoothstep(sun_size, sun_size + 0.0002, sd) * 12.0 * (1.0 - overcast);
	}
	COLOR = col;
}
