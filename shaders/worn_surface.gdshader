// Metal, rubber and moulded parts that have been used: finish that varies, grime in the corners,
// edges rubbed bright. The models carry how sheltered (red) and how sharp (green, 0 on an edge)
// each vertex is; see bake_wear in tools/blender/common.py.
shader_type spatial;

uniform vec3 color : source_color = vec3(0.5);
uniform vec3 edge_color : source_color = vec3(0.6);
uniform vec3 grime_color : source_color = vec3(0.16, 0.12, 0.085);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float metal = 0.0;
uniform float edge_metal = 0.0;
uniform float rough = 0.5;
uniform float uneven = 0.3;
uniform float edge = 0.5;
uniform float grime = 0.6;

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
	float broad = tri(op * 0.8, w);
	float fine = tri(op * 4.3 + 0.2, w);
	float shut = 1.0 - COLOR.r;
	vec3 c = color * mix(0.8, 1.12, fine);
	float rub = smoothstep(0.42, 0.72, (1.0 - COLOR.g) * 0.75 + (fine - 0.5) * 0.9) * edge;
	c = mix(c, edge_color * mix(0.85, 1.1, fine), rub);
	float dirt = smoothstep(0.28, 0.85, shut * 0.95 + (broad - 0.5) * 0.7 + (fine - 0.5) * 0.35) * grime;
	c = mix(c, grime_color * mix(0.7, 1.2, fine), dirt * 0.85);
	ALBEDO = c;
	METALLIC = mix(metal, edge_metal, rub) * (1.0 - dirt * 0.85);
	ROUGHNESS = clamp(mix(rough + (fine - 0.5) * uneven + (broad - 0.5) * uneven, 0.95, dirt), 0.08, 1.0);
	SPECULAR = 0.45;
	AO = mix(1.0, COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.3;
}
