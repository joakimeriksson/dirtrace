shader_type spatial;
// Terrain. A camera-following clipmap displaced by two heightmaps: the 1 m map over the
// arena and an 8 m map out to the horizon. Materials (Texture2DArray layers):
//   0 red sand road, 1 sandy gravel ground, 2 cracked rock cliffs, 3 rocky trail,
//   4 muddy tracks, 5 wind-blown sand.
// Snow tracks (snowy) load the snow set instead, in the same slots: 0 tyre-packed snow road,
// 1 powder, 2 grey alpine rock, 3 rocky line, 4 ice, 5 drifted snow in hollows.
// The splat map says where the road, mud and rock line are; slope decides where cliffs show.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D height_fine : filter_linear_mipmap, repeat_disable;
uniform sampler2D height_far : filter_linear_mipmap, repeat_disable;
uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2DArray albedo_rough : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normals : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float fine_size = 1536.0;
uniform float far_size = 1024.0;
uniform float far_res = 8.0;
// Half the cell count of a clipmap level (see Terrain): vertices at |x| or |z| == grid_half are
// on the level's border.
uniform float grid_half = 80.0;
// Per level: whether its border matches the next coarser level, and the rectangle (min x, min z,
// max x, max z) covered by the finer level inside it, which this level doesn't draw.
instance uniform float morph = 0.0;
instance uniform vec4 hole = vec4(1.0, 1.0, -1.0, -1.0);
uniform vec3 strata_tint : source_color = vec3(0.86, 0.6, 0.44);
uniform float tint_strength = 0.35;
uniform vec3 ground_tint : source_color = vec3(1.0);   // per-track colour casts
uniform vec3 road_tint : source_color = vec3(1.0);
uniform vec3 far_color : source_color = vec3(0.62, 0.45, 0.33);   // the ground's colour from afar
uniform bool snowy = false;
uniform float wetness = 0.0;      // 0 dry; 1 a road under water: dark ruts, puddles that mirror the sky
uniform vec3 band_pale : source_color = vec3(0.90, 0.74, 0.55);   // the cliffs' beds of stone
uniform vec3 band_deep : source_color = vec3(0.50, 0.24, 0.19);
uniform float bands = 0.65;
uniform float wild = 0.0;         // 1: a trail worn into a hillside, not a road
uniform float snowline = 100000.0;   // snow lies above this height, on all but the steep faces

// A mountain where things grow: turf, forest floor and heather from the growth map, lichen on
// the rock, and brown earth instead of red where the trail is worn through.
uniform bool green = false;
uniform sampler2D growth : filter_linear, repeat_disable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world_pos;
varying float fine_weight;

// `spacing` is the distance between the vertices doing the sampling: each clipmap level reads
// the mip level that matches its own spacing, so coarse levels show a smoothed landscape
// instead of whichever bump each vertex happens to land on.
float fine_h(vec2 p, float spacing) {
	vec2 uv = (p + vec2(fine_size * 0.5)) / fine_size;
	return textureLod(height_fine, uv, max(log2(spacing), 0.0)).r;
}

float far_h(vec2 p, float spacing) {
	vec2 uv = (p / far_res + vec2(far_size * 0.5)) / far_size;
	return textureLod(height_far, uv, max(log2(spacing / far_res), 0.0)).r;
}

float fine_mix(vec2 p) {
	vec2 a = abs(p);
	float edge = fine_size * 0.5 - 6.0;
	return 1.0 - smoothstep(edge - 60.0, edge, max(a.x, a.y));
}

float height_lod(vec2 p, float spacing) {
	float w = fine_mix(p);
	if (w >= 1.0) {
		return fine_h(p, spacing);   // most of what's on screen: one map, not two
	}
	float h = far_h(p, spacing);
	if (w > 0.0) {
		h = mix(h, fine_h(p, spacing), w);
	}
	return h;
}

float height_at(vec2 p) {
	return height_lod(p, 1.0);
}

