// A whole vehicle in one material, for browsers: each corner says which of the game's materials it
// is (blue; see VehicleMaterials.ROLES), and the numbers for each come in as lists. Otherwise like
// worn_surface: grime in the corners (red), edges rubbed bright (green). Dust, mud and soot on top.
shader_type spatial;

uniform vec4 base[40];     // colour (linear), glow
uniform vec4 rim[40];      // colour of rubbed edges (linear), their metal
uniform vec4 kind[40];     // metal, rough, edge, grime
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 dust_color : source_color = vec3(0.58, 0.47, 0.35);
uniform float dirt = 0.0;
uniform float mud = 0.0;
uniform float charred = 0.0;

varying flat int role;
varying vec3 op;
varying vec3 on;

void vertex() {
	role = int(COLOR.b * 63.0 + 0.5);
	op = VERTEX;
	on = NORMAL;
}

float tri(vec3 p, vec3 w) {
	return texture(noise, p.zy).r * w.x + texture(noise, p.xz).r * w.y + texture(noise, p.xy).r * w.z;
}

void fragment() {
	vec4 b = base[role];
	vec4 e = rim[role];
	vec4 k = kind[role];
	vec3 w = abs(on);
	w /= w.x + w.y + w.z;
	float broad = tri(op * 0.8, w);
	float fine = tri(op * 4.3 + 0.2, w);
	float shut = 1.0 - COLOR.r;
	vec3 c = b.rgb * mix(0.8, 1.12, fine);
	float rub = smoothstep(0.42, 0.72, (1.0 - COLOR.g) * 0.75 + (fine - 0.5) * 0.9) * k.z;
	c = mix(c, e.rgb * mix(0.85, 1.1, fine), rub);
	float grime = smoothstep(0.28, 0.85, shut * 0.95 + (broad - 0.5) * 0.7 + (fine - 0.5) * 0.35) * k.w;
	c = mix(c, vec3(0.022, 0.013, 0.0075) * mix(0.7, 1.2, fine), grime * 0.85);

	// Low down and in the corners first; a film on whatever faces the sky.
	float low = clamp(1.25 - op.y * 0.75, 0.0, 1.0);
	float dust = smoothstep(1.0 - dirt * 0.9, 1.45 - dirt * 0.9, (broad * 0.7 + fine * 0.5) * (low * 0.75 + shut * 0.45 + 0.3) * 1.1) * 0.6;
	dust = max(dust, dirt * (0.08 + 0.2 * clamp(on.y, 0.0, 1.0)) * smoothstep(0.25, 0.7, broad));
	float wet = smoothstep(0.62, 0.92, (fine * 0.6 + broad * 0.55) * (0.5 + 0.5 * low) + shut * 0.15 + mud * 0.25) * smoothstep(0.0, 0.3, mud);
	float soot = smoothstep(0.35, 0.65, broad + charred * 0.6 - 0.45) * charred * 0.85;
	c = mix(c, dust_color * (0.75 + 0.45 * fine), dust);
	c = mix(c, vec3(0.055, 0.032, 0.018) * (0.7 + 0.6 * fine), wet * 0.9);
	c = mix(c, vec3(0.003), soot);
	float cover = max(max(dust, wet), soot);
	ALBEDO = c;
	EMISSION = b.rgb * b.a * (1.0 - cover);
	METALLIC = mix(k.x, e.a, rub) * (1.0 - grime * 0.85) * (1.0 - cover);
	ROUGHNESS = clamp(mix(k.y + (fine + broad - 1.0) * 0.3, 0.95, max(grime, cover)), 0.08, 1.0);
	SPECULAR = 0.45;
	AO = mix(1.0, COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.3;
}
