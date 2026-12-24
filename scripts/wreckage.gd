class_name Wreckage
extends RefCounted

## Breaking vehicles apart. The models export their bolt-on pieces as separate `part_*`
## objects (see tools/blender/common.py), plus the wheels and, on the bike, the rider. A hard
## hit knocks off a part on the side that took it; a wreck throws off wheels and parts and
## leaves a husk that tumbles on, burns and blows up, while the vehicle itself is hidden until it respawns.

const LAYER_HUSK := 4
const LAYER_PART := 8
const PART_LIFE := 18.0
const HUSK_LIFE := 22.0

## How each kind of wreck goes: [share of wheels off at once, chance per part, fling speed scale,
## seconds of fire, chance that the tank blows, seconds until it does (from, to)].
const SEVERITY := {
	"overheat": [0.5, 0.6, 1.3, 10.0, 1.0, 0.0, 0.0],
	"crash": [0.4, 0.5, 1.0, 9.0, 0.85, 0.5, 0.95],
	"fell": [0.25, 0.4, 0.8, 9.0, 1.0, 0.9, 1.3],
	"flipped": [0.1, 0.25, 0.5, 6.0, 0.5, 0.8, 1.4],
}


## A wreck: some wheels and parts and the rider fly off, the rest crumples into a husk that
## tumbles on (see Tumble) and, more often than not, blows up; the vehicle itself is hidden.
static func break_up(v: Vehicle, reason: String) -> RigidBody3D:
	var sev: Array = SEVERITY.get(reason, SEVERITY.crash)
	var center := v.global_transform * v.center_of_mass
	v.crumple(reason)
	var wheel_nodes: Array[Node3D] = []
	for w in v.wheels:
		var node: Node3D = w.node
		if node and node.visible and not wheel_nodes.has(node):
			wheel_nodes.append(node)
	wheel_nodes.shuffle()
	var n_off := clampi(roundi(wheel_nodes.size() * float(sev[0]) + randf_range(-0.6, 0.6)), 0, wheel_nodes.size())
	for i in n_off:
		_fling(v, wheel_nodes[i], "wheel", center, sev[2])
	for p in v.parts:
		if p.visible and randf() < float(sev[1]):
			_fling(v, p, "part", center, sev[2])
	if v.rider and v.rider.visible:
		_fling(v, v.rider, "rider", center, 0.8)
	var rig := v.get_node_or_null("RiderRig") as RiderRig
	if rig:
		# Over the bars: the rider keeps going when the bike stops.
		rig.ragdoll(v.impact_velocity * 0.45 + Vector3.UP * randf_range(3.0, 5.5) * float(sev[2]))
	_shards(v, center, 5)
	return _husk(v, sev)


## A hard knock while still racing: the part on the side that took the hit comes off.
## `local_dir` points from the body's centre toward where the hit landed.
static func knock_off(v: Vehicle, local_dir: Vector3, strength: float) -> void:
	if randf() > strength * 1.4:
		return
	var best: Node3D = null
	var best_score := -INF
	var center := v.center_of_mass
	for p in v.parts:
		if not p.visible:
			continue
		var at := v.to_local(_center_of(p)) - center
		var score := at.normalized().dot(local_dir) + randf_range(-0.35, 0.35)
		if score > best_score:
			best_score = score
			best = p
	if best and best_score > 0.2:
		var push := v.global_basis * local_dir * -randf_range(2.0, 5.0) + Vector3.UP * randf_range(1.5, 3.5)
		detach(v, best, push, "part")


static func _fling(v: Vehicle, node: Node3D, kind: String, center: Vector3, k: float) -> void:
	var dir := _center_of(node) - center
	dir.y = maxf(dir.y, 0.0) + 0.5
	dir = dir.normalized()
	var speed := randf_range(4.0, 9.0) * k if kind != "wheel" else randf_range(6.0, 11.0) * k
	detach(v, node, dir * speed + Vector3.UP * randf_range(1.5, 4.5) * k, kind)


## Turn a piece of the vehicle into a free rigid body with the same look, moving the way that
## part of the vehicle was moving plus `push`. The original is hidden until the respawn.
static func detach(v: Vehicle, node: Node3D, push: Vector3, kind: String) -> RigidBody3D:
	var xf := node.global_transform.orthonormalized()
	var body := RigidBody3D.new()
	body.collision_layer = LAYER_PART
	body.collision_mask = 1 | LAYER_HUSK | LAYER_PART
	var aabb := copy_meshes(v, node, body, xf, 0.45)
	if aabb.size == Vector3.ZERO:
		body.free()
		return null
	_solid(body, aabb, kind)
	body.angular_damp = 0.4
	Debris.of(v.get_tree()).add(body, xf, kind, PART_LIFE + randf_range(-3.0, 3.0))
	var r := _center_of(node) - v.global_position
	body.linear_velocity = v.linear_velocity + v.angular_velocity.cross(r) + push
	var spin := 14.0 if kind == "wheel" else 7.0
	body.angular_velocity = v.angular_velocity + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spin
	if kind == "wheel":
		# Keep it rolling the way it was spinning: a wheel bowling off down the track.
		body.angular_velocity += xf.basis.x * -v.speed / maxf(aabb.size.y * 0.5, 0.2)
	v.hide_piece(node)
	return body