// A swamp: low flat ground off the road is black peat and moss with pools standing in it.
uniform float swamp = 0.0;
uniform float swamp_level = 19.0;
uniform float cracked = 0.0;     // a road of baked earth split into plates, bedrock showing through
uniform float ice_walls = 0.0;   // frozen falls down the cliffs of a snow track

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float h;
	bool edge_x = abs(VERTEX.x) > grid_half - 0.5;   // on a border that runs along z
	bool edge_z = abs(VERTEX.z) > grid_half - 0.5;   // on a border that runs along x
	if (morph > 0.5 && (edge_x || edge_z)) {
		// Border vertices take the height of the next coarser level's surface, so the two
		// levels meet without a gap: where this vertex is also a coarse vertex, the coarse
		// height; where it sits halfway between two, the average of those two.
		vec2 k = round((wp.xz - vec2(0.5)) / s);
		vec2 odd = mod(abs(k), 2.0);
		vec2 dir = vec2(0.0);
		if (edge_x && odd.y > 0.5) {
			dir = vec2(0.0, s);
		} else if (edge_z && odd.x > 0.5) {
			dir = vec2(s, 0.0);
		}
		if (dir != vec2(0.0)) {
			h = 0.5 * (height_lod(wp.xz - dir, s * 2.0) + height_lod(wp.xz + dir, s * 2.0));
		} else {
			h = height_lod(wp.xz, s * 2.0);
		}
	} else {
		h = height_lod(wp.xz, s);
	}
	VERTEX.y = h - MODEL_MATRIX[3].y;
	world_pos = vec3(wp.x, h, wp.z);
	fine_weight = fine_mix(wp.xz);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}

float macro(vec2 p) {
	return vnoise(p / 37.0) * 0.5 + vnoise(p / 113.0) * 0.35 + vnoise(p / 9.0) * 0.15;
}

// Top-down sample with a second, rotated and rescaled sample blended in by a slow noise,
// so the 4-6 m textures don't read as a grid from the air.
vec4 sample_alb(vec2 p, float scale, float layer, float m) {
	vec4 a = texture(albedo_rough, vec3(p / scale, layer));
	vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / (scale * 1.7) + 0.37;
	vec4 b = texture(albedo_rough, vec3(q, layer));
	return mix(a, b, smoothstep(0.35, 0.65, m));
}

vec3 sample_nrm(vec2 p, float scale, float layer, float m) {
	vec3 a = texture(normals, vec3(p / scale, layer)).xyz * 2.0 - 1.0;
	vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / (scale * 1.7) + 0.37;
	vec3 b = texture(normals, vec3(q, layer)).xyz * 2.0 - 1.0;
	// The second sample is rotated: rotate its tangent-space xy back.
	b.xy = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * b.xy;
	return normalize(mix(a, b, smoothstep(0.35, 0.65, m)));
}

// Tangent-space normal for a top-down projection -> world (x right, z down the texture).
vec3 ts_to_world_top(vec3 t, vec3 n) {
	// Texture u runs along +x and v along +z, so the map's +y (OpenGL, up the image) is -z.
	vec3 tt = normalize(vec3(1.0, 0.0, 0.0) - n * n.x);
	vec3 bb = normalize(cross(n, tt));
	return normalize(tt * t.x + bb * t.y + n * t.z);
}

