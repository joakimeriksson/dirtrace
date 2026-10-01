shader_type spatial;
// Chequered start/finish line, scuffed into the dirt.
render_mode blend_mix, depth_draw_never, cull_disabled;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 cell = floor(UV * vec2(24.0, 2.0));
	float c = mod(cell.x + cell.y, 2.0);
	float wear = hash(floor(UV * vec2(200.0, 16.0)));
	ALBEDO = mix(vec3(0.06, 0.05, 0.04), vec3(0.9, 0.86, 0.78), c);
	ROUGHNESS = 1.0;
	ALPHA = 0.85 * step(0.25, wear);
}