## A piece's collision shape, weight and bounce, from its bounds.
static func _solid(body: RigidBody3D, aabb: AABB, kind: String) -> void:
	var cs := CollisionShape3D.new()
	var mat := PhysicsMaterial.new()
	if kind == "wheel":
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(aabb.size.y, aabb.size.z) * 0.5
		cyl.height = maxf(aabb.size.x, 0.1)
		cs.shape = cyl
		cs.transform = Transform3D(Basis(Vector3.BACK, PI / 2.0), aabb.get_center())
		body.mass = clampf(cyl.radius * cyl.radius * cyl.height * 400.0, 12.0, 80.0)
		mat.bounce = 0.45
		mat.friction = 0.9
		body.continuous_cd = true
	else:
		var box := BoxShape3D.new()
		box.size = aabb.size.max(Vector3.ONE * 0.08)
		cs.shape = box
		cs.position = aabb.get_center()
		var volume := box.size.x * box.size.y * box.size.z
		body.mass = clampf(volume * (450.0 if kind == "rider" else 220.0), 4.0, 120.0)
		mat.bounce = 0.2 if kind != "rider" else 0.05
		mat.friction = 0.7
	body.physics_material_override = mat
	body.add_child(cs)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = aabb.get_center()


## Everything still attached becomes one crumpled rigid body that tumbles on.
static func _husk(v: Vehicle, sev: Array) -> RigidBody3D:
	var xf := v.global_transform
	var body := RigidBody3D.new()
	body.collision_layer = LAYER_HUSK
	body.collision_mask = 1 | 2 | LAYER_HUSK   # not the parts: they start out inside it
	# Wheels and parts that held on are kept as pieces of their own: the blast may yet have them.
	var pieces: Array[Node3D] = []
	var wheel_nodes := {}
	for w in v.wheels:
		if w.node and w.node.visible:
			wheel_nodes[w.node] = w
	for n in wheel_nodes.keys() + v.parts:
		if n.visible:
			pieces.append(n)
	for n in pieces:
		var piece := Node3D.new()
		body.add_child(piece)
		var aabb := copy_meshes(v, n, piece, xf, 0.5)
		piece.set_meta("piece", "wheel" if wheel_nodes.has(n) else "part")
		piece.set_meta("aabb", aabb)
		if wheel_nodes.has(n):
			# Knocked askew on its broken arm, and still something to land on.
			var c := aabb.get_center()
			var lean := Basis.from_euler(Vector3(randf_range(-0.25, 0.25), randf_range(-0.6, 0.6), randf_range(-0.45, 0.45)))
			piece.transform = Transform3D(lean, c - lean * c + Vector3.UP * randf_range(0.0, 0.14))
			var ball := CollisionShape3D.new()
			var s := SphereShape3D.new()
			s.radius = maxf(float(wheel_nodes[n].radius) * 0.85, 0.15)
			ball.shape = s
			ball.position = c
			body.add_child(ball)
			piece.set_meta("ball", ball)
		n.visible = false
	copy_meshes(v, v.get_node("Visual"), body, xf, 0.75, true)
	for n in pieces:
		n.visible = true
	for c in v.get_children():
		if c is CollisionShape3D:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = (c.shape as BoxShape3D).size * Vector3(0.92, 0.85, 0.9)   # crushed
			cs.shape = box
			cs.transform = c.transform
			body.add_child(cs)
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.22
	mat.friction = 0.55
	body.physics_material_override = mat
	body.mass = v.mass * 0.7
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = v.center_of_mass + Vector3.UP * 0.15
	body.angular_damp = 0.12
	body.continuous_cd = true
	Debris.of(v.get_tree()).add(body, xf, "husk", HUSK_LIFE)
	# The front stops and the back doesn't: whatever it was doing before the hit goes into a
	# tumble, tail over nose along the way it was travelling, and some of it carries it on.
	var before := v.impact_velocity
	var fast := clampf(before.length() / 30.0, 0.0, 1.4)
	var along := Vector3(before.x, 0.0, before.z)
	along = along.normalized() if along.length() > 1.0 else -xf.basis.z
	body.linear_velocity = v.linear_velocity.lerp(before, 0.3) + Vector3.UP * (2.2 + 3.8 * fast) * float(sev[2])
	body.angular_velocity = v.angular_velocity * 0.6 + Vector3.UP.cross(along) * (1.2 + 4.2 * fast) * float(sev[2])
	body.angular_velocity += along * randf_range(-2.2, 2.2) * fast + Vector3.UP * randf_range(-2.0, 2.0) * fast
	var tumble := Tumble.new()
	tumble.name = "Tumble"
	tumble.husk = body
	tumble.dust_color = v.dust_color
	tumble.fire_seconds = sev[3]
	tumble.fire_size = clampf(v.def.box.z / 3.5, 0.6, 1.4)
	if randf() < float(sev[4]) or v.is_player:
		tumble.fuse = randf_range(sev[5], sev[6])
	body.add_child(tumble)
	v.get_node("Visual").visible = false
	return body


