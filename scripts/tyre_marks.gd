class_name TyreMarks
extends MultiMeshInstance3D

## The tracks every wheel leaves behind: one unbroken strip per tyre, made of short stretches
## that share their ends, so it bends with the turn and its tread runs on without a seam. The
## stretch under the wheel grows with it. All of them live in one MultiMesh used as a ring, the
## oldest make way for the newest, and the shader fades them with age. A tyre that slides leaves
## a wider, smeared track. Nothing is laid under water.

const COUNT := 20000
const REACH := 170.0        ## no tracks further than this from the camera

enum Kind { DRY, WET, SNOW }
## How deep a track shows and what kind of ground it's in, per surface.
const LOOK := {
	Vehicle.Surface.DIRT: [0.7, Kind.DRY],
	Vehicle.Surface.GRAVEL: [0.55, Kind.DRY],
	Vehicle.Surface.SAND: [0.72, Kind.DRY],
	Vehicle.Surface.ROCK: [0.3, Kind.DRY],
	Vehicle.Surface.MUD: [0.9, Kind.WET],
	Vehicle.Surface.SNOW: [0.85, Kind.SNOW],
	Vehicle.Surface.POWDER: [1.0, Kind.SNOW],
	Vehicle.Surface.ICE: [0.4, Kind.SNOW],
}


## One tyre's strip, from where its last finished stretch ended.
class Strip:
	var laying := false
	var from := Vector3.ZERO
	var side := Vector3.ZERO   ## half the track, across it, at `from`; zero until it has a direction
	var depth := 0.0           ## at `from`
	var lugs := 0.0            ## tread blocks rolled out so far
	var slot := -1             ## the stretch still growing


var _vehicles: Array[Vehicle] = []
var _strips: Array = []     ## per vehicle, per wheel; null for the second contact of a bike's wheel
var _next := 0
var _now := 0.0
var _mat: ShaderMaterial


func setup(vehicles: Array[Vehicle]) -> void:
	name = "TyreMarks"
	_vehicles = vehicles
	for v in vehicles:
		var row := []
		for w in v.wheels:
			row.append(Strip.new() if float(w.x) <= 0.0 else null)
		_strips.append(row)
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/tyre_marks.gdshader")
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = COUNT
	for i in COUNT:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_color(i, Color(0, 0, 0, 0))
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3(-3000, -500, -3000), Vector3(6000, 2000, 6000))
	mm.custom_aabb = custom_aabb   # or it would be worked out anew from every stretch, every frame


func _physics_process(delta: float) -> void:
	_now += delta
	_mat.set_shader_parameter("now", _now)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for i in _vehicles.size():
		var v := _vehicles[i]
		var near := not v.is_wrecked and v.global_position.distance_squared_to(cam.global_position) < REACH * REACH
		for k in v.wheels.size():
			var s: Strip = _strips[i][k]
			if s == null:
				continue
			var w: Dictionary = v.wheels[k]
			# A bike's wheel is a pair of contacts: one track down the middle, from whichever
			# of them is on the ground.
			if float(w.x) != 0.0 and not w.contact and k + 1 < v.wheels.size():
				w = v.wheels[k + 1]
			if near and w.contact and LOOK.has(w.surface):
				_roll(s, v, w)
			else:
				s.laying = false


func _roll(s: Strip, v: Vehicle, w: Dictionary) -> void:
	var n: Vector3 = w.normal
	var p: Vector3 = w.point - v.global_basis.x * float(w.x) + n * 0.02
	var look: Array = LOOK[w.surface]
	if not s.laying or s.from.distance_squared_to(p) > 36.0:
		s.laying = true
		s.from = p
		s.side = Vector3.ZERO
		s.depth = 0.0   # a track fades in where the tyre comes down
		s.slot = -1
		return
	var along := p - s.from
	var dist := along.length()
	if dist < 0.12:
		return
	var dir := along / dist
	# How far the tyre points away from where it's going.
	var axle := v.global_basis.x
	if w.steer:
		axle = axle.rotated(v.global_basis.y, -v._steer)
	var across := clampf(absf(axle.dot(dir)), 0.0, 1.0)
	var width: float = w.width * sqrt(1.0 - across * across) + w.radius * 0.9 * across
	var side := n.cross(dir).normalized() * width
	if s.side == Vector3.ZERO or s.side.dot(side) <= 0.0:   # just begun, or turned back on itself
		s.side = side
	var scuff := clampf(maxf(float(w.slip), across * 1.6 - 0.15), 0.0, 1.0)
	var depth := minf(float(look[0]) + scuff * 0.2, 1.0)
	var pitch := clampf(float(w.radius) * 0.38, 0.12, 0.3)   # from one tread block to the next
	if s.slot < 0:
		s.slot = _next
		_next = (_next + 1) % COUNT
	multimesh.set_instance_transform(s.slot, Transform3D(Basis(side, n, along), (p + s.from) * 0.5))
	multimesh.set_instance_color(s.slot, Color(s.side.x, s.side.y, s.side.z, s.lugs))
	multimesh.set_instance_custom_data(s.slot, Color(_now, depth, float(look[1]) + s.depth * 0.5, roundf(pitch * 100.0) + scuff * 0.9))
	if dist < maxf(0.8, absf(v.speed) * 0.045):
		return
	s.lugs = fmod(s.lugs + dist / (roundf(pitch * 100.0) * 0.01), 64.0)
	s.from = p
	s.side = side
	s.depth = depth
	s.slot = -1
