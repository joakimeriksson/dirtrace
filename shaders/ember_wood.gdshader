// Charred timber with fire eating through it: black wood, and cracks that glow and breathe.
shader_type spatial;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float heat = 1.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 a = at.xy + at.zz * 0.7;
	float grain = texture(noise, a * vec2(0.42, 0.11)).r;
	float crack = 1.0 - smoothstep(0.0, 0.055, abs(texture(noise, a * 0.21 + 0.3).r - 0.5));
	float breathe = 0.55 + 0.9 * texture(noise, a * 0.05 + vec2(TIME * 0.05, -TIME * 0.11)).r;
	ALBEDO = mix(vec3(0.05, 0.036, 0.03), vec3(0.20, 0.13, 0.085), grain);
	ROUGHNESS = 0.95;
	EMISSION = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.55, 0.14), crack) * (crack * crack * 1.5 + 0.035) * breathe * heat;
}
