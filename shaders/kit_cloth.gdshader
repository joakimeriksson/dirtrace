// Race kit: matt woven cloth, faded and stained, with the soft light rim fabric has.
// Object-space, since the models carry no UVs.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 color : source_color = vec3(0.6, 0.1, 0.08);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float grime = 0.5;
uniform vec3 grime_color : source_color = vec3(0.40, 0.31, 0.23);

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
	float broad = tri(op * 1.7, w);
	float fine = tri(op * 7.0 + 0.3, w);
	vec3 c = color * mix(0.8, 1.08, smoothstep(0.3, 0.7, fine));
	c = mix(c, vec3(dot(c, vec3(0.33))), 0.18);
	float stain = smoothstep(0.62 - grime * 0.35, 0.86 - grime * 0.25, broad * 0.65 + fine * 0.35);
	c = mix(c, grime_color * (0.6 + 0.6 * fine), stain * 0.8);
	// The weave, only near enough to see it.
	float near = 1.0 - smoothstep(1.5, 5.0, length(VERTEX));
	vec3 t = op * 900.0;
	float weave = sin(t.x + t.z) * sin(t.y - t.z);
	c *= 1.0 + 0.12 * weave * near;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	c *= mix(0.62, 1.0, smoothstep(0.1, 0.75, COLOR.r));
	ALBEDO = c + c * rim * 0.7;
	AO = mix(1.0, COLOR.r, 0.8);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = 1.0;
	SPECULAR = 0.12;
}
