shader_type spatial;
// The festival crowd: blocky figures drawn by the hundred. Each one hops, sways and waves its
// raised arms on its own beat; `excitement` (0 calm .. 1 going wild) comes from the Festival.
// Vertex colour alpha says what a part is: 1 shirt (takes the figure's own colour), 0.5 skin,
// 0 a fixed colour. INSTANCE_CUSTOM is (shirt colour, a random number per figure).
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float excitement = 0.5;
varying vec3 col;

float h1(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	float id = INSTANCE_CUSTOM.a;
	float ph = id * 6.2831;
	float keen = 0.35 + 0.65 * h1(id * 3.1);   // some go wilder than others
	float e = clamp(excitement * (0.5 + keen), 0.0, 1.3);
	float rate = 5.5 + 3.0 * h1(id * 7.7);
	float hop = max(sin(TIME * rate + ph), 0.0);
	float arm = clamp((VERTEX.y - 1.45) / 0.5, 0.0, 1.0);
	float tall = VERTEX.y;
	VERTEX.y += hop * hop * 0.28 * e;
	VERTEX.x += sin(TIME * rate * 0.5 + ph) * 0.16 * arm * (0.4 + e);
	VERTEX.x += sin(TIME * 1.3 + ph) * 0.03 * tall;
	VERTEX.z += cos(TIME * 1.1 + ph * 1.7) * 0.03 * tall;
	vec3 skin = mix(vec3(0.3, 0.18, 0.12), vec3(0.82, 0.6, 0.47), h1(id * 5.3));
	col = COLOR.rgb;
	if (COLOR.a > 0.75) {
		col = INSTANCE_CUSTOM.rgb * COLOR.rgb;
	} else if (COLOR.a > 0.25) {
		col = skin;
	}
	col = pow(col, vec3(2.2));   // the colours above are sRGB values
}

void fragment() {
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
