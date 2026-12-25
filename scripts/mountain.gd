class_name Mountain
extends Node3D

## What a mountain track has that the others don't: timber trestle bridges over the gorges, a
## sea of cloud in the valleys below, marker posts along the drops, and a burning effigy of an
## ibex at the start. Each comes from the track's data and is simply left out where there is none.

var race
var terrain: Terrain
var _kit: Festival.Kit
var _sea: MeshInstance3D
var _lights: Array = []    ## [light, energy]
var _t := 0.0


func build(p_race, festival: Festival) -> void:
	race = p_race
	terrain = race.terrain
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_process(false)
	var info: Dictionary = race.track.info
	var look: Dictionary = race.track.env
	var burning: bool = festival != null and festival.cfg.get("effigy", false)
	if terrain.decks.is_empty() and not info.has("stakes") and not burning and not look.has("cloud_sea"):
		return
	_kit = Festival.Kit.new()
	_kit.materials["plank"] = _wood(Color(0.34, 0.25, 0.17), 3.0)
	_kit.materials["beam"] = _wood(Color(0.2, 0.145, 0.1), 5.0)
	_kit.materials["iron"] = VehicleMaterials._pbr("rusty_metal_02", 2.0, Color(0.7, 0.66, 0.62), 0.5)
	_kit.materials["stake"] = VehicleMaterials._flat(Color(0.8, 0.76, 0.68), 0.0, 0.9)
	var paint := VehicleMaterials._flat(Color(0.85, 0.2, 0.06), 0.0, 0.6)
	paint.emission_enabled = true
	paint.emission = Color(0.85, 0.16, 0.03)
	paint.emission_energy_multiplier = 0.7
	_kit.materials["marker"] = paint
	_kit.materials["ember"] = FxLib.shader("res://shaders/ember_wood.gdshader")
	for d in terrain.decks:
		if d.natural:
			_arch(d)
		else:
			_bridge(d)
	_stakes(info.get("stakes", []))
	if burning:
		_ibex(festival)
	if not _kit.tools.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Timber"
		mi.mesh = _kit.commit()
		add_child(mi)
	if look.has("cloud_sea"):
		_cloud_sea(float(look.cloud_sea), look)
	set_process(_sea != null or not _lights.is_empty())


## Weathered timber: a streaky grain, bleached and stained.
static func _wood(tint: Color, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.95
	var n := NoiseTexture2D.new()
	var f := FastNoiseLite.new()
	f.frequency = 0.02
	f.fractal_octaves = 4
	n.noise = f
	n.seamless = true
	n.width = 256
	n.height = 256
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.43, 0.41))
	ramp.set_color(1, Color(1.0, 0.97, 0.92))
	n.color_ramp = ramp
	m.albedo_texture = n
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(1.0, 0.25, 1.0) / scale
	return m


# --- bridges -----------------------------------------------------------------------

