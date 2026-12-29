// One puff of dust, smoke, spray or snow: a camera-facing card shaded as a lumpy ball. Noise
// tears its edge and eats it away as it ages, the sun lights one side of it and shines through
// it from behind, and it fades out before it can fill the driver's view.
// Hundreds of these overlap, so they skip the renderer's lighting: WorldEnv hands them the sun
// and the sky's light (FxLib.set_sun) and the sum is done here.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 to_sun = vec3(0.4, 0.5, 0.3);   // world space
uniform vec3 sun_light = vec3(1.0, 0.86, 0.68);
uniform vec3 sky_light = vec3(0.4, 0.38, 0.38);
uniform float near_fade = 7.0;      // metres from the eye over which it comes in
uniform float soft = 1.4;           // metres over which it melts into what it touches
uniform float ragged = 0.8;         // how torn the edge is
uniform float dense = 1.0;           // above 1 darkens it: clods rather than dust
uniform float through = 0.8;        // sunlight coming through from behind

varying float age;
varying float seed;
varying vec3 side;
varying vec3 top;
varying float eye;

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
	seed = fract(a * 3.77 + float(INSTANCE_ID) * 0.618);
	float size = length(MODEL_MATRIX[0].xyz);
	side = vec3(cos(a), sin(a), 0.0);
	top = vec3(-sin(a), cos(a), 0.0);
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	eye = length(centre);
	MODELVIEW_MATRIX = mat4(vec4(side * size, 0.0), vec4(top * size, 0.0), vec4(0.0, 0.0, size, 0.0), vec4(centre, 1.0));
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 c = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec2 nuv = c * 0.21 + vec2(seed * 3.1, seed * 7.3) + age * 0.05;
	float r = length(c);
	if (r > 0.98) {
		discard;
	}
	float n = texture(noise, nuv).r;
	float body = 1.0 - r + (n - 0.5) * ragged * smoothstep(0.0, 0.5, r + 0.15);
	float eaten = age * 0.35;
	float dens = smoothstep(eaten, eaten + 0.42, body) * smoothstep(1.0, 0.86, r);

	// How much thicker the puff is a little nearer the sun says which side of a lump this is.
	vec3 sun = normalize((VIEW_MATRIX * vec4(to_sun, 0.0)).xyz);
	vec2 toward = vec2(dot(sun, side), dot(sun, top));
	float lump = n - texture(noise, nuv + toward * 0.035).r;
	vec3 ball = side * c.x + top * c.y + vec3(0.0, 0.0, sqrt(max(1.0 - r * r, 0.05)));
	float wrap = clamp(dot(ball, sun) * 0.5 + 0.5 + lump * 2.6, 0.0, 1.2);
	float back = pow(clamp(dot(normalize(VERTEX), sun), 0.0, 1.0), 5.0) * through;

	float depth = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;   // depth runs from -1 there
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;

	ALBEDO = pow(COLOR.rgb, vec3(dense)) * (0.72 + 0.5 * n) * (sky_light + sun_light * (wrap + back));
	ALPHA = COLOR.a * dens * clamp(gap / soft, 0.0, 1.0) * smoothstep(near_fade * 0.25, near_fade, eye);
}
