extends Node3D

## Close look at damage and crashes. First every vehicle dented from each side in turn, then one
## vehicle sent tumbling past the camera until it blows up. Saves pictures and quits.
##   DR_SHOTS=<dir> [DR_VEHICLE=rally] [DR_ONLY=dents|boom] [DR_SPEED=26] godot --path . res://tools/crash_view.tscn
## With --write-movie leave DR_SHOTS out and set DR_ONLY=boom.

var _dir := OS.get_environment("DR_SHOTS")
var _cam: Camera3D


func _ready() -> void:
	WorldEnv.build(self)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 2, 600)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	var gm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	gm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/red_sand/diff.jpg")
	mat.uv1_scale = Vector3(120, 120, 120)
	gm.material_override = mat
	ground.add_child(gm)
	add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	add_child(_cam)
	_cam.current = true
	var only := OS.get_environment("DR_ONLY")
	if only != "boom":
		await _dents()
	if only != "dents":
		await _boom()
	get_tree().quit()


func _vehicle(id: String, at: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.def = VehicleDefs.by_id(id)
	v.paint = v.def.paint
	v.position = at
	add_child(v)
	return v


func _shot(name: String) -> void:
	if _dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_dir.path_join(name + ".jpg"), 0.88)


func _dents() -> void:
	var ids := ["buggy", "rally", "plugger", "rig", "atv", "bike"]
	var cars: Array[Vehicle] = []
	for i in ids.size():
		cars.append(_vehicle(ids[i], Vector3((i % 3) * 5.0 - 5.0, 1.2, -(i / 3) * 7.5)))
	_cam.position = Vector3(-7.5, 5.5, -19.5)
	_cam.look_at(Vector3(-0.5, 0.6, -4.0))
	await get_tree().create_timer(1.2).timeout
	for side in ["", "front", "left", "roof", "rear"]:
		if side == "rear":
			_cam.position = Vector3(7.5, 5.5, 11.0)
			_cam.look_at(Vector3(0.5, 0.6, -4.0))
		for v in cars:
			for s in v.dents:
				v.dents[s] = 1.0 if s == side else 0.0
			v._show_dents()
		await get_tree().create_timer(0.15).timeout
		await _shot("dent_" + (side if side != "" else "0"))
	for v in cars:
		v.queue_free()


func _boom() -> void:
	var speed := float(OS.get_environment("DR_SPEED")) if OS.has_environment("DR_SPEED") else 26.0
	var v := _vehicle(OS.get_environment("DR_VEHICLE") if OS.has_environment("DR_VEHICLE") else "rally", Vector3(0, 1.0, 16.0))
	v.is_player = true
	await get_tree().create_timer(0.8).timeout
	v.controls_locked = false
	v.linear_velocity = Vector3(0, 0, -speed)
	v._prev_vel = v.linear_velocity
	_cam.position = Vector3(-13.0, 2.2, -13.0)
	_cam.look_at(Vector3(0, 2.0, 0.0))
	await get_tree().create_timer(0.35).timeout
	v.impact_velocity = v.linear_velocity
	v._dent(Vector3(0.2, 0.0, -1.0).normalized(), 0.8, 1.0)
	v.linear_velocity *= 0.5
	v.wreck("crash")
	var husk := v.husk
	var tumble := husk.get_node("Tumble") as Tumble
	tumble.dust_color = Tumble.airborne(v.dust_color)
	tumble.blew_up.connect(func(at: Vector3, going: Vector3):
		var e := preload("res://scripts/explosion.gd").new()
		e.dust_color = tumble.dust_color
		e.drift = going * 0.6
		add_child(e)
		e.burst(at, 1.0))
	var t := 0.0
	var n := 0
	while t < 4.6:
		await get_tree().process_frame
		t += get_process_delta_time()
		if v.is_wrecked and t > 2.8:
			v._wreck_time = 5.0
		if is_instance_valid(husk):
			_cam.look_at(_cam.position + (-_cam.basis.z).slerp((husk.global_position + Vector3.UP * 2.6 - _cam.position).normalized(), 0.12))
		if t > n * 0.2:
			n += 1
			await _shot("boom_%02d" % n)
