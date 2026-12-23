class_name RiderRig
extends Node

## The dirt bike's rider, alive: posed every frame from the bike's motion, and a ragdoll when
## the bike wrecks.
##
## The model has the rider as separate segments, each with its origin at the joint it hangs
## from (see tools/blender/build_bike.py), plus empties marking the grips and pegs. Riding,
## the pelvis drops into a crouch over bumps and on landings, stands up off the seat in the
## air, and shifts to the inside of turns; the torso pitches and rolls on springs driven by
## the machine's accelerations, so braking throws the rider forward and every hit makes them
## sway; the head looks into the turn. Arms reach for the (steering) grips and legs for the
## pegs with two-bone IK.

const SEGMENTS := ["torso", "head", "upper_l", "upper_r", "fore_l", "fore_r", "thigh_l", "thigh_r", "shin_l", "shin_r"]
## Ragdoll joints: [parent, child, kind, range]. Hinges bend about the bike's sideways axis.
const JOINTS := [
	["torso", "head", "cone", 0.7],
	["torso", "upper_l", "cone", 1.4],
	["torso", "upper_r", "cone", 1.4],
	["upper_l", "fore_l", "elbow", 0.0],
	["upper_r", "fore_r", "elbow", 0.0],
	["torso", "thigh_l", "cone", 1.1],
	["torso", "thigh_r", "cone", 1.1],
	["thigh_l", "shin_l", "knee", 0.0],
	["thigh_r", "shin_r", "knee", 0.0],
]
const MASS := {"torso": 28.0, "head": 5.0, "upper_l": 3.0, "upper_r": 3.0, "fore_l": 2.5, "fore_r": 2.5, "thigh_l": 7.0, "thigh_r": 7.0, "shin_l": 5.0, "shin_r": 5.0}

var vehicle: Vehicle
var _visual: Node3D
var _steer: Node3D
var _seg := {}          ## name -> Node3D
var _rest := {}         ## name -> Transform3D in the visual's space
var _tip := {}          ## name -> rest position of the segment's far end
var _grip_on_bars := {} ## side -> grip position in the steering node's space
var _foot := {}         ## side -> peg position
var _hip_rest := Vector3.ZERO
var _neck_rest := Vector3.ZERO

# Spring states.
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _crouch := 0.0
var _crouch_v := 0.0
var _stand := 0.0
var _rough := 0.0            ## how hard the ground is hammering, 0..1
var _leg := {"l": 0.0, "r": 0.0}   ## how far each boot is off its peg, out for balance
var _gaze := 0.0
var _prev_vel := Vector3.ZERO
var _accel := Vector3.ZERO   ## smoothed, in the bike's frame


## Finds the rider in a vehicle's model; returns null if there is none.
static func attach(v: Vehicle) -> RiderRig:
	var visual := v.get_node_or_null("Visual") as Node3D
	if visual == null or visual.find_child("rider_torso", true, false) == null:
		return null
	var rig := RiderRig.new()
	rig.name = "RiderRig"
	rig.vehicle = v
	v.add_child(rig)
	return rig


func _ready() -> void:
	_visual = vehicle.get_node("Visual")
	_steer = _visual.find_child("steer", true, false) as Node3D
	for s in SEGMENTS:
		_seg[s] = _visual.find_child("rider_" + s, true, false)
		_rest[s] = _in_visual(_seg[s])
	_hip_rest = _rest.torso.origin
	_neck_rest = _rest.head.origin
	_tip.torso = _neck_rest
	for side in ["l", "r"]:
		var grip := _in_visual(_visual.find_child("rider_grip_" + side, true, false)).origin
		var foot := _in_visual(_visual.find_child("rider_foot_" + side, true, false)).origin
		_tip["upper_" + side] = _rest["fore_" + side].origin
		_tip["fore_" + side] = grip
		_tip["thigh_" + side] = _rest["shin_" + side].origin
		_tip["shin_" + side] = foot
		_foot[side] = foot
		_grip_on_bars[side] = _in_visual(_steer).affine_inverse() * grip if _steer else grip
	_prev_vel = vehicle.linear_velocity


