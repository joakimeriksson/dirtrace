// The hot gas in the mouth of a pipe, a camera-facing card: what you see of the flame when you
// look straight up the pipe from behind.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float power = 0.0;
instance uniform vec3 wind = vec3(0.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float flick = 0.85 + 0.15 * sin(TIME * 67.0);
	vec3 col = mix(vec3(1.8, 1.4, 0.9), vec3(1.5, 0.42, 0.08), smoothstep(0.0, 0.45, r));
	ALBEDO = col * 1.3;
	ALPHA = pow(clamp(1.0 - r, 0.0, 1.0), 2.6) * power * flick;
}
