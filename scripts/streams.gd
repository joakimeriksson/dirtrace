class_name Streams
extends Node3D

## The mountain's streams: a ribbon of water down each course the baker traced (track.json,
## "streams"), white where it is steep, with mist hanging over the falls and the sound of it.

var race


func build(p_race) -> void:
	race = p_race
	name = "Streams"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mat := FxLib.shader("res://shaders/stream.gdshader")
	for s in race.track.info.get("streams", []):
		_ribbon(_finer(s), mat)
		_falls(s)
		_sound(s)
	_birdsong()


## The course in steps of half a metre, so the water can follow every ledge.
static func _finer(s: Array) -> Array:
	var out := []
	for i in s.size() - 1:
		for k in 4:
			var f := k / 4.0
			var p := []
			for c in 4:
				p.append(lerpf(s[i][c], s[i + 1][c], f))
			out.append(p)
	out.append(s[-1])
	return out


func _sound(s: Array) -> void:
	if not race is Race:
		return
	var ford: Vector3
	var best := INF
	var deepest := 0.0
	var fall := Vector3.ZERO
	for i in s.size():
		var p := Vector3(s[i][0], s[i][1], s[i][2])
		var line: Track.Line = race.track.main
		for q in range(0, line.size(), 6):
			var d := p.distance_to(line.points[q])
			if d < best:
				best = d
				ford = p
		if i >= 5 and s[i - 5][1] - s[i][1] > deepest and best < 70.0:
			deepest = s[i - 5][1] - s[i][1]
			fall = p
	_play(ford, "stream", "River", -4.0, 9.0, 130.0)
	if deepest > 12.0:
		_play(fall, "waterfall", "Plunge falls", -5.0, 14.0, 190.0)


## Birds in the woods and over the meadows, a long way apart.
func _birdsong() -> void:
	if not race is Race:
		return
	var line: Track.Line = race.track.main
	var last := -10000
	for i in range(0, line.size(), 5):
		if i - last < 260:
			continue
		for side in [-1.0, 1.0]:
			var p: Vector3 = line.points[i] + line.rights[i] * side * (line.width[i] * 0.5 + 9.0)
			if i != last and race.terrain.growth_at(p.x, p.z).g > 0.4:
				p.y = race.terrain.height_at(p.x, p.z) + 7.0
				_play(p, "birds", "Meadow", -8.0, 14.0, 170.0)
				last = i


func _play(at: Vector3, generator: String, preset: String, db: float, unit: float, reach: float) -> void:
	var sound := RoadsideSound.make(race, at, generator, preset, db, unit, reach)
	if sound:
		add_child(sound)


func _ribbon(s: Array, mat: Material) -> void:
	const ACROSS := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var down := 0.0
	for i in s.size():
		var p := Vector3(s[i][0], s[i][1], s[i][2])
		var a := Vector3(s[maxi(i - 1, 0)][0], s[maxi(i - 1, 0)][1], s[maxi(i - 1, 0)][2])
		var b := Vector3(s[mini(i + 1, s.size() - 1)][0], s[mini(i + 1, s.size() - 1)][1], s[mini(i + 1, s.size() - 1)][2])
		var way := (b - a).normalized()
		var side := Vector3(-way.z, 0.0, way.x).normalized()
		var wide: float = s[i][3] + 0.5
		if i > 0:
			down += p.distance_to(Vector3(s[i - 1][0], s[i - 1][1], s[i - 1][2]))
		var steep := smoothstep(0.12, 0.75, -way.y)
		var falls := smoothstep(0.3, 0.6, -way.y)
		for k in ACROSS + 1:
			var u := float(k) / ACROSS
			st.set_color(Color(steep, 0, 0))
			st.set_uv(Vector2(u, down))
			st.set_normal(side.cross(way).normalized())
			st.set_tangent(Plane(side, 1.0))
			var v := p + side * (u * 2.0 - 1.0) * wide + Vector3.UP * (0.06 * sin(u * PI))
			if falls > 0.0:
				v.y = lerpf(v.y, race.terrain.height_at(v.x, v.z) + 0.5 + 0.4 * sin(u * PI), falls)
			st.add_vertex(v)
	for i in s.size() - 1:
		for k in ACROSS:
			var p := i * (ACROSS + 1) + k
			var q := p + ACROSS + 1
			for x in [p, p + 1, q, p + 1, q + 1, q]:
				st.add_index(x)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Mist where the water falls furthest, one cloud per 25 m of stream at most.
func _falls(s: Array) -> void:
	var last := -100
	var best := 0.0
	var at := s.size() / 2
	for i in range(3, s.size()):
		var drop: float = s[i - 3][1] - s[i][1]
		if drop > best:
			best = drop
			at = i
		if drop < 5.0 or i - last < 12:
			continue
		last = i
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(2.0, 1.5, 2.0)
		m.direction = Vector3.UP
		m.spread = 60.0
		m.initial_velocity_min = 0.6
		m.initial_velocity_max = 2.2
		m.gravity = Vector3(0.5, -0.3, 0.3)
		m.scale_curve = FxLib.grow_curve(0.6, 2.2)
		m.angle_max = 360.0
		m.color = Color(0.86, 0.9, 0.95)
		m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.0)], [0.0, 0.3, 1.0])
		var e := GPUParticles3D.new()
		e.amount = 26
		e.lifetime = 3.2
		e.preprocess = 3.2
		e.process_material = m
		e.draw_pass_1 = FxLib.quad(3.0, "dust")
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.visibility_aabb = AABB(Vector3(-12, -6, -12), Vector3(24, 24, 24))
		e.visibility_range_end = 380.0
		e.position = Vector3(s[i][0], s[i][1] + 0.8, s[i][2])
		add_child(e)
