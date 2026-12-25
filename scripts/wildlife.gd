class_name Wildlife
extends Node3D

## Who lives on the mountain: herds of ibex grazing beside the trail, that lift their heads and
## bound away when a vehicle comes near, and eagles turning overhead. Nothing here collides, and
## a herd never runs across the trail. A herd that has fled is back on its spot next lap.

const HERDS := 7
const WARY := 50.0        ## metres at which they bolt
const AWAY := 58.0        ## how far they run

var race
var terrain: Terrain
var _herds: Array = []    ## [{at, away, state, wait, goats: [{node, mesh, home, to, u, speed, stride, lag}]}]
var _birds: Array = []    ## [{node, wings, centre, radius, turn, rate}]
var _t := 0.0


func build(p_race) -> void:
	race = p_race
	terrain = race.terrain
	name = "Wildlife"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var scene := load("res://models/wildlife/ibex.glb") as PackedScene
	var model := scene.instantiate()
	var mesh: Mesh = (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ibex.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var line: Track.Line = race.track.main
	var i := int(line.size() * 0.045)
	while i < line.size() * 0.97 and _herds.size() < HERDS:
		var placed := false
		for side in ([1.0, -1.0] if rng.randf() < 0.5 else [-1.0, 1.0]):
			if not placed and _room(line, i, side):
				_herd(line, i, side, mesh, mat, rng)
				placed = true
		i += int(line.size() * 0.085) if placed else 9
	for k in 5:
		_eagle(line, int(line.size() * [0.1, 0.3, 0.52, 0.7, 0.9][k]), rng)


## Is there open, climbable ground on this side, all the way out to where they would run?
func _room(line: Track.Line, i: int, side: float) -> bool:
	var last := line.points[i].y
	for d in range(0, 80, 8):
		var p: Vector3 = line.points[i] + line.rights[i] * side * (line.width[i] * 0.5 + 6.0 + d)
		var h := terrain.height_at(p.x, p.z)
		var g := terrain.growth_at(p.x, p.z)
		if absf(h - last) > 7.5 or terrain.splat_at(p.x, p.z).r > 0.33 or terrain.in_water(Vector3(p.x, h, p.z)):
			return false
		if d < 20 and (g.g > 0.5 or g.r + g.b < 0.12):
			return false
		last = h
	return true


func _herd(line: Track.Line, i: int, side: float, mesh: Mesh, mat: Material, rng: RandomNumberGenerator) -> void:
	var out := line.rights[i] * side
	var way := line.tangents[i]
	var at := line.points[i] + out * (line.width[i] * 0.5 + 12.0)
	var goats := []
	for k in rng.randi_range(5, 8):
		var home := at + out * rng.randf_range(-3.0, 9.0) + way * rng.randf_range(-11.0, 11.0)
		home.y = terrain.height_at(home.x, home.z)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.visibility_range_end = 260.0
		mi.extra_cull_margin = 1.0
		mi.set_instance_shader_parameter("tone", rng.randf_range(0.75, 1.25))
		var size := rng.randf_range(0.62, 1.12)
		mi.scale = Vector3.ONE * size
		var node := Node3D.new()
		node.position = home
		node.rotation.y = rng.randf() * TAU
		node.add_child(mi)
		add_child(node)
		goats.append({"node": node, "mesh": mi, "home": home, "yaw": node.rotation.y, "size": size, "u": 0.0, "speed": rng.randf_range(9.0, 12.5),
			"lag": rng.randf_range(0.0, 0.5), "stride": rng.randf(), "nod": rng.randf() * TAU,
			"to": home + out * AWAY * rng.randf_range(0.8, 1.05) + way * rng.randf_range(6.0, 26.0)})
	_herds.append({"at": at, "goats": goats, "fled": false, "t": 0.0})


## Broad wings with fingered tips, on a long slow circle.
func _eagle(line: Track.Line, i: int, rng: RandomNumberGenerator) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.17, 0.12, 0.08)
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bird := Node3D.new()
	var body := MeshInstance3D.new()
	var bm := CapsuleMesh.new()
	bm.radius = 0.11
	bm.height = 0.85
	body.mesh = bm
	body.rotation.x = PI / 2.0
	body.material_override = mat
	bird.add_child(body)
	var wings := []
	for s in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lead := [Vector3(0.05, 0, -0.22), Vector3(0.55, 0.05, -0.33), Vector3(0.95, 0.06, -0.22)]
		var trail := [Vector3(0.05, 0, 0.24), Vector3(0.55, 0.03, 0.22), Vector3(0.92, 0.05, 0.16)]
		var tris := []
		for k in 2:
			tris.append_array([lead[k], lead[k + 1], trail[k], lead[k + 1], trail[k + 1], trail[k]])
		for f in 5:
			var root: Vector3 = lead[2].lerp(trail[2], (f + 0.5) / 5.0)
			var a := lerpf(-0.45, 0.55, f / 4.0)
			var tip := root + Vector3(cos(a), 0.16, sin(a)) * (0.5 - absf(f - 1.5) * 0.06)
			tris.append_array([root + Vector3(0, 0, -0.045), tip, root + Vector3(0, 0, 0.045)])
		for v in tris:
			st.add_vertex(Vector3(v.x * s, v.y, v.z))
		st.generate_normals()
		var w := MeshInstance3D.new()
		w.mesh = st.commit()
		w.material_override = mat
		bird.add_child(w)
		wings.append(w)
	var tail := MeshInstance3D.new()
	var tm := PrismMesh.new()
	tm.size = Vector3(0.42, 0.42, 0.02)
	tail.mesh = tm
	tail.rotation.x = -PI / 2.0
	tail.position = Vector3(0, 0, 0.5)
	tail.material_override = mat
	bird.add_child(tail)
	bird.scale = Vector3.ONE * 1.5
	add_child(bird)
	var p := line.points[i]
	_birds.append({"node": bird, "wings": wings, "centre": p + Vector3.UP * rng.randf_range(24.0, 38.0), "radius": rng.randf_range(26.0, 44.0), "turn": rng.randf() * TAU, "rate": rng.randf_range(0.2, 0.3), "flap": rng.randf() * 9.0})