## A trestle: planks across three girders, kerb beams with leaning posts and a slack cable, and
## braced timber towers every ten metres or so down to the floor of the gorge.
func _bridge(d: Dictionary) -> void:
	var a: Vector3 = d.a
	var b: Vector3 = d.b
	var width: float = d.width + 1.6
	var length := a.distance_to(b)
	var fwd := (b - a) / length
	var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
	var up := right.cross(fwd).normalized()
	var basis := Basis(right, up, -fwd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var on := func(s: float, x: float, y: float) -> Vector3: return a + fwd * s + right * x + up * y
	# Planks, no two quite alike; the collider under them is one smooth slab.
	var s := 0.2
	while s < length - 0.2:
		var w := rng.randf_range(0.42, 0.6)
		var tilt := Basis(up, rng.randf_range(-0.012, 0.012))
		_kit.box("plank", Transform3D(tilt * basis, on.call(s + w * 0.5, rng.randf_range(-0.18, 0.18), 0.0 - rng.randf() * 0.025)), Vector3(width + rng.randf_range(-0.2, 0.3), 0.12, w - 0.035))
		s += w
	for x in [-width * 0.36, 0.0, width * 0.36]:
		_kit.box("beam", Transform3D(basis, on.call(length * 0.5, x, -0.52)), Vector3(0.5, 0.8, length))
	for side in [-1.0, 1.0]:
		_kit.box("beam", Transform3D(basis, on.call(length * 0.5, side * width * 0.5, 0.16)), Vector3(0.34, 0.36, length))
		var tops: Array[Vector3] = []
		var k := 1.0
		while k < length:
			var foot: Vector3 = on.call(k, side * (width * 0.5 + 0.1), -0.3)
			var top: Vector3 = foot + up * 1.65 + right * side * rng.randf_range(0.0, 0.18) + fwd * rng.randf_range(-0.12, 0.12)
			_kit.tube("beam", foot, top, 0.11)
			tops.append(top - up * 0.15)
			k += 4.0
		for i in tops.size() - 1:
			var sag: Vector3 = (tops[i] + tops[i + 1]) * 0.5 - Vector3.UP * 0.3
			_kit.tube("iron", tops[i], sag, 0.035)
			_kit.tube("iron", sag, tops[i + 1], 0.035)
	# Towers.
	var bays := maxi(int(round(length / 11.0)), 2)
	for i in range(1, bays):
		var legs: Array = []
		for side in [-1.0, 1.0]:
			var head: Vector3 = on.call(length * i / bays, side * width * 0.42, -0.9)
			var drop := maxf(head.y - terrain.height_at(head.x, head.z), 1.0)
			var toe: Vector3 = head + right * side * drop * 0.13
			toe.y = minf(terrain.height_at(toe.x, toe.z), head.y - 1.0) - 1.0
			_kit.tube("beam", head, toe, 0.3)
			legs.append([head, toe])
		var deep: float = maxf(legs[0][0].y - legs[0][1].y, legs[1][0].y - legs[1][1].y)
		var tiers := maxi(int(deep / 8.0), 1)
		_kit.tube("beam", legs[0][0], legs[1][0], 0.26)
		for t in tiers:
			var u0 := float(t) / tiers
			var u1 := float(t + 1) / tiers
			var l0: Vector3 = legs[0][0].lerp(legs[0][1], u0)
			var l1: Vector3 = legs[0][0].lerp(legs[0][1], u1)
			var r0: Vector3 = legs[1][0].lerp(legs[1][1], u0)
			var r1: Vector3 = legs[1][0].lerp(legs[1][1], u1)
			_kit.tube("beam", l0, r1, 0.13)
			_kit.tube("beam", r0, l1, 0.13)
			_kit.tube("beam", l1, r1, 0.17)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("sound", "metal")
	add_child(body)
	_slab(body, Transform3D(basis, on.call(length * 0.5, 0.0, -0.5)), Vector3(width, 1.0, length))
	for side in [-1.0, 1.0]:
		_slab(body, Transform3D(basis, on.call(length * 0.5, side * width * 0.5, 0.0)), Vector3(0.36, 0.68, length))
	# A brazier at each corner: you can see the way onto it from a long way off.
	for k in [-3.0, length + 3.0]:
		for side in [-1.0, 1.0]:
			var p: Vector3 = on.call(k, side * (width * 0.5 + 1.9), 0.0)
			p.y = maxf(terrain.height_at(p.x, p.z), p.y - 1.5)
			_kit.tube("iron", p - Vector3.UP, p + Vector3.UP * 2.0, 0.08)
			_kit.cyl("iron", Transform3D(Basis(), p + Vector3.UP * 2.1), 0.26, 0.4, 0.42)
			_fire(p + Vector3.UP * 2.3, 0.5, 2.6, 12.0)


## A natural arch: the rock the gorge never cut through. A worn, dusty top with crumbling lips,
## thin in the middle and spreading into the walls at both ends.
func _arch(d: Dictionary) -> void:
	var a: Vector3 = d.a
	var b: Vector3 = d.b
	var length := a.distance_to(b)
	var fwd := (b - a) / length
	var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
	var up := right.cross(fwd).normalized()
	var half: float = d.width * 0.5
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.11
	noise.fractal_octaves = 4
	const TOP := 13
	const UNDER := 19
	var around := TOP + UNDER
	var over := 6.0   # how far it runs on into the ground at each end
	var steps := int((length + over * 2.0) / 1.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps + 1:
		var s := -over + (length + over * 2.0) * i / steps
		var e := clampf(absf(s / length * 2.0 - 1.0), 0.0, 1.25)
		# Past the walls it narrows, so its ends are buried in them.
		var wide := (half + 1.4) * (1.0 - 0.45 * smoothstep(0.0, over, maxf(-s, s - length)))
		var thick := 3.6 + 15.0 * pow(minf(e, 1.0), 2.6)
		for k in around:
			var x: float
			var y: float
			if k < TOP:
				x = lerpf(-1.0, 1.0, float(k) / (TOP - 1)) * wide
				var lip := smoothstep(half - 0.6, half + 0.7, absf(x))
				var p := a + fwd * s + right * x
				y = lip * (0.35 + 0.8 * absf(noise.get_noise_2d(p.x * 3.0, p.z * 3.0))) + noise.get_noise_2d(p.x * 4.0, p.z * 4.0) * 0.07 - 0.03
				# Slip under the trail at each end.
				y -= smoothstep(length * 0.5 - 1.0, length * 0.5 + 5.0, absf(s - length * 0.5)) * 1.6
			else:
				var t := PI * float(k - TOP + 1) / (UNDER + 1)
				x = cos(t) * wide * (1.0 + 0.12 * sin(t))
				y = -pow(sin(t), 0.7) * thick
				var q := a + fwd * s + right * x + up * y
				var bite := noise.get_noise_3dv(q) * 2.6 * sin(t)
				x += cos(t) * bite * 1.6
				y -= bite
			st.add_vertex(a + fwd * s + right * x + up * y)
	for i in steps:
		for k in around:
			var p0 := i * around + k
			var p1 := i * around + (k + 1) % around
			for v in [p0, p0 + around, p1, p1, p0 + around, p1 + around]:
				st.add_index(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Arch"
	mi.mesh = st.commit()
	mi.material_override = Scenery.lichen_rock(terrain.snowline, 0.1) if terrain.growth_image else get_parent()._pbr("rock_boulder_cracked", 7.0, WorldEnv._color(race.track.env, "rock_tint", Color.WHITE))
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("sound", "rock")
	add_child(body)
	var basis := Basis(right, up, -fwd)
	_slab(body, Transform3D(basis, a + fwd * length * 0.5 - up * 0.53), Vector3(d.width + 2.0, 1.0, length))
	for side in [-1.0, 1.0]:
		_slab(body, Transform3D(basis, a + fwd * length * 0.5 + right * side * (half + 0.9)), Vector3(0.9, 1.0, length))


func _slab(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = xf
	body.add_child(cs)


## Marker posts on the lip of every long drop, so the edge can be read at speed.
func _stakes(list: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for q in list:
		var p := Vector3(q[0], q[1], q[2])
		var top := p + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(1.05, 1.3), rng.randf_range(-0.12, 0.12))
		_kit.tube("stake", p - Vector3.UP * 0.4, top, 0.055)
		_kit.tube("marker", p.lerp(top, 0.68), p.lerp(top, 0.95), 0.075)


# --- the ibex ----------------------------------------------------------------------

## The effigy the festival is named for: an ibex's head on a tall timber pyramid, its horns
## sweeping up and back, all of it on fire. About 45 m to the top of the horns.
const BIG := 1.5
func _ibex(f: Festival) -> void:
	var side := -float(f.cfg.get("stage_side", -1))
	var s := 112.0
	var foot := f._at(s, side * (f.half + 40.0))
	# Facing back down the straight at the grid, turned a little toward the road.
	var ahead := f._basis(s)
	var face := (ahead.z - ahead.x * side * 0.45).normalized()   # +z is back toward the grid
	var right := Vector3.UP.cross(face).normalized()
	var at := func(x: float, y: float, z: float) -> Vector3: return foot + (right * x + Vector3.UP * y + face * z) * BIG
	var log := func(a: Vector3, b: Vector3, r: float) -> void: _kit.tube("ember", a, b, r * BIG)
	# Pyramid of logs.
	var corners := [[-1, -1], [1, -1], [1, 1], [-1, 1]]
	for tier in 5:
		var y0 := tier * 2.4
		var r0 := 7.0 - tier * 1.0
		var r1 := r0 - 1.0
		for k in 4:
			var p: Array = corners[k]
			var q: Array = corners[(k + 1) % 4]
			log.call(at.call(p[0] * r0, y0, p[1] * r0), at.call(p[0] * r1, y0 + 2.4, p[1] * r1), 0.3)
			log.call(at.call(p[0] * r0, y0, p[1] * r0), at.call(q[0] * r0, y0, q[1] * r0), 0.24)
			log.call(at.call(p[0] * r0, y0, p[1] * r0), at.call(q[0] * r1, y0 + 2.4, q[1] * r1), 0.15)
			log.call(at.call(q[0] * r0, y0, q[1] * r0), at.call(p[0] * r1, y0 + 2.4, p[1] * r1), 0.15)
	# Neck and skull: ribs of a long wedge, broad at the brow, narrow at the muzzle.
	var ring := func(c: Vector3, w: float, h: float) -> Array:
		var pts := []
		for k in 8:
			var a := TAU * k / 8.0 + TAU / 16.0
			pts.append(at.call(c.x + cos(a) * w, c.y + sin(a) * h, c.z))
		return pts
	var ribs := [ring.call(Vector3(0, 14.2, -2.6), 1.9, 2.2), ring.call(Vector3(0, 17.4, -1.6), 2.5, 2.7), ring.call(Vector3(0, 18.0, 0.6), 2.7, 2.5),
		ring.call(Vector3(0, 16.6, 3.2), 1.9, 1.9), ring.call(Vector3(0, 14.9, 5.6), 1.35, 1.35), ring.call(Vector3(0, 13.7, 7.2), 1.1, 0.95)]
	for r in ribs.size():
		for k in 8:
			log.call(ribs[r][k], ribs[r][(k + 1) % 8], 0.17)
			if r + 1 < ribs.size():
				log.call(ribs[r][k], ribs[r + 1][k], 0.2)
				if (r + k) % 2 == 0:
					log.call(ribs[r][k], ribs[r + 1][(k + 1) % 8], 0.11)
	for x in [-1.5, 0.0, 1.5]:
		log.call(at.call(x, 11.5, 0.0), at.call(x * 1.2, 15.5, -1.5), 0.34)
	# Beard, ears.
	for k in 5:
		log.call(at.call((k - 2) * 0.32, 13.0, 6.0 - k % 2 * 0.5), at.call((k - 2) * 0.2, 10.4 - (2 - absi(k - 2)) * 0.6, 6.4), 0.12)
	for sx in [-1.0, 1.0]:
		for k in 3:
			log.call(at.call(sx * 2.4, 18.4 - k * 0.35, -0.6), at.call(sx * 5.4, 17.5 - k * 0.15, -1.6 - k * 0.3), 0.15)
		# Horns: up out of the brow, back and outward in a long arc, knuckled along the front.
		var last := Vector3.ZERO
		var n := 26
		for k in n + 1:
			var u := float(k) / n
			var a := u * 2.75
			var p: Vector3 = at.call(sx * (1.3 + sin(u * 2.6) * 5.4 + u * 1.2), 19.6 + sin(a) * 10.0, 0.8 - (1.0 - cos(a)) * 5.0)
			var thick := lerpf(1.25, 0.22, pow(u, 0.9))
			if k > 0:
				log.call(last, p, thick)
				if k < n - 2:
					_kit.cball("ember", p, thick * 1.3 * BIG, Color.WHITE, Vector3.ONE, 6)
			last = p
			if k % 8 == 5:
				_fire(p + Vector3.UP * 0.3, 1.0 + thick * 0.5, 0.0, 0.0)
		# Eyes: two white-hot fires in the skull.
		_fire(at.call(sx * 1.5, 17.4, 3.0), 0.6, 0.0, 0.0)
	_blaze(at.call(0.0, 0.6, 0.0), 6.0 * BIG, 150)
	_blaze(at.call(0.0, 11.0, -1.5), 1.9 * BIG, 34)
	for h in [[4.0, 9.0, 70.0], [18.0, 6.0, 60.0]]:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.18)
		light.light_energy = h[1]
		light.omni_range = h[2]
		light.omni_attenuation = 1.2
		light.position = at.call(0.0, h[0], 7.0)
		add_child(light)
		_lights.append([light, h[1]])
	var body := StaticBody3D.new()
	body.set_meta("sound", "metal")
	add_child(body)
	_slab(body, Transform3D(Basis(right, Vector3.UP, face), foot + Vector3.UP * 6.0 * BIG), Vector3(13.0, 12.0, 13.0) * BIG)


func _fire(p: Vector3, size: float, energy: float, reach: float) -> void:
	var fire := Debris._fire_emitter(size)
	fire.position = p
	fire.visibility_range_end = 650.0
	add_child(fire)
	if energy > 0.0:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.55, 0.2)
		light.light_energy = energy
		light.omni_range = reach
		light.distance_fade_enabled = true
		light.distance_fade_begin = 180.0
		light.distance_fade_length = 60.0
		light.position = p + Vector3.UP * 0.5
		add_child(light)
		_lights.append([light, energy])


## A bonfire: tall tongues, and sparks carried up on the heat.
func _blaze(p: Vector3, radius: float, amount: int) -> void:
	var fire := Debris._fire_emitter(1.0)
	var m := fire.process_material as ParticleProcessMaterial
	m.emission_sphere_radius = radius
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 7.0
	fire.amount = amount
	fire.lifetime = 1.5
	fire.draw_pass_1 = FxLib.quad(3.4, "fire")
	fire.position = p
	fire.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 50, 40))
	add_child(fire)
	var sparks := Debris._fire_emitter(1.0)
	var sm := sparks.process_material as ParticleProcessMaterial
	sm.emission_sphere_radius = radius
	sm.spread = 28.0
	sm.initial_velocity_min = 5.0
	sm.initial_velocity_max = 13.0
	sm.gravity = Vector3(1.5, 1.0, 0.8)
	sm.turbulence_enabled = true
	sm.turbulence_noise_strength = 3.0
	sm.color_ramp = FxLib.ramp([Color(1, 0.8, 0.4, 1), Color(1, 0.4, 0.1, 1), Color(0.8, 0.1, 0.0, 0.0)], [0.0, 0.6, 1.0])
	sparks.amount = 120
	sparks.lifetime = 4.0
	sparks.draw_pass_1 = FxLib.quad(0.16, "fire")
	sparks.position = p
	sparks.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 90, 80))
	add_child(sparks)


