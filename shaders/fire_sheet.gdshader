// Simulated fire and smoke on a camera-facing card, played from an 8x8 sheet baked by
// tools/fx/bake_fire.py. The smoke sheet says how much light gets to each bit of smoke from the
// right, from above and from the left, so the track's own sun lights it; the fire sheet is heat.
// The card stands on its node's origin, upright whatever the node does.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D smoke_sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D fire_sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 to_sun = vec3(0.4, 0.5, 0.3);   // world space, set by FxLib.set_sun
uniform vec3 sun_light = vec3(1.0, 0.86, 0.68);
uniform vec3 sky_light = vec3(0.4, 0.38, 0.38);
uniform vec3 soot : source_color = vec3(0.165, 0.172, 0.195);
uniform bool loops = false;
uniform float forward = 0.0;     // metres it stands out toward the eye, clear of what is burning

instance uniform float frame = 0.0;
instance uniform float mirror = 1.0;     // -1 turns the picture round
instance uniform float fade = 1.0;
instance uniform float heat = 1.0;
instance uniform float thick = 1.0;

varying float eye;      // how far off it is, in its own heights

void vertex() {
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 foot = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Seen from above it leans back only part of the way: fire rises.
	vec3 up = normalize(mix((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, vec3(0.0, 1.0, 0.0), 0.35));
	vec3 at = foot + vec3(1.0, 0.0, 0.0) * VERTEX.x * size.x + up * (VERTEX.y + 0.45) * size.y;
	at += normalize(-foot) * forward * size.y;
	eye = length(foot + up * size.y * 0.45) / size.y;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = at;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

vec2 cell(vec2 uv, float f) {
	return (vec2(mod(f, 8.0), floor(f / 8.0)) + clamp(uv, 0.004, 0.996)) / 8.0;
}

void fragment() {
	vec2 uv = vec2(mirror > 0.0 ? UV.x : 1.0 - UV.x, UV.y);
	float f = loops ? mod(frame, 64.0) : clamp(frame, 0.0, 63.0);
	float f0 = floor(f);
	float f1 = loops ? mod(f0 + 1.0, 64.0) : min(f0 + 1.0, 63.0);
	float k = f - f0;
	vec4 s = mix(texture(smoke_sheet, cell(uv, f0)), texture(smoke_sheet, cell(uv, f1)), k);
	float h = mix(texture(fire_sheet, cell(uv, f0)).r, texture(fire_sheet, cell(uv, f1)).r, k);

	vec3 sun = normalize((VIEW_MATRIX * vec4(to_sun, 0.0)).xyz);
	float right = mirror > 0.0 ? s.r : s.b;
	float left = mirror > 0.0 ? s.b : s.r;
	float from_side = sun.x > 0.0 ? right : left;
	float lit = from_side * abs(sun.x) + s.g * max(sun.y, 0.0) + (right + left + s.g) / 3.0 * max(sun.z, 0.0) * 0.9
		+ pow(max(-sun.z, 0.0), 2.0) * (1.0 - s.a) * 0.8;
	float a = 1.0 - pow(1.0 - clamp(s.a, 0.0, 0.995), thick);
	vec3 smoke = soot * (sun_light * lit * 1.25 + sky_light * (0.35 + 0.75 * s.g));

	// What a flame's heat looks like: dull red, orange, then yellow and white where it is thick.
	float t = h * heat;
	vec3 fire = vec3(1.5, 0.2, 0.015) * smoothstep(0.02, 0.4, t)
		+ vec3(1.5, 0.72, 0.07) * smoothstep(0.28, 0.75, t)
		+ vec3(1.6, 1.5, 0.75) * smoothstep(0.7, 1.15, t);
	// Flames light the smoke round them from inside.
	smoke += vec3(0.5, 0.13, 0.02) * smoothstep(0.0, 0.25, t);

	float depth = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;   // depth runs from -1 there
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	float show = fade * clamp(gap / 0.8, 0.0, 1.0) * smoothstep(0.42, 0.95, eye);
	ALBEDO = (smoke * a + fire) * show;
	ALPHA = a * show;
}
