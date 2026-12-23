// A tongue of fire on a camera-facing card: white-hot where it is thick, orange, then dark red
// at the torn edge. Added to the picture; COLOR (the particle's ramp) tints and fades it.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float energy = 1.6;

varying float age;
varying float seed;

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
	seed = fract(a * 3.77 + float(INSTANCE_ID) * 0.618);
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(vec4(cos(a) * size, sin(a) * size, 0.0, 0.0), vec4(-sin(a) * size, cos(a) * size, 0.0, 0.0), vec4(0.0, 0.0, size, 0.0), vec4(centre, 1.0));
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float n = texture(noise, c * 0.3 + vec2(seed * 5.1, seed * 2.7 + TIME * 0.35)).r;
	float body = 1.0 - r + (n - 0.5) * 1.3;
	float hot = smoothstep(0.12 + age * 0.55, 0.95 + age * 0.2, body) * smoothstep(1.0, 0.8, r);
	vec3 fire = mix(vec3(0.7, 0.07, 0.01), vec3(1.3, 0.42, 0.07), smoothstep(0.05, 0.4, hot));
	fire = mix(fire, vec3(1.7, 1.25, 0.6), smoothstep(0.45, 0.95, hot));
	ALBEDO = fire * COLOR.rgb * energy;
	ALPHA = COLOR.a * smoothstep(0.0, 0.25, hot);
}