# --- clouds ------------------------------------------------------------------------

func _cloud_sea(level: float, look: Dictionary) -> void:
	_sea = MeshInstance3D.new()
	_sea.name = "CloudSea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(11000, 11000)
	_sea.mesh = plane
	var az := deg_to_rad(float(look.get("sun_azimuth", -125.0)))
	var m := FxLib.shader("res://shaders/cloud_sea.gdshader", {"to_sun": Vector2(sin(az), cos(az))})
	for key in [["lit", "cloud_lit"], ["shade", "cloud_shade"], ["horizon", "horizon"]]:
		if look.has(key[1]):
			m.set_shader_parameter(key[0], WorldEnv._color(look, key[1], Color.WHITE))
	m.render_priority = -10   # drawn before dust and fire, which would vanish under it otherwise
	_sea.material_override = m
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.position.y = level
	add_child(_sea)


func _process(delta: float) -> void:
	_t += delta
	if _sea:
		var cam := get_viewport().get_camera_3d()
		if cam:
			_sea.global_position.x = cam.global_position.x
			_sea.global_position.z = cam.global_position.z
	for i in _lights.size():
		_lights[i][0].light_energy = _lights[i][1] * (0.85 + 0.12 * sin(_t * 9.0 + i * 2.1) + 0.1 * sin(_t * 23.0 + i))
