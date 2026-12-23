class_name TyreMarks
extends MultiMeshInstance3D

## The tracks every wheel leaves behind: short stretches of tread laid end to end on the ground,
## all in one MultiMesh used as a ring, so the oldest make way for the newest. The shader fades
## them with age. Nothing is laid on bare rock or under water.

const COUNT := 9000
const STRETCH := 1.3        ## metres of track per instance
const REACH := 170.0        ## no tracks further than this from the camera

## How deep a track shows, how wet it is and whether it's in snow, per surface.
const LOOK := {
	Vehicle.Surface.DIRT: [0.5, 0.0, 0.0],
	Vehicle.Surface.GRAVEL: [0.34, 0.0, 0.0],
	Vehicle.Surface.SAND: [0.42, 0.0, 0.0],
	Vehicle.Surface.MUD: [0.8, 1.0, 0.0],
	Vehicle.Surface.SNOW: [0.55, 0.0, 1.0],
	Vehicle.Surface.POWDER: [0.7, 0.0, 1.0],
	Vehicle.Surface.ICE: [0.18, 0.0, 1.0],
}

var _vehicles: Array[Vehicle] = []
var _last: Array = []       ## per vehicle, per wheel: the last point, or INF when it was off the ground
var _next := 0
var _now := 0.0
var _mat: ShaderMaterial


func setup(vehicles: Array[Vehicle]) -> void:
	name = "TyreMarks"
	_vehicles = vehicles
	for v in vehicles:
		var row := PackedVector3Array()
		row.resize(v.wheels.size())
		row.fill(Vector3.INF)
		_last.append(row)
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/tyre_marks.gdshader")
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = COUNT
	for i in COUNT:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3(-3000, -500, -3000), Vector3(6000, 2000, 6000))


func _physics_process(delta: float) -> void:
	_now += delta
	_mat.set_shader_parameter("now", _now)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for i in _vehicles.size():
		var v := _vehicles[i]
		var row: PackedVector3Array = _last[i]
		var near := v.global_position.distance_squared_to(cam.global_position) < REACH * REACH
		for k in v.wheels.size():
			var w: Dictionary = v.wheels[k]
			# A bike's wheel is a pair of contacts: one track, down the middle.
			if float(w.x) > 0.0:
				continue
			if not near or v.is_wrecked or not w.contact or not LOOK.has(w.surface):
				row[k] = Vector3.INF
				continue
			var p: Vector3 = w.point - v.global_basis.x * float(w.x)
			var from := row[k]
			if from == Vector3.INF or from.distance_squared_to(p) > 36.0:
				row[k] = p
				continue
			var along := p - from
			var dist := along.length()
			if dist < STRETCH:
				continue
			row[k] = p
			var n: Vector3 = w.normal
			var x := n.cross(along / dist).normalized()
			var look: Array = LOOK[w.surface]
			var width := clampf(float(w.radius) * 0.62, 0.12, 0.5) * (0.6 if v.def.get("bike", false) else 1.0)
			multimesh.set_instance_transform(_next, Transform3D(Basis(x * width, n, along), (p + from) * 0.5 + n * 0.02))
			multimesh.set_instance_custom_data(_next, Color(_now, minf(float(look[0]) + float(w.slip) * 0.3, 0.95), look[1], look[2]))
			_next = (_next + 1) % COUNT
		_last[i] = row
