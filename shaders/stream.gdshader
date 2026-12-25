// A mountain stream: clear over the stones where it's slow, broken white where it falls. UV.x
// runs across, UV.y is metres downstream, COLOR.r how steep it is there.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying float steep;

void vertex() {
	steep = COLOR.r;
}

void fragment() {
	float edge = min(UV.x, 1.0 - UV.x) * 2.0;
	float speed = mix(1.6, 6.5, steep);
	vec2 p = vec2(UV.x * 5.0, UV.y);
	vec2 a = vec2(p.x * 0.10, p.y * 0.055 - TIME * speed * 0.055);
	vec2 b = vec2(p.x * 0.23 + 0.4, p.y * 0.09 - TIME * speed * 0.075);
	float n0 = texture(noise, a).r;
	float n1 = texture(noise, b).r;
	float e = 0.012;
	vec2 slope = vec2(texture(noise, a + vec2(e, 0.0)).r - n0 + texture(noise, b + vec2(e, 0.0)).r - n1, texture(noise, a + vec2(0.0, e)).r - n0 + texture(noise, b + vec2(0.0, e)).r - n1);
	NORMAL = normalize(NORMAL + (TANGENT * slope.x + BINORMAL * slope.y) * mix(2.2, 4.0, steep));
	float ripple = n0 * 0.6 + n1 * 0.55;
	float foam = smoothstep(0.62 - 0.42 * steep, 0.80 - 0.34 * steep, ripple + (1.0 - smoothstep(0.0, 0.3, edge)) * 0.2);
	vec3 deep = mix(vec3(0.05, 0.13, 0.13), vec3(0.10, 0.20, 0.19), ripple);
	ALBEDO = mix(deep, vec3(0.82, 0.87, 0.90), foam);
	ROUGHNESS = mix(0.06, 0.8, foam);
	SPECULAR = 0.6;
	ALPHA = mix(0.80, 0.97, max(foam, steep * 0.7)) * smoothstep(0.0, 0.16, edge);
}