void fragment() {
	vec2 p = world_pos.xz;
	if (p.x > hole.x && p.y > hole.y && p.x < hole.z && p.y < hole.w) {
		discard;
	}
	// Surface normal from the heightmap, sampled at a spacing that suits the distance.
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float e = fine_weight > 0.5 ? 1.0 : far_res;
	float hl = height_at(p - vec2(e, 0.0));
	float hr = height_at(p + vec2(e, 0.0));
	float hd = height_at(p - vec2(0.0, e));
	float hu = height_at(p + vec2(0.0, e));
	vec3 n = normalize(vec3(hl - hr, 2.0 * e, hd - hu));

	vec2 suv = (p + vec2(fine_size * 0.5)) / fine_size;
	vec4 sp = fine_weight > 0.0 ? texture(splat, suv) * fine_weight : vec4(0.0, 0.0, 0.5, 0.0);
	float road = sp.r;
	float mud = sp.g;
	float across = sp.b;
	float rocky = sp.a;
	float m = macro(p);
	float slope = 1.0 - n.y;
	// Snow clings to all but the steep faces, so less rock shows on a snow track.
	vec2 cliff_band = snowy ? vec2(0.3, 0.5) : vec2(0.22, 0.42);
	float cliff = smoothstep(cliff_band.x, cliff_band.y, slope + (m - 0.5) * 0.12) * (1.0 - road);

	vec3 grows = vec3(0.0);
	if (green) {
		// Past the growth map the same rules, roughly: meadow and dark woods low down, heather above.
		float low = 1.0 - smoothstep(165.0, 235.0, world_pos.y + (m - 0.5) * 70.0);
		float mid = 1.0 - smoothstep(235.0, 285.0, world_pos.y + (m - 0.5) * 70.0);
		float woods = smoothstep(0.42, 0.56, vnoise(p / 170.0) * 0.6 + vnoise(p / 41.0) * 0.4);
		vec3 afar = vec3(low * (1.0 - woods), low * woods, mid * (1.0 - low)) * (1.0 - smoothstep(0.3, 0.55, slope));
		grows = mix(afar, texture(growth, suv).rgb, fine_weight);
		cliff *= 1.0 - 0.85 * smoothstep(0.15, 0.6, grows.r + grows.g + grows.b * 0.7);
	}

	// Ground: sandy gravel, drifting to fine wind-blown sand in hollows and on flats.
	vec4 ground = sample_alb(p, 6.0, 1.0, m);
	vec3 ground_n = sample_nrm(p, 6.0, 1.0, m);
	float sandy = smoothstep(0.45, 0.75, vnoise(p / 61.0) * 0.7 + (1.0 - slope * 4.0) * 0.3);
	vec4 col = ground;
	vec3 tn = ground_n;
	if (sandy > 0.02 && road < 0.95 && cliff < 0.98) {
		vec4 sand = sample_alb(p, 9.0, 5.0, m);
		vec3 sand_n = sample_nrm(p, 9.0, 5.0, m);
		col = mix(ground, sand, sandy * 0.7);
		tn = normalize(mix(ground_n, sand_n, sandy * 0.7));
	}

	if (green) {
		// Stony grey-brown earth, and what has grown over it.
		float lum = dot(col.rgb, vec3(0.3, 0.5, 0.2));
		col.rgb = mix(col.rgb, lum * vec3(1.06, 1.0, 0.9), 0.75);
		ground = col;
		float gsum = grows.r + grows.g + grows.b;
		if (gsum > 0.02) {
			vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
			vec4 turf = mix(texture(turf_albedo, p / 9.0), texture(turf_albedo, q / 15.0 + 0.3), smoothstep(0.35, 0.65, m));
			vec3 turf_n = texture(turf_normal, p / 9.0).xyz * 2.0 - 1.0;
			turf_n.z = sqrt(max(1.0 - dot(turf_n.xy, turf_n.xy), 0.0));
			// Fresh green in some hollows, straw in others.
			float dry = vnoise(p / 19.0 + 4.0) * 0.6 + vnoise(p / 63.0) * 0.4;
			vec3 lawn = dot(turf.rgb, vec3(0.35, 0.5, 0.15)) * mix(vec3(0.50, 0.86, 0.17), vec3(0.98, 0.98, 0.36), smoothstep(0.35, 0.8, dry)) * 0.85;
			float cover = smoothstep(0.08, 0.42, grows.r + (turf.g - 0.35) * 0.35);
			col.rgb = mix(col.rgb, lawn, cover);
			tn = normalize(mix(tn, turf_n, cover));
			float moor = smoothstep(0.12, 0.5, grows.b + (turf.r - 0.4) * 0.4);
			vec3 heather = dot(turf.rgb, vec3(0.35, 0.5, 0.15)) * mix(vec3(0.66, 0.62, 0.30), vec3(0.72, 0.42, 0.50), smoothstep(0.45, 0.7, vnoise(p / 6.0) * 0.5 + vnoise(p / 1.7) * 0.5));
			col.rgb = mix(col.rgb, heather, moor);
			if (grows.g > 0.02) {
				vec4 duff = mix(texture(forest_albedo, p / 5.0), texture(forest_albedo, q / 8.3), smoothstep(0.35, 0.65, m));
				vec3 duff_n = texture(forest_normal, p / 5.0).xyz * 2.0 - 1.0;
				duff_n.z = sqrt(max(1.0 - dot(duff_n.xy, duff_n.xy), 0.0));
				float under = smoothstep(0.1, 0.5, grows.g + (duff.r - 0.4) * 0.4);
				// Seen from across the valley the woods are their crowns, not their floor.
				vec3 crowns = vec3(0.03, 0.055, 0.03) * (0.7 + 0.9 * vnoise(p / 7.0));
				col.rgb = mix(col.rgb, mix(duff.rgb * vec3(0.40, 0.42, 0.30), crowns, smoothstep(500.0, 1100.0, dist)), under);
				tn = normalize(mix(tn, duff_n, under));
			}
			col.a = mix(col.a, 0.95, clamp(gsum, 0.0, 1.0));
		}
	}

	if (swamp > 0.0) {
		// Grey-green earth all the way up the hills: no desert red here.
		float grey = dot(col.rgb, vec3(0.3, 0.5, 0.2));
		col.rgb = mix(col.rgb, grey * mix(vec3(0.92, 0.88, 0.62), vec3(0.72, 0.80, 0.46), smoothstep(0.35, 0.65, m)), 0.88 * swamp);
		ground = col;
		float low = swamp * (1.0 - smoothstep(swamp_level - 3.0, swamp_level + 9.0, world_pos.y + (m - 0.5) * 9.0)) * (1.0 - smoothstep(0.03, 0.12, slope));
		if (low > 0.01) {
			float lum = dot(col.rgb, vec3(0.3, 0.5, 0.2));
			float wetter = vnoise(p / 13.0 + 3.0) * 0.55 + vnoise(p / 4.3) * 0.3 + vnoise(p / 1.6) * 0.15;
			vec3 peat = lum * vec3(0.52, 0.42, 0.28);
			vec3 moss = lum * mix(vec3(0.62, 0.74, 0.22), vec3(0.86, 0.78, 0.34), vnoise(p / 7.0));
			vec3 bog = mix(moss, peat, smoothstep(0.38, 0.56, wetter + (ground.r - 0.4) * 0.3));
			float pool = smoothstep(0.57, 0.62, wetter);
			bog = mix(bog, vec3(0.03, 0.028, 0.016), pool);
			// Duckweed gathered along the edge of a pool.
			bog = mix(bog, vec3(0.16, 0.22, 0.05), smoothstep(0.56, 0.6, wetter) * (1.0 - smoothstep(0.61, 0.66, wetter)) * step(0.45, vnoise(p * 2.7)) * 0.9);
			col.rgb = mix(col.rgb, bog, low);
			col.a = mix(col.a, mix(0.8, 0.0, pool), low);
			tn = normalize(mix(tn, vec3(0.0, 0.0, 1.0), pool * low * 0.98));
			ground = mix(ground, col, low);
		}
	}

	// Road: red dusty dirt with tyre tracks; ruts darker and smoother where the wheels run.
	if (road > 0.001) {
		vec2 rp = p;
		vec4 r = sample_alb(rp, 4.5, 0.0, m);
		vec3 rn = sample_nrm(rp, 4.5, 0.0, m);
		float lat = abs(across * 2.0 - 1.0);
		float rut = exp(-pow((lat - 0.35) / 0.07, 2.0)) + 0.6 * exp(-pow((lat - 0.12) / 0.05, 2.0));
		rut *= 1.0 - 0.6 * wild;
		r.rgb *= 1.0 - (0.18 + 0.25 * wetness) * rut * (0.6 + 0.4 * vnoise(p * 0.7));
		if (snowy) {
			// Packed snow: the bare patches only show through faintly.
			float lum = dot(r.rgb, vec3(0.3, 0.5, 0.2));
			r.rgb = mix(r.rgb, mix(vec3(0.66, 0.70, 0.76), vec3(0.88, 0.91, 0.95), smoothstep(0.05, 0.5, lum)), 0.88);
		} else {
			// Loose stones swept off the racing line to the edges, pale ones and dark ones.
			vec2 cell = floor(p * 5.7);
			vec2 at = fract(p * 5.7) - 0.5 - (vec2(hash12(cell), hash12(cell + 7.3)) - 0.5) * 0.6;
			float pick = hash12(cell + 19.1);
			at.x *= 0.6 + 0.8 * hash12(cell + 31.0);
			float stone = smoothstep(0.26, 0.18, (abs(at.x) + abs(at.y)) * 0.6 + length(at) * 0.5) * step(0.93 - 0.35 * smoothstep(0.45, 0.95, lat), pick) * (1.0 - smoothstep(15.0, 40.0, dist)) * (1.0 - rut);
			r.rgb = mix(r.rgb, r.rgb * mix(0.6, 1.5, hash12(cell + 3.7)), stone * 0.8);
			rn.xy += at * stone * 2.5;
			// Broad patches of paler, drier dust.
			r.rgb *= mix(0.84, 1.2, smoothstep(0.3, 0.75, vnoise(p / 5.0 + 11.0) * 0.6 + vnoise(p / 17.0) * 0.4));
		}
		// The wheels have worn two pairs of grooves: tilt the surface into them.
		if (dist < 90.0) {
			vec2 g = vec2(texture(splat, suv + vec2(1.5 / fine_size, 0.0)).b - across, texture(splat, suv + vec2(0.0, 1.5 / fine_size)).b - across);
			float s = across * 2.0 - 1.0;
			float d = (lat - 0.35) / 0.07;
			rn.xy += clamp(g * sign(s) * vec2(1.0, -1.0), vec2(-0.06), vec2(0.06)) * d * exp(-d * d) * 9.0 * (1.0 - 0.7 * wild) * (1.0 - smoothstep(50.0, 90.0, dist));
		}
		if (cracked > 0.0) {
			// Bedrock through the dirt in places, and the baked crust between split into plates.
			float bare = vnoise(p / 11.0 + 21.0) * 0.6 + vnoise(p / 3.4) * 0.4;
			rocky = max(rocky, cracked * smoothstep(0.52, 0.66, bare));
			float near = 1.0 - smoothstep(12.0, 38.0, dist);
			if (near > 0.0) {
				vec2 q = p / 0.62 + (vec2(vnoise(p * 2.7), vnoise(p * 2.7 + 9.0)) - 0.5) * 0.3;
				vec2 qi = floor(q);
				float d1 = 9.0;
				float d2 = 9.0;
				for (int k = 0; k < 9; k++) {
					vec2 g = qi + vec2(float(k % 3) - 1.0, float(k / 3) - 1.0);
					float d = length(q - g - vec2(hash12(g), hash12(g + 5.1)));
					if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
				}
				float split = (1.0 - smoothstep(0.01, 0.065, d2 - d1)) * smoothstep(0.35, 0.6, vnoise(p / 6.0 + 2.0)) * near * cracked;
				r.rgb *= 1.0 - 0.45 * split;
			}
			r.rgb *= mix(1.0, mix(0.86, 1.35, smoothstep(0.3, 0.7, vnoise(p / 26.0) * 0.6 + vnoise(p / 7.0) * 0.4)), cracked);
		}
		if (wetness > 0.0) {
			float pool = smoothstep(1.02 - wetness * 0.55, 1.12 - wetness * 0.55, vnoise(p / 6.0) * 0.7 + vnoise(p / 1.9) * 0.3 + rut * 0.3);
			r.rgb *= mix(1.0 - 0.3 * wetness, 0.34, pool);
			r.a = mix(r.a * (1.0 - 0.45 * wetness), 0.0, pool);
			rn = normalize(mix(rn, vec3(0.0, 0.0, 1.0), pool * 0.96));
		}
		if (green) {
			r.rgb = dot(r.rgb, vec3(0.45, 0.4, 0.15)) * mix(vec3(1.02, 0.80, 0.58), vec3(1.0, 0.88, 0.72), vnoise(p / 14.0));
		}
		r.a = mix(r.a, r.a * 0.75, rut);
		if (rocky > 0.01) {
			vec4 rk = sample_alb(rp, 5.0, 3.0, m);
			vec3 rkn = sample_nrm(rp, 5.0, 3.0, m);
			r = mix(r, rk, rocky);
			rn = normalize(mix(rn, rkn, rocky));
		}
		// Height-blended edge: gravel pokes through the road edge instead of a soft fade.
		float hb = clamp((road - 0.5 + wild * (vnoise(p / 3.3) - 0.5) * 0.7) * 3.0 + (ground.r - 0.45) * 1.2 + 0.5, 0.0, 1.0);
		// A trail is the same ground, only barer.
		if (wild > 0.0) {
			// It comes and goes: beaten dust here, the bare rock of the mountain showing there.
			r.rgb = mix(r.rgb, ground.rgb * 0.86, 0.6 * wild);
			float patchy = vnoise(p / 8.0 + 5.0) * 0.55 + vnoise(p / 2.6) * 0.25;
			if (patchy > 0.2) {
				vec4 bare = texture(albedo_rough, vec3(p / 7.0, 3.0));
				vec3 bare_n = texture(normals, vec3(p / 7.0, 3.0)).xyz * 2.0 - 1.0;
				float through = smoothstep(0.42, 0.62, patchy + bare.r * 0.35) * wild;
				r = mix(r, bare, through * 0.85);
				rn = normalize(mix(rn, bare_n, through));
			}
		}
		if (swamp > 0.0) {
			r.rgb = mix(r.rgb, dot(r.rgb, vec3(0.3, 0.5, 0.2)) * vec3(1.04, 0.96, 0.8), 0.8 * swamp);
		}
		col = mix(col, r, hb);
		tn = normalize(mix(tn, rn, hb));
	}
	if (mud > 0.001) {
		vec4 md = sample_alb(p, 4.0, 4.0, m);
		vec3 mdn = sample_nrm(p, 4.0, 4.0, m);
		float mb = smoothstep(0.25, 0.6, mud + (md.r - 0.3) * 0.5);
		if (snowy) {
			// Lake ice: dark clear water under it, clouded white in places, healed cracks across.
			float haze = vnoise(p / 9.0) * 0.5 + vnoise(p / 2.7) * 0.3 + vnoise(p / 0.8) * 0.2;
			float heal = smoothstep(0.012, 0.0, abs(vnoise(p / 6.0 + 17.0) * 0.7 + vnoise(p / 1.3) * 0.3 - 0.5)) + 0.7 * smoothstep(0.014, 0.0, abs(vnoise(p / 2.4 + 3.0) * 0.7 + vnoise(p / 0.6) * 0.3 - 0.5));
			md.rgb = mix(vec3(0.16, 0.20, 0.22), vec3(0.56, 0.62, 0.65), smoothstep(0.35, 0.75, haze));
			md.rgb = mix(md.rgb, vec3(0.72, 0.79, 0.83), clamp(heal, 0.0, 1.0) * 0.22);
			mdn = vec3(0.0, 0.0, 1.0);
		}
		if (swamp > 0.0) {
			md.rgb = mix(md.rgb, dot(md.rgb, vec3(0.3, 0.5, 0.2)) * vec3(1.06, 0.94, 0.74), 0.8 * swamp);
		}
		col = mix(col, md, mb);
		col.a = mix(col.a, snowy ? 0.04 : 0.25, mb * 0.8);   // wet: shinier; ice: a mirror
		tn = normalize(mix(tn, mdn, mb));
	}
	vec3 wn = ts_to_world_top(tn, n);

	// Cliffs: triplanar rock, with horizontal strata tinting the bands.
	if (cliff > 0.001) {
		vec3 bw = pow(abs(n), vec3(4.0));
		bw /= (bw.x + bw.y + bw.z);
		float s = 14.0;
		vec4 cx = texture(albedo_rough, vec3(world_pos.zy / s, 2.0));
		vec4 cy = texture(albedo_rough, vec3(world_pos.xz / s, 2.0));
		vec4 cz = texture(albedo_rough, vec3(world_pos.xy / s, 2.0));
		vec4 c = cx * bw.x + cy * bw.y + cz * bw.z;
		vec3 nx = texture(normals, vec3(world_pos.zy / s, 2.0)).xyz * 2.0 - 1.0;
		vec3 ny = texture(normals, vec3(world_pos.xz / s, 2.0)).xyz * 2.0 - 1.0;
		vec3 nz = texture(normals, vec3(world_pos.xy / s, 2.0)).xyz * 2.0 - 1.0;
		// Whiteout-style triplanar normal: swizzle each projection back to world space.
		vec3 wx = vec3(0.0, nx.y, nx.x) * sign(n.x);
		vec3 wy = vec3(ny.x, 0.0, ny.y) * sign(n.y);
		vec3 wz = vec3(nz.x, nz.y, 0.0) * sign(n.z);
		vec3 cn = normalize(n + (wx * bw.x + wy * bw.y + wz * bw.z) * 0.8);
		float band = sin(world_pos.y * 0.9 + vnoise(p / 23.0) * 4.0) * 0.5 + 0.5;
		band *= 1.0 - 0.8 * wild;
		float band2 = sin(world_pos.y * 0.23 + 1.3) * 0.5 + 0.5;
		c.rgb *= mix(vec3(1.0), strata_tint * 1.25, band * 0.35 + band2 * 0.25);
		if (!snowy) {
			// Beds of pale and deep-coloured stone, of uneven thickness, gently folded.
			float y = world_pos.y + (vnoise(p / 90.0) - 0.5) * 16.0 + (vnoise(p / 14.0) - 0.5) * 1.6;
			y += wild * (dot(p, vec2(0.34, 0.21)) + (vnoise(p / 45.0) - 0.5) * 30.0);   // tilted, folded beds
			float bed = vnoise(vec2(y * 0.34, 3.0)) * 0.6 + vnoise(vec2(y * 1.3, 9.0)) * 0.4;
			float lum = dot(c.rgb, vec3(0.3, 0.55, 0.15));
			vec3 dyed = mix(band_deep, band_pale, smoothstep(0.32, 0.68, bed)) * (0.35 + lum * 2.1);
			// Mountains seen across a valley are one mass of rock, not a stack of stripes.
			float near_bands = snowline < 90000.0 ? 1.0 - 0.75 * smoothstep(300.0, 1100.0, dist) : 1.0;
			c.rgb = mix(c.rgb, mix(mix(band_deep, band_pale, 0.45) * (0.35 + lum * 2.1), dyed, near_bands), bands);
		}
		if (green) {
			// Grey stone under lichen, thick on old faces low down, and turf on every ledge.
			vec4 lc = texture(lichen_albedo, world_pos.zy / 9.0) * bw.x + texture(lichen_albedo, world_pos.xz / 9.0) * bw.y + texture(lichen_albedo, world_pos.xy / 9.0) * bw.z;
			float old = (1.0 - smoothstep(210.0, 300.0, world_pos.y + (m - 0.5) * 60.0)) * smoothstep(0.32, 0.6, vnoise(world_pos.xz / 13.0 + world_pos.y / 11.0) * 0.6 + vnoise(world_pos.xz / 3.7 + world_pos.y / 3.0) * 0.4);
			float cl = dot(c.rgb, vec3(0.3, 0.5, 0.2));
			c.rgb = mix(c.rgb, cl * vec3(1.02, 1.0, 0.97), 0.6);
			c.rgb = mix(c.rgb, lc.rgb * 0.8, old * 0.85);
			float ledge = smoothstep(0.66, 0.84, cn.y + (vnoise(world_pos.xz / 2.1 + world_pos.y * 0.3) - 0.5) * 0.35) * (1.0 - smoothstep(195.0, 255.0, world_pos.y));
			c.rgb = mix(c.rgb, dot(texture(turf_albedo, p / 5.0).rgb, vec3(0.35, 0.5, 0.15)) * vec3(0.55, 0.78, 0.2), ledge);
		}
		if (snowy) {
			// Cold grey granite, with snow caught on every ledge and bump that faces up.
			c.rgb = mix(vec3(dot(c.rgb, vec3(0.3, 0.45, 0.25))), c.rgb, 0.3) * vec3(0.82, 0.86, 0.94);
			float ledge = smoothstep(0.45, 0.75, cn.y + (vnoise(world_pos.xz / 2.5 + world_pos.y * 0.3) - 0.5) * 0.5);
			vec4 snow_c = sample_alb(p, 6.0, 1.0, m);
			if (ice_walls > 0.0) {
				// Frozen falls: fluted curtains of blue-white ice hanging down the rock.
				// Laid out along x on faces that look along z and the other way round, then blended.
				float wx = smoothstep(0.35, 0.65, bw.x / max(bw.x + bw.z, 0.001));
				float yy = world_pos.y;
				float curtain = mix(vnoise(vec2(p.x / 9.0, yy / 40.0)) * 0.65 + vnoise(vec2(p.x / 2.6, yy / 15.0)) * 0.35, vnoise(vec2(p.y / 9.0 + 40.0, yy / 40.0)) * 0.65 + vnoise(vec2(p.y / 2.6, yy / 15.0)) * 0.35, wx);
				curtain = smoothstep(0.46, 0.64, curtain) * ice_walls * fine_weight;
				float flute = mix(vnoise(vec2(p.x * 1.3, yy * 0.09)) * 0.55 + vnoise(vec2(p.x * 3.4, yy * 0.2)) * 0.45, vnoise(vec2(p.y * 1.3, yy * 0.09)) * 0.55 + vnoise(vec2(p.y * 3.4, yy * 0.2)) * 0.45, wx);
				vec2 along = vec2(-n.z, n.x);
				c = mix(c, vec4(mix(vec3(0.24, 0.40, 0.50), vec3(0.72, 0.81, 0.86), smoothstep(0.2, 0.75, flute)), 0.18), curtain * 0.85);
				cn = normalize(cn + vec3(along.x, 0.0, along.y) * (flute - 0.5) * 0.9 * curtain);
			}
			c = mix(c, snow_c, ledge);
			cn = normalize(mix(cn, n, ledge * 0.6));
		}
		col = mix(col, c, cliff);
		wn = normalize(mix(wn, cn, cliff));
	}

	// Snow on the heights: thick on the flats and ledges, blown and driven thin on the road.
	float snow = 0.0;
	if (world_pos.y > snowline - 40.0) {
		float ragged = (m - 0.5) * 34.0 + (vnoise(p / 7.0) - 0.5) * 14.0;
		snow = smoothstep(-6.0, 16.0, world_pos.y - snowline + ragged);
		snow *= smoothstep(0.52, 0.74, 0.16 * (1.0 - fine_weight) + mix(n.y, wn.y, 0.45) + (vnoise(p / 2.3) - 0.5) * 0.12);
		float driven = smoothstep(0.62, 0.74, vnoise(p / 3.1) * 0.35 + vnoise(p / 11.0) * 0.35 + vnoise(p * 1.7) * 0.18 + col.r * 0.35 + 0.42 * smoothstep(0.6, 1.0, abs(across * 2.0 - 1.0)));
		snow *= mix(1.0, driven * 0.85, road);
		float grain = 0.93 + 0.07 * vnoise(p * 3.0);
		col = mix(col, vec4(vec3(0.80, 0.85, 0.93) * grain, 0.75), snow);
		wn = normalize(mix(wn, normalize(n + wn * 0.35), snow));
	}

	// Macro tint so distant ground isn't a uniform wash.
	vec3 before = col.rgb;
	col.rgb *= snowy ? mix(vec3(0.9, 0.92, 0.96), vec3(1.03, 1.03, 1.03), m) : mix(vec3(0.82, 0.78, 0.74), vec3(1.08, 1.0, 0.92), m);
	col.rgb = mix(col.rgb, col.rgb * strata_tint * 1.3, tint_strength * (1.0 - road) * 0.5);
	col.rgb *= mix(ground_tint, road_tint, road);
	// Far away, ease off the high-frequency detail (it aliases) toward the macro colour.
	float far_fade = smoothstep(400.0, 1600.0, dist);
	col.rgb = mix(col.rgb, far_color * (0.8 + 0.4 * m), far_fade * 0.6 * (1.0 - 0.7 * clamp(grows.r + grows.g + grows.b, 0.0, 1.0)));
	if (green) {
		// Rock far off is one cool mass.
		col.rgb = mix(col.rgb, dot(col.rgb, vec3(0.3, 0.5, 0.2)) * vec3(0.54, 0.62, 0.74), smoothstep(350.0, 1300.0, dist) * cliff * 0.9);
	}
	col.rgb = mix(col.rgb, before, snow);
	wn = normalize(mix(wn, n, green ? smoothstep(250.0, 900.0, dist) : far_fade));

	ALBEDO = col.rgb;
	ROUGHNESS = clamp(col.a * 0.9 + 0.1, 0.0, 1.0);
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
