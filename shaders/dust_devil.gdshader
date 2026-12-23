// A dust devil's column: every particle climbs while it circles, wider the higher it gets, and
// the whole column leans and snakes.
shader_type particles;

uniform float height = 34.0;
uniform float girth = 5.0;
uniform vec4 tint : source_color = vec4(0.8, 0.62, 0.45, 0.4);

float rand(uint n) {
	n = (n << 13U) ^ n;
	n = n * (n * n * 15731U + 789221U) + 1376312589U;
	return float(n & 0x7fffffffU) / float(0x7fffffff);
}

void start() {
	CUSTOM.x = rand(NUMBER) * TAU;
	CUSTOM.y = 0.0;
	CUSTOM.z = rand(NUMBER + 977U);
	CUSTOM.w = rand(NUMBER + 5021U);
	TRANSFORM = EMISSION_TRANSFORM;
	COLOR = vec4(tint.rgb, 0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float k = CUSTOM.y;
	float y = k * height * (0.55 + 0.45 * CUSTOM.z);
	float r = (0.5 + pow(y / height, 1.3) * girth) * (0.6 + 0.6 * CUSTOM.w);
	float a = CUSTOM.w * TAU + TIME * (6.0 - 3.6 * y / height);
	vec3 lean = vec3(sin(TIME * 0.5 + y * 0.09), 0.0, cos(TIME * 0.37 + y * 0.07)) * y * 0.10;
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3].xyz += vec3(cos(a) * r, y, sin(a) * r) + lean;
	float s = 1.0 + 2.6 * y / height + (1.0 - smoothstep(0.0, 0.12, k)) * 1.6;
	TRANSFORM[0].xyz *= s;
	TRANSFORM[1].xyz *= s;
	TRANSFORM[2].xyz *= s;
	COLOR.a = tint.a * smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.5, 1.0, k));
}
