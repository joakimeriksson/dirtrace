// The boost flame out of an exhaust, on a cone with its mouth at v = 1. Drawn like a volume:
// brightest where the eye looks through most of it, so there is no hard edge. Blue at the pipe,
// then white and orange, with shock diamonds in the core and a tail that tears into tongues.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear, repeat_enable;
instance uniform float power = 0.0;

varying float along;

void vertex() {
	along = 1.0 - UV.y;
	VERTEX.xz *= mix(0.6, 1.0, smoothstep(0.0, 0.2, along)) * (1.0 + 0.10 * sin(TIME * 53.0 + along * 9.0) * along);
	VERTEX.y *= 0.55 + 0.45 * power + 0.08 * sin(TIME * 71.0);
}

void fragment() {
	float turb = texture(noise, vec2(UV.x, along * 0.35 - TIME * 2.4)).r * 0.6 + texture(noise, vec2(UV.x * 2.0, along * 0.8 - TIME * 3.7)).r * 0.4;
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float best = max(length(cross(axis, VIEW)), 0.15);
	float facing = clamp(abs(dot(normalize(NORMAL), VIEW)) / best, 0.0, 1.0);
	float core = pow(facing, 5.0) * (1.0 - smoothstep(0.1, 0.8, along));
	vec3 col = mix(vec3(0.25, 0.5, 1.6), vec3(1.7, 1.0, 0.45), smoothstep(0.02, 0.22, along));
	col = mix(col, vec3(1.5, 0.32, 0.04), smoothstep(0.3, 0.9, along));
	col += vec3(1.3, 1.1, 0.8) * core * (0.7 + 2.0 * pow(0.5 + 0.5 * sin(along * 30.0 - TIME * 4.0), 4.0));
	float torn = smoothstep(along - 0.2, along + 0.35, turb + 0.2);
	ALBEDO = col * 1.8;
	ALPHA = clamp(pow(1.0 - along, 1.1) * torn * pow(facing, 1.5) * power * 1.2, 0.0, 1.0);
}
