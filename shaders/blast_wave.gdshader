// The pressure wave of an explosion: a ring that bends what is seen through it.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
instance uniform float life = 0.0;    // 0..1

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(vec4(size, 0.0, 0.0, 0.0), vec4(0.0, size, 0.0, 0.0), vec4(0.0, 0.0, size, 0.0), vec4(centre, 1.0));
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float edge = mix(0.12, 0.94, 1.0 - pow(1.0 - life, 2.2));
	float ring = exp(-pow((r - edge) / 0.055, 2.0)) * (1.0 - life);
	vec2 off = c / max(r, 0.001) * vec2(1.0, -1.0) * ring * 0.045;
	ALBEDO = texture(screen, SCREEN_UV - off).rgb * (1.0 + ring * 0.22);
	ALPHA = smoothstep(0.02, 0.15, ring);
}
