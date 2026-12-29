class_name Festival
extends Node3D

## The festival at the start line, in the spirit of MotorStorm's: a crowd pressed against the
## fences and packed onto scaffold grandstands, a truss stage with speaker stacks and sweeping
## searchlights, a camp of marquee tents and parked trucks behind them, tall flags, bunting
## across the road, oil-drum fires, coloured smoke, a tethered balloon overhead, and fireworks
## when the race starts and finishes.
##
## Everything stands on the flat ground the track baker leaves either side of the start
## straight (track.json "festival": where it is, plus the track's own theme: colours, balloon,
## how many fires, how strong the searchlights). Positions are given as `s` metres past the
## start line (negative: behind it, where the grid forms up) and `x` metres to the right of
## the road's centre, so the layout follows the road if it bends.
##
## The static parts are merged into one mesh (a surface per material) and the crowd is four
## MultiMeshes animated in a shader, so the whole festival is a few dozen draw calls.

const CLOSE := 38.0          ## metres within which spectators are drawn in full
const STENCIL := preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
const SHIRTS := [Color(0.85, 0.85, 0.8), Color(0.1, 0.1, 0.11), Color(0.55, 0.12, 0.1), Color(0.2, 0.3, 0.5), Color(0.75, 0.6, 0.2), Color(0.25, 0.4, 0.25), Color(0.5, 0.45, 0.4)]
const TRUCK_PAINT := [Color(0.72, 0.68, 0.58), Color(0.35, 0.2, 0.12), Color(0.3, 0.33, 0.25), Color(0.5, 0.5, 0.48), Color(0.55, 0.3, 0.1), Color(0.2, 0.25, 0.3)]

var race                 ## the Race, or anything with `track` and `terrain`
var track: Track
var terrain: Terrain
var cfg := {}
var half := 13.0         ## half the road's width at the line
var colors: Array[Color] = []
var excitement := 0.45   ## 0 calm .. 1 going wild; follows the cars and the fireworks
var rng := RandomNumberGenerator.new()

var _kit: Kit
var _body: StaticBody3D
var _people: Array = []      ## [Transform3D, Color(shirt, random), calm]
var _pocket_people: Array = []   ## per spectator spot out on the course, a list like _people
var _pocket_spots: Array = []    ## [Vector3]
var _flags: Array = []       ## [Transform3D, Color(colour, random)]
var _crowd_mat: ShaderMaterial
var _beams: Array = []       ## [pivot, phase, speed]
var _balloon: Node3D
var _balloon_home := Vector3.ZERO
var _line_pos := Vector3.ZERO
var _stage_pos := Vector3.ZERO
var _cheer := 0.0
var _t := 0.0


