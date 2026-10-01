shader_type spatial;
// A ragged cloth banner flapping in the hot wind, faded and torn along the bottom edge.
render_mode cull_disabled, depth_draw_opaque;

uniform vec3 base : source_color = vec3(0.75, 0.2, 0.08);
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	float w = UV.x;
	float t = TIME * 2.3 + seed * 3.1;
	float sway = sin(t + UV.x * 5.0) * 0.18 + sin(t * 1.7 + UV.x * 11.0) * 0.06;
	VERTEX.z += sway * (0.3 + UV.y * 0.7);
}

void fragment() {
	float rag = hash(vec2(floor(UV.x * 40.0), seed));
	if (UV.y > 0.86 + rag * 0.14) {
		discard;
	}
	float stripe = step(0.5, fract(UV.x * 3.0 + seed * 0.37));
	vec3 c = mix(base, base * 0.55 + vec3(0.08), stripe * 0.6);
	float grime = hash(floor(UV * vec2(60.0, 24.0)));
	c *= 0.75 + 0.25 * grime;
	c = mix(c, vec3(0.6, 0.48, 0.36), UV.y * 0.35);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	BACKLIGHT = c * 0.4;
}
