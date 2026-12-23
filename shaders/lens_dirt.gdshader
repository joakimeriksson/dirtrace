// Muck thrown onto the camera's glass: out-of-focus spots that land, run a little and are blown
// off again. Kept to the edges of the picture, clear of the road ahead.
shader_type canvas_item;

uniform vec4 color : source_color = vec4(0.2, 0.15, 0.1, 1.0);
uniform float amount = 0.0;
uniform float aspect = 1.78;

vec3 hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

float layer(vec2 uv, float cells, float period, float salt) {
	float best = 0.0;
	vec2 cell = floor(uv * cells);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			float off = hash(c + salt).x;
			float t = TIME / period + off;
			vec3 h = hash(c + salt + floor(t) * 17.0);
			float life = fract(t);
			vec2 at = (c + 0.2 + 0.6 * h.xy) / cells;
			vec2 mid = at / vec2(aspect, 1.0) - 0.5;
			float edge = smoothstep(0.24, 0.5, length(mid * vec2(1.0, 1.15)));
			if (h.z > amount * edge * 0.42) {
				continue;
			}
			vec2 d = (uv - at) * cells;
			d += (at - vec2(aspect * 0.5, 0.5)) * life * -0.25;      // blown outward as it goes
			float size = 0.05 + 0.26 * h.x * h.x;
			d.y *= 1.0 - 0.25 * life;                                // runs a little
			float ang = atan(d.y, d.x);
			float wob = 1.0 + 0.07 * sin(ang * 2.0 + h.y * 20.0) + 0.03 * sin(ang * 3.0 + h.x * 30.0);
			float spot = 1.0 - smoothstep(size * 0.35, size * 1.1, length(d) * wob);
			best = max(best, spot * smoothstep(0.0, 0.03, life) * (1.0 - smoothstep(0.35, 1.0, life)));
		}
	}
	return best;
}

void fragment() {
	vec2 uv = UV * vec2(aspect, 1.0);
	float a = max(layer(uv, 5.0, 2.6, 3.0) * 0.8, layer(uv, 13.0, 1.8, 41.0) * 0.7);
	COLOR = vec4(color.rgb, a * 0.72);
}
