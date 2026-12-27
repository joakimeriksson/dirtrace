shader_type spatial;
// The festival crowd: little people drawn by the hundred. Each one hops, sways and waves its
// raised arms on its own beat; `excitement` (0 calm .. 1 going wild) comes from the Festival.
// Vertex colour alpha says what a part is: 1 shirt (the figure's own colour), 0.875 cap,
// 0.75 hair, 0.5 skin, 0.25 trousers, 0 a fixed colour. INSTANCE_CUSTOM is (shirt colour, a
// random number per figure) and the random number picks the rest.
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float excitement = 0.5;
varying vec3 col;
varying vec3 at;             // where on the figure, before it moves
varying flat float who;
varying float part;

float h1(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	float id = INSTANCE_CUSTOM.a;
	at = VERTEX;
	who = id;
	part = COLOR.a;
	// Thin and stout, broad and narrow.
	float stout = mix(0.9, 1.22, h1(id * 23.1) * h1(id * 29.7));
	float trunk = smoothstep(0.75, 0.95, VERTEX.y) * (1.0 - smoothstep(1.4, 1.5, VERTEX.y));
	VERTEX.xz *= mix(1.0, stout, trunk);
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
	// Each figure's own colours, from its random number: skin, hair, trousers, cap.
	vec3 skin = mix(vec3(0.28, 0.17, 0.11), vec3(0.85, 0.63, 0.5), h1(id * 5.3));
	float hh = h1(id * 9.1);
	vec3 hair = hh < 0.35 ? vec3(0.05, 0.04, 0.035) : (hh < 0.65 ? vec3(0.28, 0.17, 0.09) : (hh < 0.85 ? vec3(0.72, 0.58, 0.32) : vec3(0.62, 0.6, 0.58)));
	float ph2 = h1(id * 13.7);
	vec3 trousers = ph2 < 0.4 ? vec3(0.13, 0.17, 0.3) : (ph2 < 0.65 ? vec3(0.42, 0.36, 0.25) : (ph2 < 0.85 ? vec3(0.08, 0.08, 0.09) : vec3(0.3, 0.32, 0.22)));
	float pc = h1(id * 17.3);
	vec3 capc = pc < 0.3 ? vec3(0.08, 0.08, 0.1) : (pc < 0.55 ? vec3(0.75, 0.2, 0.1) : (pc < 0.8 ? vec3(0.85, 0.82, 0.75) : INSTANCE_CUSTOM.rgb * 0.7));
	col = COLOR.rgb;
	if (COLOR.a > 0.94) {
		vec3 own = INSTANCE_CUSTOM.rgb;
		own = mix(vec3(dot(own, vec3(0.33))), own, 0.72) * 0.88;   // washed and worn
		col = own * COLOR.rgb;
	} else if (COLOR.a > 0.81) {
		col = capc;
	} else if (COLOR.a > 0.62) {
		col = hair;
	} else if (COLOR.a > 0.37) {
		col = skin;
	} else if (COLOR.a > 0.12) {
		col = trousers;
	}
	col = pow(col, vec3(2.2));   // the colours above are sRGB values
}

float n1(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 k = vec4(dot(i, vec3(1.0, 57.0, 113.0)));
	k += vec4(0.0, 1.0, 57.0, 58.0);
	vec4 a = fract(sin(k) * 43758.5453);
	vec4 b = fract(sin(k + 113.0) * 43758.5453);
	vec4 m = mix(a, b, f.z);
	return mix(mix(m.x, m.y, f.x), mix(m.z, m.w, f.x), f.y);
}

