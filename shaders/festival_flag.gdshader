shader_type spatial;
// A tall feather flag on a pole, flapping harder the further the cloth is from the pole.
// INSTANCE_CUSTOM is (colour, a random number per flag).
render_mode cull_disabled, diffuse_lambert, specular_disabled;

varying vec3 col;
varying float stripe;

void vertex() {
	float ph = INSTANCE_CUSTOM.a * 6.2831;
	float t = TIME * (3.0 + INSTANCE_CUSTOM.a * 2.0) + ph;
	float free = UV.x;
	VERTEX.z += (sin(t + UV.y * 7.0 + UV.x * 3.0) * 0.22 + sin(t * 1.9 + UV.y * 13.0) * 0.07) * free;
	VERTEX.x -= abs(sin(t * 0.7 + UV.y * 4.0)) * 0.08 * free;
	col = pow(INSTANCE_CUSTOM.rgb, vec3(2.2));   // given as an sRGB colour
	stripe = step(0.5, fract(UV.y * 3.0 + INSTANCE_CUSTOM.a * 5.0));
}

void fragment() {
	ALBEDO = mix(col, col * 0.45 + vec3(0.06), stripe * 0.5);
	ROUGHNESS = 0.9;
	BACKLIGHT = col * 0.35;
}
