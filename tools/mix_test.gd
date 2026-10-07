extends Node3D

## Mix check: how loud a rival is next to your own engine, by distance. Your buggy and a rival
## buggy idle side by side on flat ground under the chase camera; the rival is moved out to
## each distance in turn and the Engines bus (engines and tyres) recorded for 2 s at each.
## Run it twice, once per DR_ENGINE_SOLO, and compare with tools/mix_measure.py:
##   DR_ENGINE_SOLO=player DR_SHOTS=<dir> godot --path . res://tools/mix_test.tscn
##   DR_ENGINE_SOLO=rivals DR_SHOTS=<dir> godot --path . res://tools/mix_test.tscn

const DISTANCES := [5.0, 15.0, 30.0, 60.0, 120.0]   ## metres to the side of your car
const SETTLE := 1.0
const RECORD := 2.0

var _you: Vehicle
var _rival: Vehicle
var _rec: AudioEffectRecord
var _i := -1
var _t := 0.0
var _out := ""


func _ready() -> void:
	_out = OS.get_environment("DR_SHOTS") if OS.has_environment("DR_SHOTS") else "user://"
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	add_child(ground)
	_you = _vehicle(true, Vector3(0, 0.05, 0))
	_rival = _vehicle(false, Vector3(DISTANCES[0], 0.05, 0))
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.set_target(_you)
	cam.current = true
	_rec = AudioEffectRecord.new()
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Engines"), _rec)
	var amp := AudioEffectAmplify.new()
	amp.volume_db = -80.0   # silent speakers; the recorder is on the Engines bus, before this
	AudioServer.add_bus_effect(0, amp)
	_next()


func _vehicle(player: bool, at: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.def = VehicleDefs.BUGGY
	v.is_player = player
	add_child(v)
	v.global_position = at
	var ea := EngineAudio.new()
	ea.name = "EngineAudio"
	v.add_child(ea)
	return v


func _next() -> void:
	if _i >= 0:
		_rec.set_recording_active(false)
		_rec.get_recording().save_to_wav(_out.path_join("mix_%d.wav" % int(DISTANCES[_i])))
	_i += 1
	_t = 0.0
	if _i >= DISTANCES.size():
		print("MIX TEST DONE solo=", OS.get_environment("DR_ENGINE_SOLO"))
		get_tree().quit()
		return
	_rival.global_position = Vector3(DISTANCES[_i], 0.05, 0)
	_rival.linear_velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if _i >= DISTANCES.size():
		return
	_t += delta
	if _t >= SETTLE and not _rec.is_recording_active():
		_rec.set_recording_active(true)
	if _t >= SETTLE + RECORD:
		_next()
