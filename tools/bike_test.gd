extends Node3D

## Does each motorcycle keep its parts out of its wheels? Holds the suspension, bars and lean at
## their extremes, and past them, and counts the frame's vertices inside either tyre; then checks
## that the wheels stay on the ground and that the fork's tubes never pull out of each other. With DR_SHOTS set (and a window) it
## saves a picture of each pose instead (DR_ONLY=<id> for which bike). Run:
##   godot --headless --path . res://tools/bike_test.tscn

# name, front hub up, rear hub up (metres from ride height), steer, lean
const POSES := [
	["ride", 0.0, 0.0, 0.0, 0.0], ["front_in", 0.14, 0.0, 0.0, 0.0], ["rear_in", 0.0, 0.16, 0.0, 0.0],
	["both_in", 0.14, 0.16, 0.3, 0.0], ["way_past", 0.36, 0.36, -0.38, 0.0], ["hang", -0.187, -0.187, 0.0, 0.0],
	["lean", 0.08, 0.08, 0.08, 0.75], ["lean_past", 0.3, 0.3, -0.1, -0.75],
]
const TYRES := {"wheel_f": Vector3(0.054, 0.274, 0.368), "wheel_r": Vector3(0.067, 0.25, 0.365)}   ## half width, rim, casing

var v: Vehicle
var _i := 0
var _w := 0
var _cam: Camera3D
var _bad := 0


func _ready() -> void:
	if OS.has_environment("DR_SHOTS"):
		_mount(VehicleDefs.by_id(OS.get_environment("DR_ONLY") if OS.has_environment("DR_ONLY") else "bike"))
		WorldEnv.build(self)
		_cam = Camera3D.new()
		_cam.fov = 30.0
		add_child(_cam)
		_cam.current = true
		return
	for d in VehicleDefs.ALL:
		if not d.get("bike", false):
			continue
		_mount(d)
		print(d.id)
		for p in POSES:
			hold(p)
			_check(p)
		v.free()
	print("BIKE TEST ", "PASS" if _bad == 0 else "FAIL %d" % _bad)
	get_tree().quit(0 if _bad == 0 else 1)


func _mount(d: Dictionary) -> void:
	v = Vehicle.new()
	v.def = d
	v.paint = d.paint
	v.freeze = true
	add_child(v)
	v.set_physics_process(false)


func hold(p: Array) -> void:
	for w in v.wheels:
		w.length = v.def.rest - v._static_comp - (p[1] if w.steer else p[2])
	v._steer = p[3]
	v._lean = p[4]
	v._bike.pose(0.0)


func _check(p: Array) -> void:
	var out := "%-10s travel %.3f %.3f" % [p[0], v._bike.travel.x, v._bike.travel.y]
	for wheel in TYRES:
		var node: Node3D = v._visual.find_child(wheel, true, false)
		var inv := node.global_transform.affine_inverse()
		var t: Vector3 = TYRES[wheel]
		var hits := {}
		for mi in v._visual.find_children("*", "MeshInstance3D", true, false):
			var name := String(mi.name)
			if name.begins_with("wheel") or name.begins_with("rider"):
				continue
			var to: Transform3D = inv * mi.global_transform
			for s in mi.mesh.get_surface_count():
				for q in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var c: Vector3 = to * q
					var r := Vector2(c.y, c.z).length()
					if Vector2(c.x / t.x, (r - (t.y + t.z) * 0.5) / ((t.z - t.y) * 0.5)).length() < 1.0:
						hits[name] = int(hits.get(name, 0)) + 1
		_bad += hits.size()
		out += "  %s in tyre: %s" % [wheel, hits if hits else "none"]
		# The tyre's lowest point against the ground the physics rolls on.
		var pair: Array = v._bike._front if wheel == "wheel_f" else v._bike._rear
		var ground: float = v._bike._hub(pair).y - pair[0].radius
		var tilt := absf(node.global_basis.x.normalized().y)
		var low: float = node.global_position.y - (pair[0].radius - BikeRig.CROWN) * sqrt(1.0 - tilt * tilt) - BikeRig.CROWN
		out += "  off ground %+.3f" % (low - ground)
		if absf(low - ground) > 0.025:
			_bad += 1
	# Down each fork leg, what turns with the bars must reach past the top of what slides.
	var frame: Transform3D = v._bike._steer.global_transform.affine_inverse()
	var upper := _leg_span(v._bike._steer, frame)
	var lower := _leg_span(v._bike._fork, frame)
	var overlap := lower.y - upper.x
	out += "  fork overlap %.3f" % overlap
	if overlap < 0.015:
		_bad += 1
	if v._bike._gaiter:
		var gap := _leg_span(v._bike._gaiter, frame).x - lower.y
		out += "  sleeve gap %.3f" % gap
		if gap > 0.01:
			_bad += 1
	print(out)


## Lowest and highest point of `node` close round the fork legs, along the steering axis.
func _leg_span(node: Node3D, frame: Transform3D) -> Vector2:
	var span := Vector2(INF, -INF)
	var to := frame * node.global_transform
	for s in node.mesh.get_surface_count():
		for q in node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var c: Vector3 = to * q
			if Vector2(absf(c.x) - 0.095, c.z).length() < 0.035:
				span = Vector2(minf(span.x, c.y), maxf(span.y, c.y))
	return span


func _process(_d: float) -> void:
	if _cam == null:
		return
	hold(POSES[_i])
	v.position.y = -(v._bike._hub(v._bike._rear).y - v.wheels[2].radius)
	_cam.global_position = Vector3(3.6, 0.9, -1.1) if POSES[_i][4] == 0.0 else Vector3(1.6, 1.0, -3.6)
	_cam.look_at(Vector3(0, 0.72, 0))
	_w += 1
	if _w < 10:
		return
	_w = 0
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("DR_SHOTS").path_join("b_%d.jpg" % _i), 0.92)
	_i += 1
	if _i >= POSES.size():
		get_tree().quit()
		_i = 0
