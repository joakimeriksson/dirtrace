// An ibex: coarse grey-brown coat, dark legs, pale belly, ridged horns. The legs swing here, by
// the model's vertex colour (see tools/blender/build_ibex.py); `gait` runs from standing to a gallop.
shader_type spatial;

instance uniform float gait = 0.0;
instance uniform float stride = 0.0;   // where in the stride, in turns
instance uniform float tone = 1.0;

varying vec4 kind;
varying vec3 at;

void vertex() {
	kind = COLOR;
	at = VERTEX;
	if (COLOR.r > 0.0) {
		float ph = (stride + COLOR.g) * 6.2832;
		bool hind = COLOR.g > 0.3;
		vec3 hip = vec3(0.0, 0.74, hind ? 0.38 : -0.34);
		float a = sin(ph) * 0.85 * gait;
		// Folded on the way forward, straight on the way back.
		float fold = max(cos(ph), 0.0) * gait * COLOR.r;
		vec3 v = VERTEX - hip;
		v.y += fold * 0.30;
		v.z += fold * (hind ? -0.10 : 0.16);
		float w = smoothstep(0.0, 0.3, COLOR.r);
		float c = cos(a * w);
		float s = sin(a * w);
		VERTEX = hip + vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c);
	} else {
		// The back works with the stride; standing, it breathes.
		VERTEX.y += (sin(stride * 6.2832 + VERTEX.z * 2.0) * 0.05 * gait) + sin(TIME * 2.2 + tone * 9.0) * 0.004 * step(COLOR.b, 0.99);
	}
}

void fragment() {
	float strand = fract(sin(dot(floor(at.zy * vec2(70.0, 26.0)), vec2(12.99, 78.23))) * 43758.5);
	vec3 c = mix(vec3(0.026, 0.020, 0.016), vec3(0.125, 0.088, 0.058), smoothstep(0.1, 0.5, kind.b));
	c = mix(c, vec3(0.27, 0.22, 0.16), smoothstep(0.55, 0.95, kind.b));
	c *= tone * mix(0.8, 1.15, strand);
	ALBEDO = mix(vec3(0.13, 0.105, 0.08) * mix(0.6, 1.1, strand), c, kind.a);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	RIM = 0.25;
}