## Builds merged meshes: boxes, cylinders and tubes per material key, and flat-shaded coloured
## triangles for cloth, paint and people (keys starting "c_").
class Kit:
	var tools := {}
	var materials := {}

	func tool(key: String) -> SurfaceTool:
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		return tools[key]

	func box(key: String, xf: Transform3D, size: Vector3) -> void:
		var m := BoxMesh.new()
		m.size = size
		tool(key).append_from(m, 0, xf)

	func cyl(key: String, xf: Transform3D, radius: float, height: float, top := -1.0, sides := 10) -> void:
		var m := CylinderMesh.new()
		m.bottom_radius = radius
		m.top_radius = radius if top < 0.0 else top
		m.height = height
		m.radial_segments = sides
		m.rings = 1
		tool(key).append_from(m, 0, xf)

	func tube(key: String, a: Vector3, b: Vector3, radius: float) -> void:
		var d := b - a
		if d.length() < 0.01:
			return
		var y := d.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		cyl(key, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), radius, d.length(), -1.0, 6)

	func tri(key: String, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
		var st := tool(key)
		var n := (c - a).cross(b - a).normalized()
		for p in [a, b, c]:
			st.set_color(color)
			st.set_normal(n)
			st.add_vertex(p)

	func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
		tri(key, a, b, c, color)
		tri(key, a, c, d, color)

	## A primitive mesh (sphere, cylinder) placed at `xf`, in one vertex colour.
	func cmesh(key: String, m: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
		var arr := m.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var st := tool(key)
		var nb := xf.basis.inverse().transposed()
		for i in idx:
			st.set_color(color)
			st.set_normal((nb * n[i]).normalized())
			st.add_vertex(xf * v[i])

	## A tapered limb from `a` to `b`, radius r0 at a and r1 at b, flattened to `flat` front to back.
	func climb(key: String, a: Vector3, b: Vector3, r0: float, r1: float, color: Color, flat := 1.0, sides := 8) -> void:
		var d := b - a
		var y := d.normalized()
		var z := Vector3.BACK - y * y.dot(Vector3.BACK)
		z = z.normalized() if z.length() > 0.01 else Vector3.RIGHT.cross(y).normalized()
		var x := y.cross(z).normalized()
		var m := CylinderMesh.new()
		m.bottom_radius = r0
		m.top_radius = r1
		m.height = d.length()
		m.radial_segments = sides
		m.rings = 1
		cmesh(key, m, Transform3D(Basis(x, y, z * flat), (a + b) * 0.5), color)

	func cball(key: String, at: Vector3, radius: float, color: Color, scale := Vector3.ONE, segments := 10) -> void:
		var m := SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = segments
		m.rings = segments / 2 + 1
		cmesh(key, m, Transform3D(Basis.from_scale(scale), at), color)

	## A smooth limb or body through `rings`: [centre, half width, half depth, colour], capped.
	func loft(key: String, rings: Array, sides := 12) -> void:
		var st := tool(key)
		var pts := []
		for i in rings.size():
			var y: Vector3 = ((rings[mini(i + 1, rings.size() - 1)][0] as Vector3) - rings[maxi(i - 1, 0)][0]).normalized()
			var z := Vector3.BACK - y * y.dot(Vector3.BACK)
			z = z.normalized() if z.length() > 0.2 else (Vector3.UP - y * y.y).normalized()
			var x := y.cross(z)
			var row := []
			for k in sides:
				var a := TAU * k / sides
				var rx: float = rings[i][1]
				var rz: float = rings[i][2]
				row.append([rings[i][0] + x * cos(a) * rx + z * sin(a) * rz, (x * cos(a) / maxf(rx, 0.001) + z * sin(a) / maxf(rz, 0.001)).normalized()])
			pts.append(row)
		for i in rings.size() - 1:
			for k in sides:
				var j := (k + 1) % sides
				for q in [[i, k], [i, j], [i + 1, j], [i, k], [i + 1, j], [i + 1, k]]:
					st.set_color(rings[q[0]][3])
					st.set_normal(pts[q[0]][q[1]][1])
					st.add_vertex(pts[q[0]][q[1]][0])
		for e in [0, rings.size() - 1]:
			var n: Vector3 = (rings[e][0] - rings[1 if e == 0 else e - 1][0]).normalized()
			for k in sides:
				st.set_color(rings[e][3])
				st.set_normal(n)
				for v in [rings[e][0], pts[e][k][0], pts[e][(k + 1) % sides][0]]:
					st.add_vertex(v)

	## A coloured box, its faces wound to face outward.
	func cbox(key: String, xf: Transform3D, size: Vector3, color: Color) -> void:
		var h := size * 0.5
		var c: Array[Vector3] = []
		for i in 8:
			c.append(xf * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
		quad(key, c[0], c[2], c[3], c[1], color)   # -z
		quad(key, c[5], c[7], c[6], c[4], color)   # +z
		quad(key, c[4], c[6], c[2], c[0], color)   # -x
		quad(key, c[1], c[3], c[7], c[5], color)   # +x
		quad(key, c[2], c[6], c[7], c[3], color)   # +y
		quad(key, c[4], c[0], c[1], c[5], color)   # -y

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for key in tools:
			(tools[key] as SurfaceTool).commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, materials.get(key))
		return mesh


func build(p_race) -> void:
	race = p_race
	track = race.track
	terrain = race.terrain
	cfg = track.info.get("festival", {})
	if cfg.is_empty():
		return
	# Everything here is placed once or moved per frame, never per physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rng.seed = hash(track.id)
	half = track.main.width[_index(0.0)] * 0.5
	for c in cfg.get("colors", [[0.86, 0.42, 0.14], [0.95, 0.8, 0.25], [0.12, 0.11, 0.1], [0.9, 0.86, 0.75]]):
		colors.append(Color(c[0], c[1], c[2]))
	_line_pos = _at(0.0, 0.0)
	_kit = Kit.new()
	_materials()
	_body = StaticBody3D.new()
	_body.set_meta("sound", "metal")
	add_child(_body)
	var side := float(cfg.get("stage_side", -1))
	_fences()
	_crowd_strips()
	_stand(-50.0, side)
	_stand(-50.0, -side)
	_stand(45.0, -side)
	_stage(side)
	_camp(side)
	_flag_rows(side)
	_bunting(-62.0)
	_bunting(62.0)
	_fires()
	_pockets()
	var mi := MeshInstance3D.new()
	mi.name = "Structures"
	mi.mesh = _kit.commit()
	mi.visibility_range_end = 1500.0
	add_child(mi)
	_spawn_crowd(_people, "Crowd")
	for i in _pocket_people.size():
		_spawn_crowd(_pocket_people[i], "Spot%d_" % i)
	_spawn_flags()
	_build_balloon(-side)
	_flares()
	_sounds(side)


# --- where things go ---------------------------------------------------------------

func _index(s: float) -> int:
	return track.main.at(int(cfg.get("index", 0)) + roundi(s / track.step))


## The ground `s` metres past the start line and `x` metres right of the road's centre.
func _at(s: float, x: float, lift := 0.0) -> Vector3:
	var i := _index(s)
	var p := track.main.points[i] + track.main.rights[i] * x
	return Vector3(p.x, terrain.height_at(p.x, p.z) + lift, p.z)


## Upright basis at `s`: x across the road to the right, -z the way the race runs.
func _basis(s: float) -> Basis:
	var r := track.main.rights[_index(s)]
	return Basis(r, Vector3.UP, r.cross(Vector3.UP))


## Upright basis whose x points away from the road on the given side (+1 right, -1 left):
## for things built outward from the road, the same on both sides.
func _outward(s: float, side: float) -> Basis:
	var r := track.main.rights[_index(s)] * side
	return Basis(r, Vector3.UP, r.cross(Vector3.UP))


func _materials() -> void:
	var m := _kit.materials
	m["iron"] = VehicleMaterials._pbr("rusty_corrugated_iron", 3.0, Color.WHITE, 0.3)
	m["rust"] = VehicleMaterials._pbr("rusty_metal_02", 2.5, Color.WHITE, 0.4)
	m["plate"] = VehicleMaterials._pbr("metal_plate", 1.5, Color(0.7, 0.7, 0.68), 0.6)
	m["pole"] = VehicleMaterials._flat(Color(0.33, 0.32, 0.31), 0.7, 0.5)
	m["dark"] = VehicleMaterials._flat(Color(0.045, 0.045, 0.05), 0.2, 0.8)
	m["wood"] = VehicleMaterials._flat(Color(0.36, 0.28, 0.2), 0.0, 0.95)
	m["rubber"] = VehicleMaterials._flat(Color(0.035, 0.032, 0.03), 0.0, 0.93)
	var lamp := VehicleMaterials._flat(Color(1.0, 0.9, 0.7), 0.0, 0.3)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.85, 0.6)
	lamp.emission_energy_multiplier = 4.0 if cfg.get("glow", false) else 1.5
	m["lamp"] = lamp
	for key in ["c_cloth", "c_paint"]:
		var c := StandardMaterial3D.new()
		c.vertex_color_use_as_albedo = true
		c.vertex_color_is_srgb = true
		c.cull_mode = BaseMaterial3D.CULL_DISABLED
		c.roughness = 0.95 if key == "c_cloth" else 0.6
		c.metallic = 0.0 if key == "c_cloth" else 0.25
		if key == "c_cloth":
			c.backlight_enabled = true
			c.backlight = Color(0.3, 0.3, 0.3)
		m[key] = c
	_crowd_mat = ShaderMaterial.new()
	_crowd_mat.shader = load("res://shaders/crowd.gdshader")


func _collider(xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = xf
	_body.add_child(cs)


func _color(i: int) -> Color:
	return colors[posmod(i, colors.size())]


# --- the pieces ----------------------------------------------------------------------

## How far from the road's centre the fence stands at `s`: close by the line, opening out
## toward both ends so cars running wide out of the last corner have room.
func _fence_x(s: float) -> float:
	return half + 2.5 + maxf(absf(s) - 50.0, 0.0) * 0.2


## Corrugated-sheet fences along both edges of the road: they keep the cars out of the crowd.
func _fences() -> void:
	for side: float in [-1.0, 1.0]:
		var s := -112.0
		while s <= 112.0:
			if absf(s) > 5.0:   # the start gantry's containers stand here
				var a := _at(s - 1.2, side * _fence_x(s - 1.2), 0.62)
				var c := _at(s + 1.2, side * _fence_x(s + 1.2), 0.62)
				var along := (c - a).normalized()
				var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06))
				_kit.box("iron", Transform3D(Basis.looking_at(along, Vector3.UP) * tilt, (a + c) * 0.5), Vector3(0.07, 1.3, a.distance_to(c) + 0.05))
				if int(s / 2.4) % 2 == 0:
					_kit.tube("pole", c - Vector3.UP * 0.8, c + Vector3.UP * 0.9, 0.05)
			s += 2.4
		s = -108.0
		while s <= 108.0:
			if absf(s) > 8.0:
				var a := _at(s - 4.0, side * _fence_x(s - 4.0), 0.8)
				var c := _at(s + 4.0, side * _fence_x(s + 4.0), 0.8)
				_collider(Transform3D(Basis.looking_at((c - a).normalized(), Vector3.UP), (a + c) * 0.5), Vector3(0.5, 1.6, a.distance_to(c) + 0.4))
			s += 8.0


## People standing along both fences, thickest near the line, most of them watching the cars come.
func _crowd_strips() -> void:
	for side: float in [-1.0, 1.0]:
		for i in 170:
			var s := (rng.randf() + rng.randf() - 1.0) * 106.0
			if absf(s) < 6.0:
				continue
			var x: float = side * (_fence_x(s) + 0.9 + pow(rng.randf(), 1.6) * 5.5)
			var b := _basis(s)
			var look := (b.x * -side + b.z * 0.6).normalized()   # at the road, and up it toward the oncoming cars
			_person(_at(s, x), look, 0.5)


## A scaffold grandstand with a tin roof: five rows of planks, full of people.
func _stand(s0: float, side: float) -> void:
	var length := 36.0
	var rows := 5
	var b := _outward(s0, side)   # x away from the road, z along it
	var o := _at(s0, side * (half + 11.0))
	var xf := Transform3D(b, o)
	var top := 0.8 + (rows - 1) * 0.55
	for r in rows:
		var y := 0.8 + r * 0.55
		_kit.box("wood", xf * Transform3D(Basis(), Vector3(r * 0.9 + 0.45, y, 0.0)), Vector3(0.92, 0.08, length))
		var z := -length * 0.5 + 0.5
		while z < length * 0.5 - 0.3:
			if rng.randf() < 0.72:
				var look := (-b.x + b.z * rng.randf_range(-0.5, 0.9) * -side).normalized()
				_person(xf * Vector3(r * 0.9 + 0.45, y + 0.04, z), look, 0.25)
			z += rng.randf_range(0.6, 0.85)
	var depth := rows * 0.9
	var k := 0
	var z0 := -length * 0.5
	while z0 <= length * 0.5 + 0.01:
		# Front and back uprights, a brace between them, and the roof's rafter.
		var front := xf * Vector3(0.0, -0.3, z0)
		var back := xf * Vector3(depth, -0.3, z0)
		_kit.tube("pole", front, front + Vector3.UP * 1.1, 0.045)
		_kit.tube("pole", back, back + Vector3.UP * (top + 3.3), 0.05)
		_kit.tube("pole", front + Vector3.UP * 1.0, back + Vector3.UP * (top + 0.2), 0.04)
		if k % 2 == 0 and z0 + 4.0 <= length * 0.5 + 0.01:
			_kit.tube("pole", back + Vector3.UP * 0.4, xf * Vector3(depth, top, z0 + 4.0), 0.035)
		_kit.tube("pole", back + Vector3.UP * (top + 3.2), xf * Vector3(0.6, top + 2.5, z0), 0.04)
		z0 += 4.0
		k += 1
	_kit.tube("pole", xf * Vector3(depth, top + 1.1, -length * 0.5), xf * Vector3(depth, top + 1.1, length * 0.5), 0.04)
	var pitch := Basis(Vector3.BACK, 0.16)
	_kit.box("iron", xf * Transform3D(pitch, Vector3(depth * 0.5 + 0.2, top + 2.9, 0.0)), Vector3(depth + 0.6, 0.06, length + 0.6))
	# A banner along the back.
	var col := _color(int(s0) + int(side))
	_kit.quad("c_cloth", xf * Vector3(depth + 0.06, top + 0.3, -length * 0.5 + 1.0), xf * Vector3(depth + 0.06, top + 0.3, length * 0.5 - 1.0),
		xf * Vector3(depth + 0.06, top + 2.2, length * 0.5 - 1.0), xf * Vector3(depth + 0.06, top + 2.2, -length * 0.5 + 1.0), col)
	_collider(xf * Transform3D(Basis(), Vector3(depth * 0.5, 1.8, 0.0)), Vector3(depth, 3.6, length))