## A node's transform relative to the model root.
func _in_visual(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != _visual:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _physics_process(delta: float) -> void:
	# The bike's acceleration in its own frame, smoothed a little.
	var a := (vehicle.linear_velocity - _prev_vel) / maxf(delta, 0.0001)
	_prev_vel = vehicle.linear_velocity
	var local := vehicle.global_basis.inverse() * a
	_accel = _accel.lerp(local, clampf(delta * 12.0, 0.0, 1.0))
	var airborne := not vehicle.grounded and vehicle.airtime > 0.15
	var speed := clampf(absf(vehicle.speed) / vehicle.def.top_speed, 0.0, 1.0)
	# Torso pitch: braking (+z accel, as forward is -z) throws it forward, hard acceleration
	# pushes it back; tucked down at speed.
	var pitch_target := clampf(_accel.z * 0.026, -0.42, 0.55) + speed * 0.3 + _stand * 0.22 - (0.2 if airborne and vehicle.linear_velocity.y > 0.0 else 0.0)
	_spring("_pitch", "_pitch_v", pitch_target, 55.0, 7.0, delta)
	# Roll: a bike is laid down under its rider, who stays upright on the outside edge of the
	# seat; a quad has to be leaned into from the inside. Both get thrown about by side hits.
	var bike: bool = vehicle.def.get("bike", false)
	var roll_target := clampf(-vehicle._lean * 0.55, -0.42, 0.42) if bike else clampf(_accel.x * 0.034, -0.5, 0.5)
	roll_target -= clampf(_accel.x * 0.012, -0.22, 0.22) if bike else 0.0
	_spring("_roll", "_roll_v", roll_target, 45.0, 7.0, delta)
	_gaze = lerpf(_gaze, vehicle._steer, clampf(delta * 6.0, 0.0, 1.0))
	# The inside boot comes off the peg through a hard turn, toe forward, skimming the ground.
	for side in ["l", "r"]:
		var s := -1.0 if side == "l" else 1.0
		var out := bike and not airborne and vehicle._lean * s > 0.3 and absf(vehicle.speed) > 5.0 and speed < 0.8
		_leg[side] = move_toward(_leg[side], 1.0 if out else 0.0, delta * (4.5 if out else 3.5))
	# Crouch: soaks up the suspension's vertical kicks; landings fold the rider right down.
	var crouch_target := clampf(-_accel.y * 0.006, -0.07, 0.2)
	_spring("_crouch", "_crouch_v", crouch_target, 90.0, 9.0, delta)
	# Up on the pegs in the air and over rough ground, down on the seat for the corners.
	_rough = clampf(maxf(_rough - delta * 0.5, absf(local.y) * 0.02 * speed), 0.0, 1.0)
	var up := 1.0 if airborne else clampf(_rough * 1.6, 0.0, 0.85) * (1.0 - clampf(absf(vehicle._lean) * 2.0, 0.0, 1.0))
	_stand = lerpf(_stand, up, clampf(delta * (5.0 if airborne else 3.5), 0.0, 1.0))
	_pose()


func _spring(x: String, v: String, target: float, k: float, d: float, delta: float) -> void:
	var vel: float = get(v) + (k * (target - float(get(x))) - d * float(get(v))) * delta
	set(v, vel)
	set(x, float(get(x)) + vel * delta)


func _pose() -> void:
	if vehicle.is_wrecked or not (_seg.torso as Node3D).visible:
		return
	var pose := Basis(Vector3.BACK, -_roll) * Basis(Vector3.RIGHT, -_pitch * (1.0 - 0.5 * _stand))
	var stand_lift := Vector3(0.0, 0.2, 0.14) * _stand
	var pelvis := _hip_rest + Vector3(_roll * 0.32, -_crouch * (0.35 + 0.65 * _stand), _crouch * 0.3) + stand_lift
	_place("torso", pelvis, pose)
	var neck := pelvis + pose * (_neck_rest - _hip_rest)
	# The eyes stay on the horizon and on the way out of the turn, whatever the body does.
	var level := Basis(Vector3.BACK, vehicle._lean * 0.75 + _roll * 0.1) * Basis(Vector3.RIGHT, -_pitch * 0.2 - _crouch * 0.8)
	_seg.head.transform = Transform3D(level * Basis(Vector3.UP, -_gaze * 1.1) * _rest.head.basis, neck)
	for side in ["l", "r"]:
		var s := -1.0 if side == "l" else 1.0
		# Arms: shoulder to the grip on the (turned) bars, elbows out and down.
		var shoulder: Vector3 = pelvis + pose * (_rest["upper_" + side].origin - _hip_rest)
		var grip: Vector3 = _in_visual(_steer) * _grip_on_bars[side] if _steer else _grip_on_bars[side]
		var pole := pose * Vector3(s * 1.0, -0.6, 0.4)
		_limb("upper_" + side, "fore_" + side, shoulder, grip, pole)
		# Legs: hip to the peg, knees forward and a little out.
		var hip: Vector3 = pelvis + (_rest["thigh_" + side].origin - _hip_rest)
		var off := smoothstep(0.0, 1.0, float(_leg[side]))
		var foot: Vector3 = _foot[side] + Vector3(s * 0.34, 0.02, -0.52) * off
		_limb("thigh_" + side, "shin_" + side, hip, foot, Vector3(s * (0.3 + _stand * 0.35 + off * 0.5), 0.4 + off * 0.6, -1.0))


## A segment at `origin`, turned by `rot` from its rest pose.
func _place(name: String, origin: Vector3, rot: Basis) -> void:
	var rest: Transform3D = _rest[name]
	(_seg[name] as Node3D).transform = Transform3D(rot * rest.basis, origin)


## A segment hanging from `a` and pointing at `b`, keeping its rest twist.
func _aim(name: String, a: Vector3, b: Vector3) -> void:
	var rest: Transform3D = _rest[name]
	var d0: Vector3 = (_tip[name] - rest.origin).normalized()
	var d := (b - a).normalized()
	var q := Quaternion(d0, d) if d0.dot(d) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	(_seg[name] as Node3D).transform = Transform3D(Basis(q) * rest.basis, a)


## Two-bone IK: root at `a`, end reaching for `target`, the middle joint bent toward `pole`.
func _limb(upper: String, lower: String, a: Vector3, target: Vector3, pole: Vector3) -> void:
	var l1: float = (_tip[upper] - (_rest[upper] as Transform3D).origin).length()
	var l2: float = (_tip[lower] - (_rest[lower] as Transform3D).origin).length()
	var to := target - a
	var d := clampf(to.length(), 0.05, l1 + l2 - 0.001)
	var dir := to.normalized()
	var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var mid := a + dir * along + bend * h
	_aim(upper, a, mid)
	_aim(lower, mid, a + dir * d)


## Crash: the rider becomes a jointed ragdoll, flung with the bike's momentum. The posed
## segments are hidden until the bike respawns.
func ragdoll(push: Vector3) -> void:
	if not (_seg.torso as Node3D).visible:
		return
	var debris := Debris.of(vehicle.get_tree())
	var bodies := {}
	var life := Wreckage.PART_LIFE
	for s in SEGMENTS:
		var node: Node3D = _seg[s]
		var xf := node.global_transform.orthonormalized()
		var body := RigidBody3D.new()
		body.collision_layer = Wreckage.LAYER_PART
		body.collision_mask = 1 | Wreckage.LAYER_HUSK
		var aabb := Wreckage.copy_meshes(vehicle, node, body, xf, 0.0)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = (aabb.size * 0.85).max(Vector3.ONE * 0.08)
		cs.shape = box
		cs.position = aabb.get_center()
		body.add_child(cs)
		body.mass = MASS[s]
		body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		body.center_of_mass = aabb.get_center()
		body.angular_damp = 2.0
		body.linear_damp = 0.05
		var mat := PhysicsMaterial.new()
		mat.friction = 0.9
		mat.bounce = 0.05
		body.physics_material_override = mat
		debris.add(body, xf, "rider", life)
		var r := xf.origin - vehicle.global_position
		body.linear_velocity = vehicle.linear_velocity + vehicle.angular_velocity.cross(r) + push
		body.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		bodies[s] = body
		vehicle.hide_piece(node)
	var side := vehicle.global_basis.x
	for j in JOINTS:
		var a: RigidBody3D = bodies[j[0]]
		var b: RigidBody3D = bodies[j[1]]
		var at := b.global_position
		# The direction the child limb points (the head has no far end: straight up from the neck).
		var rest_b: Transform3D = _rest[j[1]]
		var tip: Vector3 = _tip.get(j[1], rest_b.origin + Vector3.UP * 0.25)
		var dir: Vector3 = (_seg[j[1]] as Node3D).get_parent().global_basis * ((tip - rest_b.origin).normalized())
		var joint: Joint3D
		if j[2] == "cone":
			var c := ConeTwistJoint3D.new()
			c.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, j[3])
			c.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.5)
			joint = c
			# The twist axis (the joint's X) runs down the child limb.
			var x: Vector3 = dir.normalized()
			var z: Vector3 = x.cross(side).normalized() if absf(x.dot(side)) < 0.95 else x.cross(Vector3.UP).normalized()
			a.add_child(joint)
			joint.global_transform = Transform3D(Basis(x, z.cross(x), z), at)
		else:
			var h := HingeJoint3D.new()
			h.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			# Knees fold the shin back, elbows fold the forearm forward-up.
			if j[2] == "knee":
				h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -2.4)
				h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, 0.05)
			else:
				h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -0.05)
				h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, 2.4)
			joint = h
			a.add_child(joint)
			# The hinge turns about its Z axis: the bike's sideways axis.
			joint.global_transform = Transform3D(Basis.looking_at(-side, Vector3.UP), at)
		joint.node_a = joint.get_path_to(a)
		joint.node_b = joint.get_path_to(b)
