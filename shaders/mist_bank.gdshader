// A bank of mist over a swamp: an upright card that turns to the camera, soft all round, and
// thins out where you drive into it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.74, 0.74, 0.68);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying vec3 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	vec3 side = normalize(vec3(to.z, 0.0, -to.x));
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 w = at + side * VERTEX.x * s + vec3(0.0, VERTEX.y * s, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec2 u = UV - 0.5;
	float body = smoothstep(0.5, 0.08, length(u * vec2(1.0, 1.05)));
	vec2 q = UV * vec2(5.0, 1.6) + at.xz * 0.37;
	float n = noise(q + vec2(TIME * 0.06, 0.0)) * 0.6 + noise(q * 2.3 - vec2(TIME * 0.09, 0.0)) * 0.4;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float behind = -v.z / v.w + VERTEX.z;
	float d = -VERTEX.z;
	ALBEDO = tint;
	ALPHA = body * smoothstep(0.25, 0.75, n) * 0.6 * clamp(behind / 5.0, 0.0, 1.0) * smoothstep(5.0, 28.0, d) * (1.0 - smoothstep(320.0, 480.0, d));
}