## The stage: a deck under a truss roof, a dark back wall with the festival's name, speaker
## stacks either side, searchlights on the roof, and its own crowd with their backs to the race.
func _stage(side: float) -> void:
	var s0 := 45.0
	var fwd := -_basis(s0).z
	var x_axis := fwd * side          # stage left-to-right, so that its front (-z) faces the road
	var b := Basis(x_axis, Vector3.UP, x_axis.cross(Vector3.UP))
	var o := _at(s0, side * (half + 38.0))
	var xf := Transform3D(b, o)
	_stage_pos = o
	var w := 20.0
	var d := 9.0
	var roof := 10.2
	_kit.box("plate", xf * Transform3D(Basis(), Vector3(0.0, 0.7, d * 0.5)), Vector3(w, 1.4, d))
	_kit.box("dark", xf * Transform3D(Basis(), Vector3(0.0, 5.2, d - 0.3)), Vector3(w - 2.0, 7.6, 0.3))
	for cx: float in [-w * 0.5, w * 0.5]:
		for cz: float in [0.3, d - 0.3]:
			_truss(xf * Vector3(cx, 0.0, cz), roof)
	for z: float in [0.3, d - 0.3]:
		for y: float in [roof - 0.5, roof]:
			_kit.tube("pole", xf * Vector3(-w * 0.5, y, z), xf * Vector3(w * 0.5, y, z), 0.07)
		var x := -w * 0.5
		while x < w * 0.5 - 0.1:
			_kit.tube("pole", xf * Vector3(x, roof - 0.5, z), xf * Vector3(x + 1.25, roof, z), 0.035)
			_kit.tube("pole", xf * Vector3(x + 1.25, roof, z), xf * Vector3(x + 2.5, roof - 0.5, z), 0.035)
			x += 2.5
	_kit.box("iron", xf * Transform3D(Basis(Vector3.RIGHT, 0.07), Vector3(0.0, roof + 0.35, d * 0.5)), Vector3(w + 1.5, 0.08, d + 2.0))
	# Lamps under the front of the roof, and a header in the festival's colours.
	for i in 9:
		_kit.box("lamp", xf * Transform3D(Basis(), Vector3(-w * 0.5 + 2.0 + i * 2.0, roof - 0.9, 0.2)), Vector3(0.5, 0.4, 0.4))
	_kit.quad("c_cloth", xf * Vector3(-w * 0.5, roof + 0.2, -0.1), xf * Vector3(w * 0.5, roof + 0.2, -0.1), xf * Vector3(w * 0.5, roof + 2.2, -0.1), xf * Vector3(-w * 0.5, roof + 2.2, -0.1), _color(0))
	# Speaker stacks.
	for sx: float in [-1.0, 1.0]:
		for level in 4:
			_kit.box("dark", xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 + 2.2), 0.85 + level * 1.65, 0.6)), Vector3(2.1, 1.6, 1.7))
			_kit.cyl("rubber", xf * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(sx * (w * 0.5 + 2.2), 0.85 + level * 1.65, -0.27)), 0.6, 0.06, -1.0, 14)
	_label(xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 6.4, d - 0.5)), Game.TITLE, 300, _color(0).lightened(0.25))
	_label(xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 3.6, d - 0.5)), String(cfg.get("name", track.name)).to_upper(), 150, Color(0.95, 0.9, 0.8))
	_label(xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, roof + 1.2, -0.16)), String(cfg.get("name", track.name)).to_upper() + "  ·  " + track.name.to_upper(), 85, Color(0.08, 0.06, 0.05))
	_collider(xf * Transform3D(Basis(), Vector3(0.0, 2.5, d * 0.5)), Vector3(w + 6.0, 5.0, d))
	# Searchlights on the roof corners.
	var strength := float(cfg.get("beams", 0.5))
	for i in 4:
		_beam(xf * Vector3(-w * 0.5 + i * w / 3.0, roof + 0.8, d * 0.5), _color(i).lerp(Color.WHITE, 0.45), strength, i)
	# The stage's own crowd, thickest at the front, watching the stage.
	for i in 150:
		var p := xf * Vector3(rng.randf_range(-12.0, 12.0), 0.0, -2.5 - pow(rng.randf(), 1.5) * 21.0)
		p.y = terrain.height_at(p.x, p.z)
		_person(p, (b.z + b.x * rng.randf_range(-0.3, 0.3)).normalized(), 0.3)
	for i in 6:
		_flags.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU), xf * Vector3((-1.0 if i < 3 else 1.0) * (w * 0.5 + 5.0 + (i % 3) * 2.2), 0.0, 2.0 + (i % 3) * 2.5)), _color(i)])


## A square scaffold tower from the ground at `foot` up to `height`.
func _truss(foot: Vector3, height: float) -> void:
	var r := 0.3
	var corners := [Vector3(-r, 0, -r), Vector3(r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, r)]
	for c in corners:
		_kit.tube("pole", foot + c - Vector3.UP * 0.3, foot + c + Vector3.UP * height, 0.045)
	var y := 0.6
	var flip := false
	while y < height - 0.2:
		for i in 4:
			var a: Vector3 = corners[i]
			var c: Vector3 = corners[(i + 1) % 4]
			_kit.tube("pole", foot + a + Vector3.UP * y, foot + c + Vector3.UP * (y + 1.2 if flip == (i % 2 == 0) else y), 0.025)
		y += 1.2
		flip = not flip


func _label(xf: Transform3D, text: String, size: int, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = STENCIL
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = color
	l.outline_size = 0
	l.double_sided = false
	l.transform = xf
	add_child(l)


## A searchlight: a faint cone of light that sweeps the sky.
func _beam(at: Vector3, color: Color, strength: float, i: int) -> void:
	var pivot := Node3D.new()
	pivot.position = at
	add_child(pivot)
	var cone := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.bottom_radius = 0.3
	m.top_radius = 5.5
	m.height = 150.0
	m.radial_segments = 12
	m.rings = 1
	m.cap_top = false
	m.cap_bottom = false
	cone.mesh = m
	cone.position = Vector3.UP * 75.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.07 * strength)
	mat.disable_fog = true
	cone.material_override = mat
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(cone)
	_beams.append([pivot, i * 1.7, 0.25 + 0.08 * i])


