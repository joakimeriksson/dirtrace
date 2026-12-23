// Grass and scrub at the roadside. Bends in the wind, lets the sun through its blades, and
// shrinks into the ground far away instead of popping. Vertex COLOR.a is how much it sways.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform float reach = 150.0;
uniform float gust = 1.0;
uniform vec3 frost : source_color = vec3(0.0);
uniform float frosted = 0.0;

varying float tone;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float d = distance(at, CAMERA_POSITION_WORLD);
	VERTEX *= 1.0 - smoothstep(reach * 0.65, reach, d);
	float t = TIME * 2.1 + at.x * 0.13 + at.z * 0.09;
	float sway = (sin(t) * 0.6 + sin(t * 2.7 + at.z) * 0.3 + 0.5) * COLOR.a * gust * 0.16;
	VERTEX.xz += (inverse(mat3(MODEL_MATRIX)) * vec3(sway, 0.0, sway * 0.5)).xz;
	tone = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 43758.5453);
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.65));
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2)) * mix(vec3(0.8, 0.78, 0.75), vec3(1.15, 1.1, 1.0), tone);
	c = mix(c, frost, frosted * smoothstep(0.15, 0.9, COLOR.a));
	ALBEDO = c;
	BACKLIGHT = c * 0.5;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