func _process(delta: float) -> void:
	_t += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	for b in _birds:
		b.turn += delta * b.rate
		var a: float = b.turn
		b.node.position = b.centre + Vector3(cos(a) * b.radius, sin(a * 0.7) * 4.0, sin(a) * b.radius)
		b.node.basis = Basis(Vector3.UP, -a + PI) * Basis(Vector3(0, 0, 1), -0.35) * Basis.from_scale(Vector3.ONE * 1.5)
		# Mostly gliding, with a few strokes now and then.
		var beat := smoothstep(0.55, 0.9, sin(_t * 0.6 + b.flap)) * sin(_t * 9.0) * 0.45 + 0.1
		b.wings[0].rotation.z = -beat
		b.wings[1].rotation.z = beat
	for h in _herds:
		var far: float = eye.distance_to(h.at)
		var seen := far < 280.0
		for g in h.goats:
			g.node.visible = seen
		if not seen:
			if h.fled:
				h.fled = false
				for g in h.goats:
					g.u = 0.0
					g.node.position = g.home
					g.node.rotation = Vector3(0, g.yaw, 0)
			continue
		if not h.fled:
			var close := far < WARY * 0.8
			if race.get("vehicles") != null:
				close = false
				for v in race.vehicles:
					if is_instance_valid(v) and v.linear_velocity.length() > 4.0 and v.global_position.distance_to(h.at) < WARY:
						close = true
			if close:
				h.fled = true
				h.t = 0.0
		else:
			h.t += delta
		for g in h.goats:
			_goat(h, g, delta)


func _goat(h: Dictionary, g: Dictionary, delta: float) -> void:
	var node: Node3D = g.node
	var mi: MeshInstance3D = g.mesh
	var run := 0.0
	if h.fled and h.t > g.lag and g.u < 1.0:
		var long: float = g.home.distance_to(g.to)
		run = minf((h.t - g.lag) * 3.0, 1.0) * clampf((1.0 - g.u) * 7.0, 0.25, 1.0)
		g.u = minf(g.u + delta * g.speed * run / long, 1.0)
		var p: Vector3 = g.home.lerp(g.to, g.u)
		p += (g.to - g.home).cross(Vector3.UP).normalized() * sin(g.u * 9.0 + g.nod) * 1.6 * g.u * (1.0 - g.u) * 4.0
		p.y = terrain.height_at(p.x, p.z)
		var way: Vector3 = p - node.position
		g.stride += delta * 2.3 * run / maxf(g.size, 0.7)
		if way.length() > 0.001:
			var yaw := atan2(-way.x, -way.z)
			node.rotation.y = lerp_angle(node.rotation.y, yaw, minf(delta * 9.0, 1.0))
			node.rotation.x = lerpf(node.rotation.x, clampf(atan2(way.y, Vector2(way.x, way.z).length()), -0.6, 0.6), minf(delta * 7.0, 1.0))
		node.position = p
		# Bounding: off the ground between strides, pitching with each leap.
		mi.position.y = absf(sin(g.stride * PI)) * 0.42 * run
		mi.rotation.x = cos(g.stride * TAU) * 0.16 * run
	else:
		mi.position.y = move_toward(mi.position.y, 0.0, delta * 2.0)
		# Grazing: nose down, now and then up for a look round.
		var graze := 0.0 if h.fled else 0.16 * smoothstep(-0.2, 0.5, sin(_t * 0.5 + g.nod))
		mi.rotation.x = lerpf(mi.rotation.x, -graze, minf(delta * 3.0, 1.0))
	mi.set_instance_shader_parameter("gait", run)
	mi.set_instance_shader_parameter("stride", fposmod(g.stride, 1.0))