## The camp: marquee tents in rows, a striped big top, parked vans and trucks, light towers.
func _camp(stage_side: float) -> void:
	for side: float in [-1.0, 1.0]:
		for row in 4:
			var s := -104.0 + rng.randf_range(0.0, 5.0)
			while s < 105.0:
				var x: float = half + 27.0 + row * 11.0 + rng.randf_range(-2.0, 2.0)
				var on_stage: bool = side == stage_side and s > 14.0 and s < 80.0
				var on_stand: bool = row == 0 and ((absf(s + 50.0) < 21.0) or (side != stage_side and absf(s - 45.0) < 21.0))
				var big_top: bool = side == stage_side and absf(s + 62.0) < 16.0 and row < 2
				if not on_stage and not on_stand and not big_top and rng.randf() < 0.86:
					_marquee(_at(s, side * x), rng.randf() * TAU, rng.randf_range(3.8, 6.4), _color(rng.randi()) if rng.randf() < 0.6 else Color(0.88, 0.86, 0.8))
				s += rng.randf_range(8.0, 12.0)
		# Behind the tents: two rows of vans, campers and flatbeds, parked nose-in.
		for row2 in 2:
			var s2 := -106.0 + rng.randf_range(0.0, 4.0)
			while s2 < 107.0:
				if rng.randf() < 0.84:
					_truck(_at(s2, side * (half + 72.0 + row2 * 9.5 + rng.randf_range(-1.5, 1.5))), _outward(s2, side) * Basis(Vector3.UP, PI / 2.0 + rng.randf_range(-0.25, 0.25)), rng.randi() % 3)
				s2 += rng.randf_range(5.0, 8.5)
		for s3: float in [-88.0, 88.0]:
			_light_tower(_at(s3, side * (half + 21.0)))
	_big_top(_at(-62.0, stage_side * (half + 34.0)))


## A marquee: four poles and a pyramid roof with a valance.
func _marquee(o: Vector3, yaw: float, size: float, color: Color) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := 2.4
	var e := size * 0.5
	var corners: Array[Vector3] = []
	for i in 4:
		var c := o + b * Vector3(e if i == 1 or i == 2 else -e, 0.0, e if i >= 2 else -e)
		c.y = terrain.height_at(c.x, c.z)
		corners.append(c)
		_kit.tube("pole", c - Vector3.UP * 0.2, Vector3(c.x, o.y + h, c.z), 0.04)
	var apex := o + Vector3.UP * (h + size * 0.42)
	var dark := color.darkened(0.25)
	for i in 4:
		var a := Vector3(corners[i].x, o.y + h, corners[i].z)
		var c := Vector3(corners[(i + 1) % 4].x, o.y + h, corners[(i + 1) % 4].z)
		_kit.tri("c_cloth", a, c, apex, color if i % 2 == 0 else color.darkened(0.12))
		_kit.quad("c_cloth", a, c, c - Vector3.UP * 0.45, a - Vector3.UP * 0.45, dark)
	# Some have a back wall, and a table of crates under them.
	if rng.randf() < 0.5:
		var a := Vector3(corners[2].x, o.y + h, corners[2].z)
		var c := Vector3(corners[3].x, o.y + h, corners[3].z)
		_kit.quad("c_cloth", a, c, corners[3], corners[2], color.darkened(0.18))
	if rng.randf() < 0.6:
		_kit.box("wood", Transform3D(b, o + Vector3.UP * 0.45), Vector3(size * 0.5, 0.9, size * 0.3))


## The big top: a round striped tent with a flag on its centre pole.
func _big_top(o: Vector3) -> void:
	var radius := 10.0
	var wall := 3.2
	var peak := 10.5
	var n := 16
	_kit.tube("pole", o - Vector3.UP * 0.3, o + Vector3.UP * (peak + 3.0), 0.09)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := o + Vector3(cos(a0) * radius, wall, sin(a0) * radius)
		var p1 := o + Vector3(cos(a1) * radius, wall, sin(a1) * radius)
		var col := _color(0) if i % 2 == 0 else Color(0.9, 0.87, 0.78)
		_kit.tri("c_cloth", p0, p1, o + Vector3.UP * peak, col)
		if i % 4 != 0:   # every fourth panel is an open doorway
			var g0 := Vector3(p0.x, terrain.height_at(p0.x, p0.z), p0.z)
			var g1 := Vector3(p1.x, terrain.height_at(p1.x, p1.z), p1.z)
			_kit.quad("c_cloth", p0, p1, g1, g0, col.darkened(0.15))
		_kit.tube("pole", Vector3(p0.x, o.y - 0.2, p0.z), p0, 0.05)
	_flags.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU), o + Vector3.UP * (peak - 1.3)), _color(1)])


## A parked vehicle from boxes: 0 a van, 1 a camper, 2 a flatbed with a load.
func _truck(o: Vector3, b: Basis, kind: int) -> void:
	var paint: Color = TRUCK_PAINT[rng.randi() % TRUCK_PAINT.size()]
	var accent := _color(rng.randi())
	var xf := Transform3D(b, o)
	var length: float = [5.2, 7.6, 7.0][kind]
	var width := 2.3
	var wheel := 0.48
	if kind == 2:
		_kit.cbox("c_paint", xf * Transform3D(Basis(), Vector3(0.0, 1.75, -length * 0.5 + 1.1)), Vector3(width, 1.9, 2.2), paint)
		_kit.cbox("c_paint", xf * Transform3D(Basis(), Vector3(0.0, 1.1, 1.0)), Vector3(width, 0.25, length - 2.2), paint.darkened(0.3))
		_kit.box("rust", xf * Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.0, 1.85, 1.2)), Vector3(1.5, 1.2, 2.4))
	else:
		var tall: float = 2.1 if kind == 0 else 2.7
		_kit.cbox("c_paint", xf * Transform3D(Basis(), Vector3(0.0, 0.75 + tall * 0.5, 0.0)), Vector3(width, tall, length), paint)
		_kit.cbox("c_paint", xf * Transform3D(Basis(), Vector3(0.0, 0.75 + tall * 0.45, 0.0)), Vector3(width + 0.04, 0.35, length + 0.04), accent)
		_kit.box("dark", xf * Transform3D(Basis(), Vector3(0.0, 0.75 + tall * 0.72, -length * 0.5 - 0.01)), Vector3(width - 0.4, tall * 0.3, 0.06))
		if kind == 1:
			_kit.box("iron", xf * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(width * 0.5 + 1.2, 2.6, 0.5)), Vector3(2.6, 0.05, 4.0))   # awning
			_kit.tube("pole", xf * Vector3(width * 0.5 + 2.3, 0.0, -1.4), xf * Vector3(width * 0.5 + 2.3, 2.7, -1.4), 0.03)
			_kit.tube("pole", xf * Vector3(width * 0.5 + 2.3, 0.0, 2.4), xf * Vector3(width * 0.5 + 2.3, 2.7, 2.4), 0.03)
	for wz: float in [-length * 0.5 + 1.1, length * 0.5 - 1.2]:
		for wx: float in [-1.0, 1.0]:
			_kit.cyl("rubber", xf * Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(wx * (width * 0.5 - 0.1), wheel, wz)), wheel, 0.34, -1.0, 12)


## A scaffold mast with a cluster of floodlights.
func _light_tower(o: Vector3) -> void:
	_truss(o, 13.0)
	_kit.box("dark", Transform3D(Basis(), o + Vector3.UP * 13.5), Vector3(2.6, 1.3, 0.5))
	for i in 3:
		for j in 2:
			_kit.box("lamp", Transform3D(Basis(), o + Vector3((i - 1) * 0.8, 13.2 + j * 0.6, 0.27)), Vector3(0.6, 0.42, 0.1))
			_kit.box("lamp", Transform3D(Basis(), o + Vector3((i - 1) * 0.8, 13.2 + j * 0.6, -0.27)), Vector3(0.6, 0.42, 0.1))


