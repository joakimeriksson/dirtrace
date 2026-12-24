class_name LooseParts
extends RefCounted

## The bolt-on pieces of a vehicle while they are still on it. Bendy ones (the whip aerial, mud
## flaps) always swing with the machine. The rest are bolted tight until a knock works them loose:
## then they hang from one end, flap in the wind and bang about over the bumps, and after a while
## the worst of them tear off.

const REACH := 70.0   ## metres from the camera past which nobody sees them move

var _v: Vehicle
var _parts: Array[Dictionary] = []
var _prev_vel := Vector3.ZERO
var _accel := Vector3.ZERO


func _init(v: Vehicle) -> void:
	_v = v
	for node in v.parts:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := mi.transform * mi.mesh.get_aabb()
		var c := box.get_center()
		var pivot := c
		var bend := 0.0
		var name := String(node.name)
		if name.contains("aerial"):
			pivot = Vector3(c.x, box.position.y, c.z)
			bend = 1.0
		elif name.contains("mudflap"):
			pivot = Vector3(c.x, box.end.y, c.z)
			bend = 0.55
		else:
			# One end of its longest side keeps hold: the end nearest the middle of the vehicle,
			# or either one for something that lies right across it.
			var axis := box.get_longest_axis_index()
			var at := c[axis]
			var sign := -signf(at) if absf(at) > box.size[axis] * 0.2 else (1.0 if randf() < 0.5 else -1.0)
			pivot[axis] += sign * box.size[axis] * 0.46
			pivot.y = box.end.y - box.size.y * 0.15
		_parts.append({"node": mi, "base": mi.transform, "pivot": pivot, "arm": c - pivot, "bend": bend,
				"door": name.contains("door"), "loose": 0.0, "hold": 0.0, "ang": Vector3.ZERO, "vel": Vector3.ZERO})
	_prev_vel = v.linear_velocity


## Everything back on tight.
func reset() -> void:
	for p in _parts:
		p.loose = 0.0
		p.ang = Vector3.ZERO
		p.vel = Vector3.ZERO
		if is_instance_valid(p.node):
			p.node.transform = p.base
	_prev_vel = _v.linear_velocity
	_accel = Vector3.ZERO


## A knock from `dir` (the vehicle's frame, from its middle toward where it landed), 0..1 strong.
func shake(dir: Vector3, strength: float) -> void:
	for p in _parts:
		if p.bend > 0.0:
			continue
		var near := ((p.pivot + p.arm) as Vector3).normalized().dot(dir)
		var add := strength * clampf(near * 0.8 + 0.25, 0.0, 1.0) * randf_range(0.2, 1.3)
		if add > 0.12:
			p.loose = minf(p.loose + add, 1.0)
			p.hold = randf_range(3.0, 11.0)
			p.vel += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 9.0 * add


func step(delta: float) -> void:
	var a := _v.global_basis.inverse() * ((_v.linear_velocity - _prev_vel) / maxf(delta, 0.0001))
	_prev_vel = _v.linear_velocity
	_accel = _accel.lerp(a.limit_length(120.0), clampf(delta * 25.0, 0.0, 1.0))
	var cam := _v.get_viewport().get_camera_3d()
	var seen := cam != null and cam.global_position.distance_squared_to(_v.global_position) < REACH * REACH
	var down := _v.global_basis.inverse() * Vector3.DOWN * 14.0
	var wind := Vector3(0.0, 0.35, 1.0) * clampf(_v.speed, 0.0, 50.0) * 0.55
	var t := Time.get_ticks_msec() * 0.001
	for p in _parts:
		if not p.node.visible or (p.loose < 0.15 and p.bend == 0.0):
			continue
		if p.loose > 0.72 and _v.speed > 14.0:
			p.hold -= delta
			if p.hold <= 0.0:
				p.loose = 0.0
				Wreckage.detach(_v, p.node, _v.global_basis * Vector3(randf_range(-1.5, 1.5), randf_range(2.0, 4.5), randf_range(1.0, 4.0)), "part")
				continue
		if not seen:
			continue
		var arm: Vector3 = p.arm
		var pull := -_accel * 0.55
		var stiff := 0.0
		var damp := 3.2
		if p.bend > 0.0:
			stiff = 150.0 if p.bend == 1.0 else 60.0
			damp = 2.2 if p.bend == 1.0 else 4.0
			pull += wind * (0.8 if p.bend == 1.0 else 1.3)
		else:
			var l: float = p.loose
			stiff = lerpf(900.0, 7.0, sqrt(l))
			damp = lerpf(12.0, 2.6, l)
			# The wind gets under it and lets go again.
			pull = pull * l + down * l + wind * l * (0.7 + 0.9 * sin(t * 19.0 + arm.x * 40.0) * sin(t * 7.3 + arm.z * 9.0))
		var torque := arm.cross(pull) / maxf(arm.length_squared(), 0.04)
		if p.door:
			torque = Vector3(0.0, torque.y * 1.5, 0.0)
		var vel: Vector3 = p.vel
		vel += (torque - (p.ang as Vector3) * stiff - vel * damp) * delta
		var ang: Vector3 = p.ang + vel * delta
		var most := 0.55 if p.bend > 0.0 else 1.25 * float(p.loose) + 0.05
		if ang.length() > most:
			# Bangs against its stop and bounces back.
			ang = ang.limit_length(most)
			vel *= -0.35
		if not ang.is_finite() or not vel.is_finite():
			ang = Vector3.ZERO
			vel = Vector3.ZERO
		p.ang = ang
		p.vel = vel
		var turn := Basis(ang.normalized(), ang.length()) if ang.length_squared() > 0.000001 else Basis()
		var sag: Vector3 = Vector3.DOWN * 0.05 * float(p.loose)
		p.node.transform = Transform3D(turn, p.pivot - turn * p.pivot + sag) * p.base
