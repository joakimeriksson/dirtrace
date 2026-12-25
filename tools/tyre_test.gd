extends Node3D

## Tyre-wall check: a buggy and a rig drive flat out into tyre walls. They should slow down,
## send tyres flying, and not wreck. DR_SHOTS=<dir> saves frames.

class FlatGround:
	var snowy := false
	var growth_image: Image = null

	func height_at(_x: float, _z: float) -> float:
		return 0.0


class BareTrack:
	var env := {}
	var props := {}


class StandIn:
	var terrain := FlatGround.new()
	var track := BareTrack.new()


var vehicles: Array[Vehicle] = []
var t := 0.0
var _n := 0
var _shot_t := 0.0
var _speeds := {}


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
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.race = StandIn.new()
	scenery._materials()
	scenery._tyres([[0.0, 0.0, -90.0, 1.0, 0.0], [14.0, 0.0, -90.0, 1.0, 0.0]])
	for i in 2:
		var v := Vehicle.new()
		v.def = VehicleDefs.ALL[i]
		v.paint = v.def.paint
		v.position = Vector3(i * 14.0, 1.0, 0.0)
		add_child(v)
		v.controls_locked = false
		v.wrecked.connect(func(r): print("  %s WRECKED (%s)" % [v.def.id, r]))
		vehicles.append(v)
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.set_target(vehicles[0])
	cam.current = true


func _physics_process(delta: float) -> void:
	t += delta
	for v in vehicles:
		v.throttle_in = 1.0 if t < 7.0 else 0.0
		v.brake_in = 0.0
	if fmod(t, 0.25) < delta and t > 3.0 and t < 6.0:
		var line := "t=%.2f" % t
		for v in vehicles:
			line += "  %s z=%.1f spd=%.1f" % [v.def.id, v.global_position.z, v.speed]
		print(line, "  debris=", get_tree().get_nodes_in_group("debris").size())
	if t > 8.0:
		get_tree().quit()


func _process(delta: float) -> void:
	if not OS.has_environment("DR_SHOTS"):
		return
	_shot_t += delta
	if t > 3.6 and _shot_t > 0.15 and _n < 12:
		_shot_t = 0.0
		_n += 1
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("DR_SHOTS").path_join("tyre_%02d.jpg" % _n), 0.85)