## Spectator spots out on the course (placed by the baker at jumps, splashes and tight
## corners): a fence, a parked truck behind and a knot of people watching the road.
func _pockets() -> void:
	for spot in track.props.get("spectators", []):
		var c := Vector3(spot[0], terrain.height_at(spot[0], spot[2]), spot[2])
		var toward := Vector3(spot[5] - spot[0], 0.0, spot[6] - spot[2]).normalized()
		var along := toward.cross(Vector3.UP).normalized()
		var mid := c + toward * 4.0
		var x := -9.0
		while x < 9.0:
			var a := mid + along * x
			var b := mid + along * (x + 2.4)
			a.y = terrain.height_at(a.x, a.z) + 0.62
			b.y = terrain.height_at(b.x, b.z) + 0.62
			var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06))
			_kit.box("iron", Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP) * tilt, (a + b) * 0.5), Vector3(0.07, 1.3, a.distance_to(b) + 0.05))
			_kit.tube("pole", b - Vector3.UP * 0.8, b + Vector3.UP * 0.9, 0.05)
			x += 2.4
		var fence_y := terrain.height_at(mid.x, mid.z)
		_collider(Transform3D(Basis.looking_at(along, Vector3.UP), Vector3(mid.x, fence_y + 0.8, mid.z)), Vector3(0.5, 1.6, 18.4))
		var people := []
		var festival_people := _people
		_people = people
		for k in 28:
			var p := c + along * rng.randf_range(-8.0, 8.0) + toward * (2.6 - pow(rng.randf(), 1.4) * 5.0)
			p.y = terrain.height_at(p.x, p.z)
			_person(p, toward + along * rng.randf_range(-0.5, 0.5), 0.4)
		_people = festival_people
		_pocket_people.append(people)
		var back := c - toward * 8.0
		back.y = terrain.height_at(back.x, back.z)
		_truck(back, Basis.looking_at(along, Vector3.UP), rng.randi() % 3)
		_pocket_spots.append(c)


## The festival's noise, placed where it comes from so it pans and swoops (Doppler) as you go
## by: the grandstands and the crowd at the line, a diesel generator at two of the light towers,
## and each spectator spot out on the course. Only in a race, not behind the title screen.
func _sounds(side: float) -> void:
	if not (race is Race):
		return
	for s in [[_at(-50.0, -(half + 14.0), 3.0), 0.8, -12.0], [_at(-50.0, half + 14.0, 3.0), 0.8, -12.0],
			[_at(45.0, -side * (half + 14.0), 3.0), 0.8, -12.0], [_at(12.0, side * (half + 5.0), 1.5), 0.6, -15.0]]:
		_add_sound(RoadsideSound.make(race, s[0], "crowd", "Festival", s[2], 14.0, 260.0), s[1])
	for p in _pocket_spots:
		_add_sound(RoadsideSound.make(race, p + Vector3.UP * 1.5, "crowd", "Festival", -12.0, 10.0, 200.0), 0.35)
	for g in [_at(-88.0, side * (half + 21.0), 1.0), _at(88.0, -side * (half + 21.0), 1.0)]:
		var gen := RoadsideSound.make(race, g, "piston", "Diesel six", -16.0, 8.0, 160.0)
		if gen:
			gen.rpm = 0.22
			add_child(gen)


func _add_sound(s: RoadsideSound, size: float) -> void:
	if s:
		s.size = size
		add_child(s)


## Feather flags along both fences.
func _flag_rows(_stage_side: float) -> void:
	for side: float in [-1.0, 1.0]:
		var s := -104.0
		var i := 0
		while s <= 104.0:
			if absf(s) > 7.0:
				_flags.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _at(s, side * (_fence_x(s) + 0.8))), _color(i + (1 if side > 0.0 else 0))])
			s += 13.0
			i += 1


## A string of pennants across the road at `s`, between two tall poles.
func _bunting(s: float) -> void:
	var height := 9.5
	var a := _at(s, -(half + 3.0))
	var c := _at(s, half + 3.0)
	_kit.tube("pole", a - Vector3.UP * 0.3, a + Vector3.UP * height, 0.07)
	_kit.tube("pole", c - Vector3.UP * 0.3, c + Vector3.UP * height, 0.07)
	var top_a := a + Vector3.UP * height
	var top_c := c + Vector3.UP * height
	var along := -_basis(s).z
	var n := 34
	var prev := top_a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := top_a.lerp(top_c, t) - Vector3.UP * (4.0 * t * (1.0 - t) * 2.2)   # the rope sags
		_kit.tube("dark", prev, p, 0.015)
		var mid := (prev + p) * 0.5
		_kit.tri("c_cloth", prev, p, mid - Vector3.UP * 0.75 + along * rng.randf_range(-0.12, 0.12), _color(i))
		prev = p


## Oil-drum fires behind the fences.
func _fires() -> void:
	var n := int(cfg.get("fires", 4))
	var bright: float = 2.2 if cfg.get("glow", false) else 1.0
	for i in n:
		var s := lerpf(-92.0, 92.0, (i + 0.5) / n)
		var side := -1.0 if i % 2 == 0 else 1.0
		var o := _at(s, side * (half + 10.0))
		_kit.cyl("rust", Transform3D(Basis(), o + Vector3.UP * 0.45), 0.32, 0.9, -1.0, 10)
		var holder := Node3D.new()
		holder.position = o + Vector3.UP * 0.8
		add_child(holder)
		var fire := Debris._fire_emitter(0.5)
		fire.position = Vector3.ZERO
		holder.add_child(fire)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.55, 0.2)
		light.light_energy = 2.5 * bright
		light.omni_range = 11.0
		light.shadow_enabled = false
		light.position = Vector3.UP * 0.8
		holder.add_child(light)


## Coloured smoke flares either side of the start gantry.
func _flares() -> void:
	var list: Array = cfg.get("flares", [])
	for i in list.size():
		var c := Color(list[i][0], list[i][1], list[i][2])
		var m := ParticleProcessMaterial.new()
		m.direction = Vector3.UP
		m.spread = 12.0
		m.initial_velocity_min = 3.0
		m.initial_velocity_max = 5.5
		m.gravity = Vector3(1.2, 0.8, 0.4)
		m.damping_min = 0.4
		m.damping_max = 0.9
		m.scale_curve = FxLib.grow_curve(0.4, 3.6)
		m.angle_min = 0.0
		m.angle_max = 360.0
		m.color = c
		m.color_ramp = FxLib.ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)], [0.0, 0.1, 1.0])
		var p := GPUParticles3D.new()
		p.amount = 42
		p.lifetime = 5.0
		p.process_material = m
		p.draw_pass_1 = FxLib.quad(2.4, "dust")
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 60, 60))
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = _at(2.0, (-1.0 if i % 2 == 0 else 1.0) * (half + 7.5), 0.4)
		add_child(p)


# --- the crowd ---------------------------------------------------------------------------

## One more person, standing at `at` and facing along `look`. The higher `calm`, the more
## likely they stand with their hands down rather than in the air.
func _person(at: Vector3, look: Vector3, calm: float) -> void:
	look.y = 0.0
	var b := Basis.looking_at(look.normalized().rotated(Vector3.UP, rng.randf_range(-0.35, 0.35)), Vector3.UP)
	var k := rng.randf_range(0.9, 1.1)
	var shirt: Color = _color(rng.randi()) if rng.randf() < 0.4 else SHIRTS[rng.randi() % SHIRTS.size()]
	_people.append([Transform3D(b.scaled(Vector3(k, k * rng.randf_range(0.95, 1.05), k)), at), Color(shirt.r, shirt.g, shirt.b, rng.randf()), calm])


