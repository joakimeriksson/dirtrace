extends Node3D

## Do the four-wheelers keep their mudguards out of their tyres? First measures how far each
## wheel can rise from ride height before a part of the body is inside the tyre (`room`), then
## holds the suspension at its extremes and past them and checks that nothing is. Run:
##   [DR_ONLY=<id>] [DR_WHERE=1] godot --headless --path . res://tools/wheel_test.tscn

# how far each wheel is pushed up from ride height, metres: fl, fr, rl, rr; then steer
const POSES := [
	["ride", [0.0, 0.0, 0.0, 0.0], 0.0], ["all_in", [0.5, 0.5, 0.5, 0.5], 0.0],
	["front_in", [0.4, 0.4, 0.0, 0.0], 0.3], ["rear_in", [0.0, 0.0, 0.4, 0.4], 0.0],
	["left_in", [0.35, 0.0, 0.35, 0.0], -0.3], ["one_in", [0.35, 0.0, 0.0, 0.0], 0.3],
	["twist", [0.3, 0.0, 0.0, 0.3], -0.3], ["hang", [-0.15, -0.15, -0.15, -0.15], 0.0],
	["lock", [0.0, 0.0, 0.0, 0.0], 0.5],
]
var v: Vehicle
var _bad := 0
var _where := OS.has_environment("DR_WHERE")   ## print where the first vertex of each part goes in
var _seen := {}


func _ready() -> void:
	for d in VehicleDefs.ALL:
		if d.get("bike", false) or (OS.has_environment("DR_ONLY") and OS.get_environment("DR_ONLY") != d.id):
			continue
		v = Vehicle.new()
		v.def = d
		v.paint = d.paint
		v.freeze = true
		add_child(v)
		v.set_physics_process(false)
		print(d.id, "  limit ", d.get("wheel_up", "none"))
		_gather()
		_measure()
		for p in POSES:
			_hold(p[1], p[2])
			_seen.clear()
			var hits := {}
			for w in v.wheels:
				hits.merge(_inside(w, w.node.transform))
			if hits:
				_bad += 1
			print("  %-9s in tyre: %s" % [p[0], hits if hits else "none"])
		v.free()
	print("WHEEL TEST ", "PASS" if _bad == 0 else "FAIL %d" % _bad)
	get_tree().quit(0 if _bad == 0 else 1)


func _hold(up: Array, steer: float) -> void:
	for i in v.wheels.size():
		v.wheels[i].length = v.def.rest - v._static_comp - up[i]
	v._steer = steer
	v._update_wheel_visuals(0.0)


func _measure() -> void:
	for steer in [0.0, 0.3, -0.3]:
		_hold([0.0, 0.0, 0.0, 0.0], steer)
		for w in v.wheels:
			var at: Transform3D = w.node.transform
			var seen := {}
			for i in 46:
				var xf := at
				xf.origin.y += i * 0.01
				for part in _inside(w, xf):
					if not seen.has(part):
						seen[part] = "%.2f" % (i * 0.01)
			print("    room steer %+.1f %s %s" % [steer, w.name, seen])


## Parts of the body with vertices inside this wheel's tyre when the wheel is at `xf`.
func _inside(w: Dictionary, xf: Transform3D) -> Dictionary:
	var half: float = w.width * 0.5 / 0.85 * 0.92
	var r: float = w.tyre
	var inv: Transform3D = (w.frame as Transform3D * xf).affine_inverse()
	var hits := {}
	for id in w.near:
		for q in w.near[id]:
			var c: Vector3 = inv * q
			if absf(c.x) < half:
				var d := Vector2(c.y, c.z).length()
				if d < r - 0.004 and d > r * 0.72:
					hits[id] = int(hits.get(id, 0)) + 1
					if _where and not _seen.has(id + w.name):
						_seen[id + w.name] = true
						print("      %s in %s at %s" % [id, w.name, q])
	return hits


## The body's vertices that a wheel could ever reach, in the model's own frame, found once.
func _gather() -> void:
	for w in v.wheels:
		w.tyre = _radius(w.node)
		w.frame = v._xform_to_visual(w.node.get_parent()) if w.node.get_parent() != v._visual else Transform3D.IDENTITY
		w.near = {}
	for mi in v._visual.find_children("*", "MeshInstance3D", true, false):
		var id := String(mi.name)
		if id.begins_with("wheel"):
			continue
		var to: Transform3D = v._visual.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for q in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var c: Vector3 = to * q
				for w in v.wheels:
					var o: Vector3 = (w.frame * w.node.transform).origin
					if absf(c.x - o.x) < w.tyre and absf(c.z - o.z) < w.tyre + 0.1 and c.y > o.y - w.tyre - 0.3 and c.y < o.y + w.tyre + 0.6:
						if not w.near.has(id):
							w.near[id] = PackedVector3Array()
						w.near[id].append(c)


func _radius(node: Node3D) -> float:
	var r := 0.0
	for mi in [node] + node.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D:
			r = maxf(r, mi.get_aabb().end.y)
	return r