## The tank goes: most of what was still hanging on to the husk is blown off it, some of it on
## fire, and the husk itself is thrown up and blackened.
static func blow_off(husk: RigidBody3D) -> void:
	var debris := Debris.of(husk.get_tree())
	var lit := 0
	for c in husk.get_children():
		if c is MeshInstance3D:
			c.set_instance_shader_parameter("charred", 1.0)
		if not c.has_meta("piece"):
			continue
		for mi in c.get_children():
			mi.set_instance_shader_parameter("charred", 0.9)
		var kind: String = c.get_meta("piece")
		if randf() > (0.6 if kind == "wheel" else 0.75):
			continue
		var xf := (c as Node3D).global_transform
		var body := RigidBody3D.new()
		body.collision_layer = LAYER_PART
		body.collision_mask = 1 | LAYER_HUSK
		body.add_collision_exception_with(husk)   # it starts out inside the husk
		_solid(body, c.get_meta("aabb"), kind)
		if c.has_meta("ball"):
			c.get_meta("ball").queue_free()
		for mi in c.get_children():
			c.remove_child(mi)
			body.add_child(mi)
		c.queue_free()
		debris.add(body, xf.orthonormalized(), kind, PART_LIFE + randf_range(-3.0, 3.0))
		var out := (xf * (c.get_meta("aabb") as AABB).get_center() - husk.global_position)
		out.y = maxf(out.y, 0.0) + 0.7
		body.linear_velocity = husk.linear_velocity + out.normalized() * randf_range(6.0, 14.0) + Vector3.UP * randf_range(2.0, 6.0)
		body.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 13.0
		if lit < 2 and randf() < 0.5:
			lit += 1
			debris.add_fire(body, randf_range(3.0, 5.0), 0.32)
	husk.linear_velocity += Vector3.UP * randf_range(5.0, 7.5)
	husk.angular_velocity += Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 3.6


## Copy the visible meshes under `node` into `body` (placed at `xf`), keeping their materials
## and the dirt overlay, scorched to `charred`. Returns their bounds in the body's frame.
static func copy_meshes(v: Vehicle, node: Node3D, body: Node3D, xf: Transform3D, charred: float, visible_only := false) -> AABB:
	var inv := xf.affine_inverse()
	var bounds := AABB()
	var first := true
	var list: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		list.push_front(node)
	for src in list:
		var mi_src := src as MeshInstance3D
		if mi_src.mesh == null or (visible_only and not mi_src.is_visible_in_tree()):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mi_src.mesh
		for i in mi_src.mesh.get_surface_count():
			mi.set_surface_override_material(i, mi_src.get_surface_override_material(i))
		mi.material_overlay = mi_src.material_overlay
		for i in mi_src.get_blend_shape_count():
			mi.set_blend_shape_value(i, mi_src.get_blend_shape_value(i))
		mi.transform = inv * mi_src.global_transform
		body.add_child(mi)
		mi.set_instance_shader_parameter("dirt", maxf(v.dirt, 0.3))
		mi.set_instance_shader_parameter("mud", v.mud)
		mi.set_instance_shader_parameter("charred", charred)
		var b := mi.transform * mi_src.mesh.get_aabb()
		bounds = b if first else bounds.merge(b)
		first = false
	return bounds


## Small bits of scrap: bolts, brackets and shards of plate, painted like the vehicle.
static func _shards(v: Vehicle, center: Vector3, count: int) -> void:
	var paint := VehicleMaterials.paint(v.paint)
	var metal := VehicleMaterials.role("rust")
	var debris := Debris.of(v.get_tree())
	for i in count:
		var body := RigidBody3D.new()
		body.collision_layer = LAYER_PART
		body.collision_mask = 1 | LAYER_HUSK
		var size := Vector3(randf_range(0.12, 0.5), randf_range(0.02, 0.08), randf_range(0.12, 0.6))
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = paint if i % 2 == 0 else metal
		body.add_child(mi)
		body.mass = 3.0
		var at := Transform3D(Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)), center + Vector3(randf_range(-0.8, 0.8), 0.6, randf_range(-0.8, 0.8)))
		debris.add(body, at, "shard", 10.0)
		body.linear_velocity = v.linear_velocity * 0.7 + Vector3(randf_range(-8, 8), randf_range(5, 13), randf_range(-8, 8))
		body.angular_velocity = Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))


static func _center_of(node: Node3D) -> Vector3:
	var mi := node as MeshInstance3D
	if mi and mi.mesh:
		return mi.global_transform * mi.mesh.get_aabb().get_center()
	return node.global_position