## A spectator, feet at the origin, facing -z: shaped torso and hips, bent arms and legs, hands,
## shoes, a head with a face. Poses: 0 both arms up, 1 a fist in the air, 2 hands down holding
## a can, 3 clapping overhead. Heads: 0 short hair, 1 cap and sunglasses, 2 long hair.
## Vertex colour alpha is a code the crowd shader turns into this figure's own colours:
## 1 shirt, 0.875 cap, 0.75 hair, 0.5 skin, 0.25 trousers, 0 as given.
func _person_mesh(pose: int, head: int) -> ArrayMesh:
	var k := Kit.new()
	k.materials["c_p"] = _crowd_mat
	var shirt := Color(1, 1, 1, 1.0)
	var cap := Color(1, 1, 1, 0.875)
	var hair := Color(1, 1, 1, 0.75)
	var skin := Color(1, 1, 1, 0.5)
	var pants := Color(1, 1, 1, 0.25)
	var shoe := Color(0.07, 0.06, 0.05, 0.0)
	var dark := Color(0.03, 0.03, 0.035, 0.0)
	# Legs: hip, a slightly bent knee, ankle; boots.
	for sx: float in [-1.0, 1.0]:
		var hip := Vector3(sx * 0.1, 0.93, 0.0)
		var knee := Vector3(sx * 0.11, 0.5, -0.03)
		var ankle := Vector3(sx * 0.11, 0.09, 0.0)
		k.climb("c_p", hip, knee, 0.085, 0.065, pants)
		k.climb("c_p", knee, ankle, 0.065, 0.05, pants)
		k.cbox("c_p", Transform3D(Basis(), Vector3(sx * 0.11, 0.05, -0.04)), Vector3(0.11, 0.1, 0.25), shoe)
	# Hips, torso (wide at the shoulders, narrow at the waist), neck.
	k.climb("c_p", Vector3(0, 0.86, 0), Vector3(0, 1.02, 0), 0.17, 0.16, pants, 0.62)
	k.climb("c_p", Vector3(0, 1.0, 0), Vector3(0, 1.44, 0), 0.165, 0.215, shirt, 0.6, 10)
	k.cball("c_p", Vector3(0, 1.43, 0), 0.2, shirt, Vector3(1.05, 0.38, 0.62))   # shoulders
	k.climb("c_p", Vector3(0, 1.44, 0), Vector3(0, 1.55, 0), 0.05, 0.045, skin)
	# Head: skull, nose, ears; then hair, a cap, or long hair.
	var hc := Vector3(0, 1.66, 0)
	k.cball("c_p", hc, 0.11, skin, Vector3(0.9, 1.08, 1.0))
	k.cbox("c_p", Transform3D(Basis(), hc + Vector3(0, -0.01, -0.105)), Vector3(0.03, 0.045, 0.04), skin)
	for sx: float in [-1.0, 1.0]:
		k.cball("c_p", hc + Vector3(sx * 0.1, 0.0, 0.0), 0.025, skin, Vector3(0.6, 1.0, 1.0), 6)
	match head:
		0:
			k.cball("c_p", hc + Vector3(0, 0.035, 0.012), 0.112, hair, Vector3(0.94, 0.86, 1.03))
		1:
			k.cball("c_p", hc + Vector3(0, 0.05, 0.0), 0.115, cap, Vector3(0.95, 0.72, 1.02))
			k.cbox("c_p", Transform3D(Basis(Vector3.RIGHT, 0.12), hc + Vector3(0, 0.055, -0.15)), Vector3(0.19, 0.015, 0.12), cap)
			k.cbox("c_p", Transform3D(Basis(), hc + Vector3(0, 0.01, -0.1)), Vector3(0.17, 0.035, 0.02), dark)   # sunglasses
		2:
			k.cball("c_p", hc + Vector3(0, 0.03, 0.015), 0.115, hair, Vector3(0.96, 0.9, 1.04))
			k.climb("c_p", hc + Vector3(0, 0.02, 0.06), hc + Vector3(0, -0.24, 0.08), 0.1, 0.075, hair, 0.55)
	# Arms: shoulder, elbow, wrist, hand. Short sleeves in the shirt colour.
	var wrists: Array = [
		[Vector3(-0.36, 2.0, -0.02), Vector3(0.36, 2.0, -0.02)],
		[Vector3(-0.24, 0.98, -0.06), Vector3(0.3, 2.04, -0.06)],
		[Vector3(-0.27, 0.94, -0.04), Vector3(0.2, 1.12, -0.24)],
		[Vector3(-0.05, 2.0, -0.08), Vector3(0.05, 2.0, -0.08)],
	][pose]
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var shoulder := Vector3(sx * 0.22, 1.4, 0.0)
		var wrist: Vector3 = wrists[i]
		# The elbow sits off the shoulder-wrist line, out to the side and back a little.
		var mid := (shoulder + wrist) * 0.5
		var reach := shoulder.distance_to(wrist)
		var bend := sqrt(maxf(0.3 * 0.3 - reach * reach * 0.25, 0.0))
		var out := Vector3(sx * 0.8, -0.2, 0.35).normalized()
		var axis := (wrist - shoulder).normalized()
		out = (out - axis * out.dot(axis)).normalized()
		var elbow := mid + out * bend
		k.climb("c_p", shoulder, shoulder.lerp(elbow, 0.45), 0.062, 0.058, shirt)
		k.climb("c_p", shoulder.lerp(elbow, 0.45), elbow, 0.05, 0.045, skin)
		k.climb("c_p", elbow, wrist, 0.045, 0.038, skin)
		k.cball("c_p", wrist + axis * 0.0 + (wrist - elbow).normalized() * 0.05, 0.048, skin, Vector3(0.8, 1.15, 0.6), 6)
	if pose == 2:
		# A can in the right hand.
		k.climb("c_p", wrists[1] + Vector3(0, -0.02, -0.06), wrists[1] + Vector3(0, 0.1, -0.06), 0.035, 0.035, Color(0.75, 0.15, 0.1, 0.0), 1.0, 8)
	return k.commit()


