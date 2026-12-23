// Hot air behind the exhaust: bends what is seen through it. A camera-facing card.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
instance uniform float strength = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float mask = smoothstep(1.0, 0.2, length(UV * 2.0 - 1.0));
	vec2 w = vec2(texture(noise, UV * 0.8 + vec2(0.0, TIME * 1.7)).r, texture(noise, UV * 0.8 + vec2(0.37, TIME * 2.1)).r) - 0.5;
	ALBEDO = texture(screen, SCREEN_UV + w * 0.016 * strength * mask).rgb;
	ALPHA = mask * clamp(strength * 1.5, 0.0, 1.0);
}
