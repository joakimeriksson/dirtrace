extends Node
var n := 0
func _physics_process(_d):
	n += 1
	var race = get_tree().current_scene
	if race == null or not ("vehicles" in race) or race.vehicles.is_empty():
		return
	var v = race.vehicles[0]
	if n % 12 == 0 and n < 400:
		print("f=%d pos=%s vel=%s sleep=%s freeze=%s mass=%.0f inertia=%s gs=%.2f contacts=%d" % [n, v.global_position, v.linear_velocity, v.sleeping, v.freeze, v.mass, PhysicsServer3D.body_get_direct_state(v.get_rid()).inverse_inertia, v.gravity_scale, v.get_contact_count()])