void fragment() {
	vec3 c = col;
	float near = 1.0 - smoothstep(25.0, 60.0, length(VERTEX));
	bool cloth = part > 0.94 || (part > 0.12 && part < 0.37);
	if (part > 0.94) {
		float kind = h1(who * 41.0);
		float front = step(at.z, 0.0);
		if (kind < 0.2) {
			c *= mix(1.0, 0.35, step(0.5, fract(at.y * 9.0)));                     // stripes
		} else if (kind < 0.38) {
			c *= mix(0.55, 1.0, step(0.4, fract(at.y * 11.0))) * mix(0.6, 1.0, step(0.4, fract(at.x * 11.0)));   // checked
		} else if (kind < 0.62) {
			vec2 q = (at.xy - vec2(0.0, 1.27)) / vec2(0.085, 0.055);               // a print on the chest
			float print = front * step(length(q), 1.0) * step(0.35, n1(vec3(at.xy * 55.0, who * 90.0)));
			c = mix(c, vec3(0.75, 0.7, 0.6) * (1.0 - step(0.5, dot(c, vec3(0.4)))), print);
		} else if (kind < 0.8) {
			// An open jacket over something pale.
			float open = front * step(abs(at.x), 0.045 + 0.05 * (at.y - 0.9)) * step(abs(at.x), 0.13) * step(at.y, 1.52);
			c = mix(c * 0.7, vec3(0.5, 0.48, 0.44), open);
		}
	}
	if (cloth) {
		// Creases, deeper where the cloth hangs and bunches.
		float fold = n1(vec3(at.x * 15.0, at.y * 7.0 + at.x * 9.0, at.z * 15.0 + who * 40.0)) * 0.65 + n1(vec3(at.x * 34.0, at.y * 19.0, at.z * 34.0)) * 0.35;
		c *= mix(1.0, 0.62 + 0.72 * fold, near);
		NORMAL = normalize(NORMAL + vec3(dFdx(fold), dFdy(fold), 0.0) * 1.1 * near);
		c *= mix(vec3(1.0), vec3(0.72, 0.62, 0.52), smoothstep(0.55, 0.1, at.y) * 0.6);   // dusty cuffs
	} else if (part > 0.37 && part < 0.62 && at.y < 1.8 && abs(at.x) < 0.1 && at.z < -0.03) {
		// A face: eyes under brows, lips, a flush on the cheeks, stubble on some.
		vec2 e = vec2(abs(at.x) - 0.031, at.y - 1.668);
		float white = 1.0 - smoothstep(0.85, 1.15, length(e / vec2(0.0145, 0.0075)));
		float iris = 1.0 - smoothstep(0.8, 1.2, length(e / vec2(0.0066, 0.0072)));
		float brow = 1.0 - smoothstep(0.7, 1.2, length((e - vec2(0.001, 0.0185)) / vec2(0.02, 0.0045)));
		float open = 0.0045 + 0.006 * step(0.6, h1(who * 51.0));                    // some are shouting
		float lips = 1.0 - smoothstep(0.75, 1.1, length((at.xy - vec2(0.0, 1.6)) / vec2(0.021, open)));
		float beard = step(0.6, h1(who * 61.0)) * smoothstep(1.625, 1.6, at.y) * 0.6;
		c *= mix(1.0, 0.75, smoothstep(0.022, 0.0, length(e)) * 0.7);
		c = mix(c, c * vec3(0.42, 0.36, 0.33), beard);
		c = mix(c, vec3(0.62, 0.6, 0.57), white * near);
		c = mix(c, vec3(0.05, 0.035, 0.025), iris * near);
		c = mix(c, c * 0.25, brow * near);
		c = mix(c, vec3(0.16, 0.035, 0.03), lips * near);
	} else if (part > 0.62 && part < 0.81) {
		c *= 0.65 + 0.7 * n1(vec3(at.x * 90.0, at.y * 14.0, at.z * 90.0));        // strands
	}
	// Shade under the chin, the arms and between the legs.
	float under = 1.0 - 0.45 * exp(-pow((at.y - 1.52) / 0.035, 2.0)) * step(part, 0.62) * step(0.37, part);
	under *= 1.0 - 0.35 * exp(-pow((at.y - 0.82) / 0.09, 2.0)) * smoothstep(0.09, 0.0, abs(at.x));
	ALBEDO = c * under;
	ROUGHNESS = 0.92;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
