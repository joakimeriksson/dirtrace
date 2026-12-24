extends Node3D

## Crash check: each class drives flat out into a wall, and a fourth cooks its engine on
## boost. Prints what breaks off; with DR_SHOTS=<dir> also saves frames of the crashes.
##   DR_SHOTS=<dir> godot --path . res://tools/crash_test.tscn

var vehicles: Array[Vehicle] = []
var cam: ChaseCamera
var t := 0.0
var _shot_t := 0.0
var _n := 0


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
	var wall := StaticBody3D.new()
	var ws := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(120, 4, 2)
	ws.shape = wb
	wall.add_child(ws)
	var wm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = wb.size
	wm.mesh = bm
	wall.add_child(wm)
	wall.position = Vector3(20, 2, -140)
	wall.set_meta("sound", "metal")
	add_child(wall)
	var ids := ["buggy", "rig", "bike", "buggy"]
	for i in ids.size():
		var v := Vehicle.new()
		v.def = VehicleDefs.by_id(ids[i])
		v.paint = v.def.paint
		v.position = Vector3(i * 12.0, 1.0, 0.0)
		v.respawn_query = func(_v): return Transform3D(Basis(), Vector3(i * 12.0, 1.5, 10.0))
		add_child(v)
		v.controls_locked = false
		v.wrecked.connect(_on_wreck.bind(v))
		vehicles.append(v)
	cam = ChaseCamera.new()
	cam.far = 2000.0
	add_child(cam)
	cam.set_target(vehicles[int(OS.get_environment("DR_FOLLOW")) if OS.has_environment("DR_FOLLOW") else 0])
	cam.current = true


func _on_wreck(reason: String, v: Vehicle) -> void:
	var lost := 0
	for p in v.parts:
		if not p.visible:
			lost += 1
	var wheels_off := 0
	var seen := {}
	for w in v.wheels:
		if w.node and not seen.has(w.node):
			seen[w.node] = true
			if not w.node.visible:
				wheels_off += 1
	print("t=%.2f %s WRECKED (%s): %d/%d parts off, %d wheels off, husk=%s, debris=%d" % [t, v.def.id, reason, lost, v.parts.size(), wheels_off, v.husk != null, get_tree().get_nodes_in_group("debris").size()])
	var size: float = {"overheat": 1.5, "flipped": 0.7}.get(reason, 1.0)
	(v.husk.get_node("Tumble") as Tumble).blew_up.connect(func(at: Vector3, _going: Vector3):
		print("t=%.2f %s BLEW UP, debris=%d" % [t, v.def.id, get_tree().get_nodes_in_group("debris").size()])
		var e := preload("res://scripts/explosion.gd").new()
		add_child(e)
		e.burst(at, size))


func _physics_process(delta: float) -> void:
	t += delta
	for i in vehicles.size():
		var v := vehicles[i]
		v.throttle_in = 1.0
		v.boost_in = i == 3 or t > 3.0
	if t > 14.0:
		get_tree().quit()


func _process(delta: float) -> void:
	if not OS.has_environment("DR_SHOTS"):
		return
	_shot_t += delta
	if t > 3.5 and _shot_t > 0.2 and _n < 40:
		_shot_t = 0.0
		_n += 1
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_jpg(OS.get_environment("DR_SHOTS").path_join("crash_%02d.jpg" % _n), 0.85)
