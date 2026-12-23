// Tyre tracks pressed into the ground: each instance is one stretch of one wheel's track (see
// tyre_marks.gd). INSTANCE_CUSTOM: x when it was laid, y how deep, z how wet, w snow.
shader_type spatial;
// Multiplied into the ground, so a track is right in sun, in shade and on every colour of dirt.
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float life = 14.0;
uniform float now = 0.0;

varying vec4 mark;
varying float metres;

void vertex() {
	mark = INSTANCE_CUSTOM;
	metres = (VERTEX.z + 0.5) * length(MODEL_MATRIX[2].xyz);
	// The same place on screen, a touch nearer the eye, so the ground never swallows it.
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * 0.985, 1.0);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float bars = smoothstep(0.35, 0.6, abs(fract(metres * 5.0 + x * 0.8) * 2.0 - 1.0));
	float edge = smoothstep(1.0, 0.75, x);
	float fade = 1.0 - smoothstep(0.35, 1.0, (now - mark.x) / life);
	float far = 1.0 - smoothstep(60.0, 140.0, length(VERTEX));
	vec3 pressed = mix(mix(vec3(0.42, 0.38, 0.36), vec3(0.3, 0.28, 0.27), mark.z), vec3(0.68, 0.73, 0.82), mark.w);
	ALBEDO = mix(vec3(1.0), pressed, edge * mix(bars, 1.0, 0.45) * mark.y * fade * far);
}