## The same figure for when you pass right by: baggy trousers over boots, a loose top with a hem,
## collar and sleeves, hands with fingers, and a head with a jaw, brow, nose and hair. Vertex
## alpha is the same code as in _person_mesh; the shader draws the eyes, prints and creases.
func _body_mesh(pose: int, head: int) -> ArrayMesh:
	var k := Kit.new()
	k.materials["c_p"] = _crowd_mat
	var shirt := Color(1, 1, 1, 1.0)
	var shade := Color(0.62, 0.62, 0.62, 1.0)
	var cap := Color(1, 1, 1, 0.875)
	var hair := Color(1, 1, 1, 0.75)
	var skin := Color(1, 1, 1, 0.5)
	var pants := Color(1, 1, 1, 0.25)
	var shoe := Color(0.10, 0.085, 0.07, 0.0)
	var sole := Color(0.03, 0.03, 0.03, 0.0)
	# Weight on one leg, the other a little forward.
	for sx: float in [-1.0, 1.0]:
		var step := -0.07 if sx < 0.0 else 0.03
		var foot := Vector3(sx * 0.125, 0.0, step)
		k.loft("c_p", [
			[Vector3(sx * 0.08, 0.95, 0.0), 0.075, 0.08, pants], [Vector3(sx * 0.092, 0.84, -0.003), 0.09, 0.104, pants],
			[Vector3(sx * 0.105, 0.64, step * 0.4 - 0.02), 0.078, 0.088, pants], [Vector3(sx * 0.11, 0.52, step * 0.6 - 0.035), 0.069, 0.077, pants],
			[Vector3(sx * 0.115, 0.4, step * 0.8 - 0.01), 0.068, 0.078, pants], [Vector3(sx * 0.12, 0.24, step), 0.06, 0.068, pants],
			[Vector3(sx * 0.122, 0.13, step), 0.068, 0.075, pants], [Vector3(sx * 0.123, 0.085, step - 0.005), 0.072, 0.082, pants]], 12)
		k.loft("c_p", [[foot + Vector3(0, 0.045, 0.085), 0.03, 0.032, shoe], [foot + Vector3(0, 0.062, 0.05), 0.044, 0.055, shoe], [foot + Vector3(0, 0.055, -0.03), 0.047, 0.05, shoe],
			[foot + Vector3(0, 0.042, -0.12), 0.05, 0.036, shoe], [foot + Vector3(0, 0.032, -0.18), 0.03, 0.022, shoe]], 10)
		k.cbox("c_p", Transform3D(Basis(), foot + Vector3(0, 0.008, -0.045)), Vector3(0.098, 0.022, 0.27), sole)
	k.loft("c_p", [[Vector3(0, 0.84, 0.0), 0.12, 0.09, pants], [Vector3(0, 0.92, 0.005), 0.16, 0.108, pants], [Vector3(0, 1.0, 0.0), 0.12, 0.08, pants]], 16)
	# The top: a loose hem, in at the waist, full at the chest, sloping shoulders, a collar.
	k.loft("c_p", [
		[Vector3(0, 0.86, 0.0), 0.19, 0.134, shade], [Vector3(0, 0.865, 0.0), 0.203, 0.148, shirt], [Vector3(0, 0.98, 0.0), 0.188, 0.134, shirt],
		[Vector3(0, 1.1, -0.002), 0.172, 0.122, shirt], [Vector3(0, 1.22, -0.006), 0.184, 0.13, shirt], [Vector3(0, 1.33, -0.004), 0.2, 0.128, shirt],
		[Vector3(0, 1.41, 0.004), 0.196, 0.108, shirt], [Vector3(0, 1.46, 0.01), 0.14, 0.085, shirt], [Vector3(0, 1.49, 0.01), 0.074, 0.068, shirt], [Vector3(0, 1.505, 0.008), 0.066, 0.062, shade]], 18)
	k.loft("c_p", [[Vector3(0, 1.46, 0.012), 0.056, 0.056, skin], [Vector3(0, 1.53, 0.002), 0.052, 0.055, skin], [Vector3(0, 1.59, -0.004), 0.054, 0.058, skin]], 10)
	# Head: chin, jaw, cheeks, brow, crown.
	var hc := Vector3(0, 1.66, 0)
	k.loft("c_p", [
		[hc + Vector3(0, -0.118, -0.045), 0.022, 0.026, skin], [hc + Vector3(0, -0.10, -0.034), 0.046, 0.056, skin], [hc + Vector3(0, -0.065, -0.014), 0.064, 0.08, skin],
		[hc + Vector3(0, -0.015, -0.002), 0.075, 0.093, skin], [hc + Vector3(0, 0.035, 0.002), 0.078, 0.098, skin], [hc + Vector3(0, 0.075, 0.008), 0.072, 0.092, skin],
		[hc + Vector3(0, 0.105, 0.012), 0.05, 0.066, skin], [hc + Vector3(0, 0.12, 0.014), 0.012, 0.016, skin]], 16)
	k.loft("c_p", [[hc + Vector3(0, 0.022, -0.09), 0.009, 0.01, skin], [hc + Vector3(0, -0.012, -0.108), 0.014, 0.014, skin], [hc + Vector3(0, -0.026, -0.1), 0.018, 0.012, skin]], 8)
	for sx: float in [-1.0, 1.0]:
		k.cball("c_p", hc + Vector3(sx * 0.079, -0.005, 0.01), 0.024, skin, Vector3(0.45, 1.15, 0.8), 8)
	match head:
		0:
			k.loft("c_p", [[hc + Vector3(0, -0.035, 0.05), 0.06, 0.055, hair], [hc + Vector3(0, 0.02, 0.036), 0.083, 0.076, hair], [hc + Vector3(0, 0.058, 0.026), 0.084, 0.088, hair], [hc + Vector3(0, 0.074, 0.01), 0.084, 0.108, hair],
				[hc + Vector3(0, 0.105, 0.01), 0.064, 0.084, hair], [hc + Vector3(0, 0.134, 0.012), 0.022, 0.03, hair]], 14)
		1:
			k.loft("c_p", [[hc + Vector3(0, -0.03, 0.055), 0.058, 0.05, hair], [hc + Vector3(0, 0.03, 0.03), 0.081, 0.08, hair]], 12)
			k.loft("c_p", [[hc + Vector3(0, 0.036, 0.004), 0.083, 0.104, cap], [hc + Vector3(0, 0.085, 0.006), 0.081, 0.101, cap], [hc + Vector3(0, 0.12, 0.01), 0.06, 0.078, cap], [hc + Vector3(0, 0.137, 0.012), 0.014, 0.018, cap]], 14)
			k.loft("c_p", [[hc + Vector3(0, 0.046, -0.08), 0.078, 0.008, cap], [hc + Vector3(0, 0.044, -0.135), 0.07, 0.007, cap], [hc + Vector3(0, 0.032, -0.18), 0.036, 0.005, cap]], 10)
			for sx: float in [-1.0, 1.0]:
				k.cball("c_p", hc + Vector3(sx * 0.034, 0.012, -0.093), 0.027, Color(0.02, 0.02, 0.025, 0.0), Vector3(1.0, 0.72, 0.4), 8)
		2:
			k.loft("c_p", [[hc + Vector3(0, -0.27, 0.075), 0.055, 0.02, hair], [hc + Vector3(0, -0.16, 0.07), 0.086, 0.036, hair], [hc + Vector3(0, -0.04, 0.046), 0.09, 0.064, hair],
				[hc + Vector3(0, 0.03, 0.036), 0.089, 0.078, hair], [hc + Vector3(0, 0.06, 0.026), 0.088, 0.088, hair], [hc + Vector3(0, 0.076, 0.01), 0.086, 0.108, hair], [hc + Vector3(0, 0.112, 0.01), 0.062, 0.082, hair], [hc + Vector3(0, 0.138, 0.012), 0.02, 0.028, hair]], 14)
	var wrists: Array = [
		[Vector3(-0.36, 1.97, -0.05), Vector3(0.3, 2.0, -0.02)],
		[Vector3(-0.25, 0.97, -0.08), Vector3(0.28, 1.99, -0.08)],
		[Vector3(-0.27, 0.93, -0.05), Vector3(0.19, 1.13, -0.25)],
		[Vector3(-0.05, 1.93, -0.12), Vector3(0.05, 1.93, -0.12)],
	][pose]
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var shoulder := Vector3(sx * 0.178, 1.395, 0.004)
		var wrist: Vector3 = wrists[i]
		var mid := (shoulder + wrist) * 0.5
		var reach := shoulder.distance_to(wrist)
		var bend := sqrt(maxf(0.3 * 0.3 - reach * reach * 0.25, 0.0))
		var out := Vector3(sx * 0.8, -0.2, 0.35).normalized()
		var axis := (wrist - shoulder).normalized()
		out = (out - axis * out.dot(axis)).normalized()
		var elbow := mid + out * bend
		var hem := shoulder.lerp(elbow, 0.62)
		k.loft("c_p", [[shoulder - (elbow - shoulder).normalized() * 0.05, 0.04, 0.045, shirt], [shoulder, 0.068, 0.072, shirt], [shoulder.lerp(elbow, 0.3), 0.063, 0.066, shirt], [hem, 0.064, 0.066, shirt], [hem, 0.05, 0.052, shade]], 12)
		k.loft("c_p", [[shoulder.lerp(elbow, 0.5), 0.046, 0.047, skin], [elbow.lerp(shoulder, 0.12), 0.041, 0.042, skin], [elbow, 0.04, 0.041, skin], [elbow.lerp(wrist, 0.28), 0.043, 0.041, skin], [elbow.lerp(wrist, 0.75), 0.032, 0.029, skin], [wrist, 0.028, 0.023, skin]], 12)
		var fwd := (wrist - elbow).normalized()
		var flat := fwd.cross(Vector3.BACK if absf(fwd.z) < 0.8 else Vector3.UP).normalized()
		if pose == 1 and i == 1:
			k.cball("c_p", wrist + fwd * 0.045, 0.047, skin, Vector3(1.0, 0.95, 0.85), 10)   # a fist
			k.climb("c_p", wrist + fwd * 0.02 - flat * 0.03, wrist + fwd * 0.05 + Vector3(0, 0, -0.045), 0.015, 0.012, skin, 1.0, 6)
		else:
			k.loft("c_p", [[wrist, 0.026, 0.022, skin], [wrist + fwd * 0.04, 0.041, 0.018, skin], [wrist + fwd * 0.085, 0.041, 0.015, skin]], 8)
			for f in 4:
				var root := wrist + fwd * 0.08 + flat * (f - 1.5) * 0.02
				k.climb("c_p", root, root + fwd * (0.07 - 0.012 * absf(f - 1.4)) + flat * (f - 1.5) * 0.006 + Vector3(0, 0, -0.012), 0.0095, 0.007, skin, 1.0, 5)
			k.climb("c_p", wrist + fwd * 0.03 - flat * sx * 0.03, wrist + fwd * 0.075 - flat * sx * 0.065, 0.012, 0.009, skin, 1.0, 5)
	if pose == 2:
		k.climb("c_p", wrists[1] + Vector3(0, -0.02, -0.07), wrists[1] + Vector3(0, 0.1, -0.07), 0.033, 0.033, Color(0.75, 0.15, 0.1, 0.0), 1.0, 10)
	return k.commit()


