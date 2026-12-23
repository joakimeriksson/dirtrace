// The boost flame out of an exhaust: an open tube whose foot sits just inside the pipe. Drawn
// like a volume: brightest where the eye looks through most of it, so there is no hard edge.
// Blue at the pipe, then white and orange, and a tail that tears into tongues in the wind.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D noise : filter_linear, repeat_enable;
instance uniform float power = 0.0;
instance uniform float reach = 1.0;
instance uniform vec3 wind = vec3(0.0);   // world space, metres at the tip

varying float along;

void vertex() {
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 foot = MODEL_MATRIX[3].xyz - axis * reach * 0.5;
	vec3 rel = VERTEX - foot;
	along = clamp(dot(rel, axis) / reach, 0.0, 1.0);
	vec3 side = rel - axis * along * reach;
	// It swells once it's out of the pipe, then thins; the length flickers from the foot up.
	side *= mix(1.0, 1.75, smoothstep(0.02, 0.3, along)) * (1.0 + 0.16 * sin(TIME * 53.0 + along * 9.0) * along);
	float len = reach * (0.35 + 0.65 * power) * (0.92 + 0.08 * sin(TIME * 71.0) + 0.07 * sin(TIME * 43.0));
	VERTEX = foot + axis * along * len + side + wind * along * along;
	VERTEX += (vec3(sin(TIME * 31.0), sin(TIME * 27.0 + 1.0), cos(TIME * 37.0)) * 0.05) * along * along;
}

void fragment() {
	float turb = texture(noise, vec2(UV.x, along * 0.35 - TIME * 2.4)).r * 0.6 + texture(noise, vec2(UV.x * 2.0, along * 0.8 - TIME * 3.7)).r * 0.4;
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float best = max(length(cross(axis, VIEW)), 0.35);
	float facing = clamp(abs(dot(normalize(NORMAL), VIEW)) / best, 0.0, 1.0);
	float core = pow(facing, 4.0) * (1.0 - smoothstep(0.05, 0.55, along));
	vec3 col = mix(vec3(0.25, 0.5, 1.6), vec3(1.7, 0.95, 0.4), smoothstep(0.03, 0.2, along));
	col = mix(col, vec3(1.5, 0.3, 0.04), smoothstep(0.25, 0.8, along));
	col += vec3(1.2, 0.95, 0.6) * core;
	float torn = smoothstep(along - 0.25, along + 0.3, turb + 0.15);
	ALBEDO = col * 1.5;
	ALPHA = clamp(pow(1.0 - along, 1.2) * smoothstep(0.0, 0.09, along) * torn * pow(facing, 1.6) * power * 0.85, 0.0, 1.0);
}
