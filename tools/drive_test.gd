extends Node3D

## Headless physics check: each vehicle class on flat ground with a ramp. Accelerates,
## turns, brakes, jumps; prints its state. Run:
##   godot --headless --path . res://tools/drive_test.tscn

var vehicles: Array[Vehicle] = []
var t := 0.0


func _ready() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000, 2, 2000)
	shape.shape = box
	shape.position.y = -1.0
	ground.add_child(shape)
	add_child(ground)
	# A ramp 150 m ahead of each lane.
	for i in VehicleDefs.ALL.size():
		var ramp := StaticBody3D.new()
		var rs := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		rb.size = Vector3(8, 1, 14)
		rs.shape = rb
		ramp.add_child(rs)
		ramp.position = Vector3(i * 30.0, 1.2, -150.0)
		ramp.rotation.x = deg_to_rad(14.0)
		add_child(ramp)
	for i in VehicleDefs.ALL.size():
		var v := Vehicle.new()
		v.def = VehicleDefs.ALL[i]
		v.position = Vector3(i * 30.0, 1.5, 0.0)
		add_child(v)
		v.controls_locked = false
		v.landed.connect(func(impact): print("  %s landed %.1f m/s" % [v.def.id, impact]))
		v.wrecked.connect(func(r): print("  %s WRECKED (%s) at t=%.1f" % [v.def.id, r, t]))
		vehicles.append(v)


func _physics_process(delta: float) -> void:
	t += delta
	for v in vehicles:
		v.throttle_in = 1.0 if t < 9.0 or t > 14.0 else 0.0
		v.brake_in = 1.0 if t > 9.0 and t < 11.0 else 0.0
		v.steer_in = 0.8 if t > 11.0 and t < 14.0 else 0.0
		v.boost_in = t > 4.0 and t < 6.0
	if fmod(t, 0.5) < delta:
		for v in vehicles:
			var up := v.global_transform.basis.y
			print("t=%4.1f %-5s pos=(%6.1f %5.1f %7.1f) spd=%5.1f gear=%d rpm=%.2f gnd=%d slip=%.2f heat=%.2f up=%.2f" % [t, v.def.id, v.global_position.x, v.global_position.y, v.global_position.z, v.speed, v.gear, v.rpm, v.wheels_on_ground, v.slip, v.heat, up.y])
	if t > 18.0:
		get_tree().quit()
