// A sea of cloud in the valleys, seen from the mountain above it. A flat sheet that follows the
// camera; its pattern stays put in the world and drifts slowly. Where the ground comes close
// under or through it the cloud thins out, so slopes sink into it without a hard edge.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 lit : source_color = vec3(1.0, 0.72, 0.52);
uniform vec3 shade : source_color = vec3(0.42, 0.36, 0.52);
uniform vec3 horizon : source_color = vec3(1.0, 0.62, 0.38);
uniform vec2 to_sun = vec2(0.7, 0.7);
uniform float cover = 0.5;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float heap(vec2 p) {
	vec2 drift = vec2(TIME * 1.6, TIME * 0.7);
	return texture(noise, (p + drift) / 1900.0).r * 0.62 + texture(noise, (p - drift * 0.6) / 700.0).r * 0.28 + texture(noise, (p + drift * 1.7) / 260.0).r * 0.10;
}

void fragment() {
	float h = heap(world.xz);
	float toward = heap(world.xz + to_sun * 60.0);
	float light = smoothstep(0.0, 1.0, clamp(0.55 + (h - toward) * 3.2 + (h - 0.5) * 0.9, 0.0, 1.0));
	float dist = length(world - CAMERA_POSITION_WORLD);
	vec3 col = mix(shade, lit, light);
	// Toward the sun the tops glow, and far off it all melts into the haze.
	vec3 look = normalize(world - CAMERA_POSITION_WORLD);
	col += lit * pow(max(dot(normalize(look.xz + vec2(0.0001)), to_sun), 0.0), 8.0) * 0.2;
	col = mix(col, horizon, smoothstep(1200.0, 4800.0, dist) * 0.85);
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float gap = (-v.z / v.w) - (-VERTEX.z);
	float soft = smoothstep(0.0, 70.0 + dist * 0.03, gap);
	float body = smoothstep(cover - 0.16, cover + 0.10, h);
	ALBEDO = col;
	ALPHA = clamp(mix(0.72, 1.0, body) * soft, 0.0, 1.0) * (1.0 - smoothstep(4200.0, 5400.0, dist));
}
