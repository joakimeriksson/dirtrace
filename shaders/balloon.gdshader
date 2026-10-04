shader_type spatial;
// A hot-air balloon envelope: a sphere pulled into a teardrop, in two-colour gores.
render_mode cull_back, diffuse_lambert;

uniform vec3 color_a : source_color = vec3(0.86, 0.35, 0.1);
uniform vec3 color_b : source_color = vec3(0.95, 0.88, 0.7);
uniform float glow = 0.0;   // lit from inside by the burner
varying vec3 lp;

void vertex() {
	// Narrow the lower half toward the mouth.
	float low = clamp(-VERTEX.y / 10.5, 0.0, 1.0);
	VERTEX.xz *= 1.0 - 0.62 * low * low;
	lp = VERTEX;
}

void fragment() {
	float a = atan(lp.z, lp.x);
	float gore = step(0.5, fract(a / 6.2831 * 8.0));
	float band = step(0.82, fract(lp.y / 21.0 + 0.55));
	vec3 c = mix(color_a, color_b, gore);
	c = mix(c, color_b * 0.35, band);
	ALBEDO = c;
	ROUGHNESS = 0.85;
	EMISSION = c * glow * smoothstep(8.0, -10.0, lp.y);
}
