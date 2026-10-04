extends Node3D

## Air control check: each class takes the same ramp flat out, three ways:
##   ai      driven like an AI car (not the player's)
##   player  the player's vehicle, throttle held, hands off the pitch control
##   lean    the player's vehicle, pitching nose-down on purpose
## The first two must fly the same (holding the gas must not pitch the player's vehicle), and
## the third must pitch. Prints the lowest the nose pointed in the air (0 level, -1 straight
## down) and PASS/FAIL.
##   godot --headless --path . res://tools/air_test.tscn

const MODES := ["ai", "player", "lean"]
var vs: Array[Vehicle] = []
var mode := {}
var worst := {}
var t := 0.0


func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000, 2, 2000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	add_child(ground)
	for i in VehicleDefs.ALL.size() * MODES.size():
		var ramp := StaticBody3D.new()
		var rs := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		rb.size = Vector3(8, 1, 14)
		rs.shape = rb
		ramp.add_child(rs)
		ramp.position = Vector3(i * 30.0, 1.2, -150.0)
		ramp.rotation.x = deg_to_rad(14.0)
		add_child(ramp)
		var v := Vehicle.new()
		v.def = VehicleDefs.ALL[i / MODES.size()]
		mode[v] = MODES[i % MODES.size()]
		v.is_player = mode[v] != "ai"
		v.position = Vector3(i * 30.0, 0.1, 0.0)
		add_child(v)
		v.controls_locked = false
		vs.append(v)
		worst[v] = 1.0


func _physics_process(delta: float) -> void:
	t += delta
	for v in vs:
		v.throttle_in = 1.0
		v.lean_in = 1.0 if mode[v] == "lean" else 0.0
		if not v.grounded and not v.is_wrecked:
			worst[v] = minf(worst[v], (-v.global_basis.z).y)
	if t > 11.0:
		var ok := true
		for i in range(0, vs.size(), MODES.size()):
			var ai: float = worst[vs[i]]
			var player: float = worst[vs[i + 1]]
			var lean: float = worst[vs[i + 2]]
			var same := absf(ai - player) < 0.05
			var pitches := lean < ai - 0.3
			ok = ok and same and pitches
			print("%-5s nose in the air: ai %.2f  player %.2f  leaning %.2f   %s" % [vs[i].def.id, ai, player, lean, "ok" if same and pitches else "WRONG"])
		print("AIR TEST ", "PASS" if ok else "FAIL")
		get_tree().quit()
