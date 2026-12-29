// Tyre tracks pressed into the ground: each instance is one stretch of one tyre's strip (see
// tyre_marks.gd). It runs from the edge in COLOR.xyz, the strip's width at its start, to the edge
// in the transform's x axis, so neighbours meet exactly. COLOR.w: tread blocks before it.
// INSTANCE_CUSTOM: x when it was laid, y how deep at the end, z the kind of ground (0 dry, 1 wet,
// 2 snow) plus half the depth at the start, w the tread pitch in cm plus how smeared it is.
shader_type spatial;
// Multiplied into the ground, so a track is right in sun, in shade and on every colour of dirt.
// The browser's renderer scales what it draws, so multiplying turns black there: a dark film instead.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#else
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#endif

uniform float life = 38.0;
uniform float now = 0.0;

const float SPREAD = 1.4;   // the strip is drawn wider than the tyre: room for the pushed-up rims

varying vec3 ground;
varying vec2 at;            // across the tyre (-1..1 is the tread), and tread blocks along it
varying float depth;
varying flat vec3 kind;     // wet, snow, smear
varying flat float laid;

void vertex() {
	float end = VERTEX.z + 0.5;
	float kind_at = floor(INSTANCE_CUSTOM.z + 0.001);
	depth = mix((INSTANCE_CUSTOM.z - kind_at) * 2.0, INSTANCE_CUSTOM.y, end);
	kind = vec3(kind_at == 1.0 ? 1.0 : 0.0, kind_at == 2.0 ? 1.0 : 0.0, fract(INSTANCE_CUSTOM.w) / 0.9);
	laid = INSTANCE_CUSTOM.x;
	float pitch = max(floor(INSTANCE_CUSTOM.w), 1.0) * 0.01;
	at = vec2(VERTEX.x * 2.0 * SPREAD, COLOR.w + end * length(MODEL_MATRIX[2].xyz) / pitch);
	ground = MODEL_MATRIX[3].xyz + MODEL_MATRIX[2].xyz * VERTEX.z + mix(COLOR.xyz, MODEL_MATRIX[0].xyz, end) * VERTEX.x * SPREAD;
	vec3 v = (VIEW_MATRIX * vec4(ground, 1.0)).xyz;
	// The same place on screen, a touch nearer the eye, so the ground never swallows it.
	float d = length(v);
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - min(d * 0.018, 0.4) / max(d, 0.01)), 1.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float lumps(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float wet = kind.x;
	float snow = kind.y;
	float smear = kind.z;
	vec2 g = mod(ground.xz, 512.0);
	float rough = lumps(g * 9.0) * 0.6 + lumps(g * 23.0) * 0.4;
	float x = abs(at.x) + (rough - 0.5) * 0.22;   // crumbled edges
	float inside = 1.0 - smoothstep(0.88, 1.02, x);
	float rim = smoothstep(0.92, 1.08, x) * (1.0 - smoothstep(1.12, 1.36, x));
	// Tread: slanted blocks from the middle out, the two halves half a step apart.
	float step_at = at.y + abs(at.x) * 0.55 + (at.x > 0.0 ? 0.5 : 0.0);
	float saw = abs(fract(step_at) * 2.0 - 1.0);
	float blocks = smoothstep(0.32, 0.55, saw) * smoothstep(0.03, 0.12, abs(at.x));
	// Averages out where the blocks get smaller than a pixel, and where the tyre slid.
	float blur = clamp(fwidth(at.y) * 1.6, 0.0, 1.0);
	blocks = mix(blocks, 0.5, max(blur, smoothstep(0.15, 0.7, smear)));
	float streaks = lumps(vec2(at.x * 7.0, at.y * 0.25)) * smear;

	// These multiply, and the back wheel runs in the front one's track: keep each one light.
	vec3 floor_col = mix(mix(vec3(0.88, 0.86, 0.84), vec3(0.88, 0.87, 0.86), wet), vec3(0.84, 0.86, 0.89), snow);
	vec3 block_col = mix(mix(vec3(0.70, 0.66, 0.63), vec3(0.71, 0.69, 0.67), wet), vec3(0.68, 0.72, 0.78), snow);
	vec3 pressed = mix(floor_col, block_col, clamp(blocks + streaks * 0.35 - 0.1 * smear, 0.0, 1.0));
	pressed *= 0.92 + 0.16 * rough;
	vec3 raised = vec3(mix(1.13, 1.05, snow));

	float age = 1.0 - smoothstep(0.45, 1.0, (now - laid) / life);
	float far = 1.0 - smoothstep(80.0, 160.0, length(VERTEX));
	float show = depth * age * far;
	vec3 mark = mix(vec3(1.0), pressed, inside * show) * mix(vec3(1.0), raised, rim * show * (0.5 + 0.5 * rough));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = vec3(0.10, 0.06, 0.04);
	ALPHA = clamp(1.0 - dot(mark, vec3(0.33)), 0.0, 1.0);
#else
	ALBEDO = mark;
#endif
}
