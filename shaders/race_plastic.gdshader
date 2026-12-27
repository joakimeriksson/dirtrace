// Moulded race plastic (bike bodywork, helmets, boots): semi-matt, hazed by fine scratches, scuffed
// pale where stones and boots have hit it, dirt ground into the scuffs.
shader_type spatial;

uniform vec3 color : source_color = vec3(0.7, 0.1, 0.08);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float gloss = 0.45;
uniform float wear = 0.5;

varying vec3 op;
varying vec3 on;

void vertex() {
	op = VERTEX;
	on = NORMAL;
}

float tri(vec3 p, vec3 w) {
	return texture(noise, p.zy).r * w.x + texture(noise, p.xz).r * w.y + texture(noise, p.xy).r * w.z;
}

void fragment() {
	vec3 w = abs(on);
	w /= w.x + w.y + w.z;
	float broad = tri(op * 0.9, w);
	float fine = tri(op * 4.0, w);
	// Scratches: noise stretched long one way.
	float lines = tri(op * vec3(9.0, 9.0, 0.9) + 0.17, w);
	float scratch = smoothstep(0.66, 0.74, lines) * smoothstep(0.4, 0.62, broad + wear * 0.15);
	float scuff = smoothstep(0.70 - wear * 0.12, 0.80 - wear * 0.10, fine * 0.55 + broad * 0.45);
	vec3 c = color * mix(0.82, 1.08, fine);
	vec3 pale = mix(color, vec3(dot(color, vec3(0.33)) + 0.35), 0.55);
	c = mix(c, pale, max(scratch * 0.55, scuff * 0.6));
	float shut = 1.0 - COLOR.r;
	float rub = smoothstep(0.5, 0.85, (1.0 - COLOR.g) * 0.75 + (fine - 0.5) * 0.9);
	c = mix(c, pale, rub * wear * 0.8);
	c = mix(c, vec3(0.13, 0.095, 0.07), smoothstep(0.5, 0.95, broad * 0.8 + shut * 0.7) * min(wear + 0.2, 1.0) * 0.7);
	ALBEDO = c;
	AO = mix(1.0, COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = clamp(1.0 - gloss + (fine - 0.5) * 0.35 + scuff * 0.3, 0.2, 1.0);
	SPECULAR = 0.45;
}