func _spawn_crowd(people: Array, label: String) -> void:
	var groups := {}   # Vector2i(pose, head) -> people
	for p in people:
		var roll := rng.randf() + float(p[2]) * 0.5
		var pose := 0 if roll < 0.3 else (1 if roll < 0.6 else (3 if roll < 0.72 else 2))
		var head := rng.randi() % 3
		groups.get_or_add(Vector2i(pose, head), []).append(p)
	for key in groups:
		var list: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = Lite.on   # the browser misreads the colour without one
		mm.mesh = _person_mesh(key.x, key.y)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_custom_data(i, list[i][1])
			if Lite.on:
				mm.set_instance_color(i, Color.WHITE)
		# Close by, each has a proper body, face and clothes.
		var close := mm.duplicate() as MultiMesh
		close.mesh = _body_mesh(key.x, key.y)
		var ci := MultiMeshInstance3D.new()
		ci.name = "%sclose%d_%d" % [label, key.x, key.y]
		ci.multimesh = close
		ci.visibility_range_end = CLOSE
		ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ci.extra_cull_margin = 2.0
		add_child(ci)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s%d_%d" % [label, key.x, key.y]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_begin = CLOSE
		mmi.visibility_range_end = 600.0
		# The shader makes them hop: give the culling some headroom.
		mmi.extra_cull_margin = 2.0
		add_child(mmi)


func _spawn_flags() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.15, 4.4)
	quad.subdivide_width = 3
	quad.subdivide_depth = 9
	quad.orientation = PlaneMesh.FACE_Z
	quad.center_offset = Vector3(0.6, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/festival_flag.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = Lite.on   # the browser misreads the colour without one
	mm.mesh = quad
	mm.instance_count = _flags.size()
	for i in _flags.size():
		var xf: Transform3D = _flags[i][0]
		var height := rng.randf_range(7.0, 9.0)
		_kit_pole(xf.origin, height)
		mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin + Vector3.UP * (height - 2.3)))
		var c: Color = _flags[i][1]
		mm.set_instance_custom_data(i, Color(c.r, c.g, c.b, rng.randf()))
		if Lite.on:
			mm.set_instance_color(i, Color.WHITE)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Flags"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 2.0
	add_child(mmi)
	var poles := MeshInstance3D.new()
	poles.name = "FlagPoles"
	poles.mesh = _pole_kit.commit()
	add_child(poles)


var _pole_kit := Kit.new()


func _kit_pole(foot: Vector3, height: float) -> void:
	_pole_kit.materials["pole"] = _kit.materials["pole"]
	_pole_kit.tube("pole", foot - Vector3.UP * 0.3, foot + Vector3.UP * height, 0.04)


# --- the balloon -------------------------------------------------------------------------

func _build_balloon(side: float) -> void:
	_balloon = Node3D.new()
	_balloon.name = "Balloon"
	var ground := _at(-25.0, side * (half + 48.0))
	_balloon_home = ground + Vector3.UP * 62.0
	_balloon.position = _balloon_home
	add_child(_balloon)
	var cols: Array = cfg.get("balloon", [[0.86, 0.35, 0.1], [0.95, 0.88, 0.7]])
	var env := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 9.0
	sphere.height = 21.0
	sphere.radial_segments = 32
	sphere.rings = 16
	env.mesh = sphere
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/balloon.gdshader")
	mat.set_shader_parameter("color_a", Color(cols[0][0], cols[0][1], cols[0][2]))
	mat.set_shader_parameter("color_b", Color(cols[1][0], cols[1][1], cols[1][2]))
	mat.set_shader_parameter("glow", 1.2 if cfg.get("glow", false) else 0.0)
	env.material_override = mat
	_balloon.add_child(env)
	var k := Kit.new()
	k.materials["wood"] = _kit.materials["wood"]
	k.materials["dark"] = _kit.materials["dark"]
	k.materials["lamp"] = _kit.materials["lamp"]
	var basket := Vector3(0.0, -15.0, 0.0)
	k.box("wood", Transform3D(Basis(), basket), Vector3(1.8, 1.3, 1.8))
	k.box("lamp", Transform3D(Basis(), basket + Vector3.UP * 2.4), Vector3(0.5, 0.5, 0.5))
	for i in 4:
		var c := Vector3(0.85 if i % 2 == 0 else -0.85, 0.0, 0.85 if i < 2 else -0.85)
		k.tube("dark", basket + c + Vector3.UP * 0.6, Vector3(c.x * 3.6, -9.6, c.z * 3.6), 0.02)
	# The tether, down to a stake in the camp.
	k.tube("dark", basket - Vector3.UP * 0.6, Vector3(3.0, -62.0, 2.0), 0.03)
	var rig := MeshInstance3D.new()
	rig.mesh = k.commit()
	_balloon.add_child(rig)
	if cfg.get("glow", false):
		var burner := OmniLight3D.new()
		burner.light_color = Color(1.0, 0.6, 0.25)
		burner.light_energy = 6.0
		burner.omni_range = 26.0
		burner.shadow_enabled = false
		burner.position = basket + Vector3.UP * 3.0
		_balloon.add_child(burner)


# --- life --------------------------------------------------------------------------------

## The crowd goes wild and fireworks go up: at the start, and when the player finishes.
func celebrate(shots := 6) -> void:
	_cheer = 1.0
	for i in shots:
		get_tree().create_timer(0.3 * i + rng.randf() * 0.25).timeout.connect(_firework)


func _firework() -> void:
	var at := _stage_pos + Vector3(rng.randf_range(-30.0, 30.0), rng.randf_range(38.0, 62.0), rng.randf_range(-30.0, 30.0))
	var color := _color(rng.randi()).lerp(Color.WHITE, 0.25)
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 180.0
	m.initial_velocity_min = 13.0
	m.initial_velocity_max = 24.0
	m.gravity = Vector3(0, -5.0, 0)
	m.damping_min = 4.0
	m.damping_max = 6.0
	m.scale_min = 0.6
	m.scale_max = 1.3
	m.color = color
	m.color_ramp = FxLib.ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)], [0.0, 0.5, 1.0])
	var spark := StandardMaterial3D.new()
	spark.albedo_texture = FxLib.puff_texture()
	spark.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	spark.vertex_color_use_as_albedo = true
	spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark.albedo_color = Color(5.0, 5.0, 5.0)
	spark.disable_fog = true
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.material = spark
	var p := GPUParticles3D.new()
	p.amount = 110
	p.lifetime = 1.8
	p.one_shot = true
	p.explosiveness = 1.0
	p.process_material = m
	p.draw_pass_1 = q
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	add_child(p)
	p.emitting = true
	Sfx.play_at("firework", at, 1.7, -9.0, 90.0, 0.3)
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)


func _process(delta: float) -> void:
	if cfg.is_empty():
		return
	_t += delta
	# The crowd follows the race: louder as cars come by, loudest at the start and the finish.
	var near := 0.0
	if "vehicles" in race:
		for v in race.vehicles:
			near = maxf(near, 1.0 - (v as Node3D).global_position.distance_to(_line_pos) / 170.0)
	_cheer = maxf(_cheer - delta * 0.2, 0.0)
	excitement = lerpf(excitement, clampf(0.4 + 0.45 * near + 0.6 * _cheer, 0.0, 1.2), minf(delta * 3.0, 1.0))
	_crowd_mat.set_shader_parameter("excitement", excitement)
	for beam in _beams:
		var pivot: Node3D = beam[0]
		var ph: float = beam[1]
		pivot.rotation = Vector3(0.55 + 0.3 * sin(_t * beam[2] * 1.7 + ph), _t * beam[2] + ph, 0.0)
	if _balloon:
		_balloon.position = _balloon_home + Vector3(sin(_t * 0.21) * 1.6, sin(_t * 0.33) * 0.8, cos(_t * 0.17) * 1.6)
		_balloon.rotation.y = _t * 0.03
