extends Node3D

## Doppler check: a buggy engine held at steady revs, pitched by EngineAudio.doppler_pitch the
## way the game does it, recorded off the master bus in phases:
##   still   engine 15 m in front of a still camera (the reference pitch)
##   pass    camera still, engine drives past 15 m away at SPEED
##   follow  camera follows 10 m behind the engine at SPEED, like the chase cam on your own car
## DR_SCENE=overtake makes the pass a race overtake instead: you (the camera) at 30 m/s, the
## rival at 40 m/s, 5 m to the side, from 40 m behind to 40 m ahead. DR_DOPPLER_SCALE=<x>
## sets the exaggeration (0 is no Doppler, 1 is real life; the game uses 1.5).
## DR_GODOT_DOPPLER=1 uses Godot's own Doppler tracking instead (player and camera), for comparison.
## DR_FIXED_PITCH=<ratio> holds pitch_scale there throughout: compare its still phase with a 1.0
## run to see whether the sound engine follows pitch_scale at all. DR_WOBBLE=<amount> swings it
## around 1 all the time instead, as in a race. DR_GEN=tyre tests the tyre generator
## (on gravel, or DR_SNOW=<0..1> for its snow input).
##   godot --path . res://tools/doppler_test.tscn   ->  <DR_SHOTS>/doppler_<phase>.wav
## tools/doppler_measure.py reads them and prints the pitch shifts.

const SPEED := 40.0
const PHASES := [["still", 2.5], ["pass", 6.0], ["follow", 3.0]]
const SETTLE := 0.4   ## seconds after a phase starts before recording (the teleport into place)

var _cam: Camera3D
var _src: Node3D
var _pb
var _rec: AudioEffectRecord
var _phase := -1
var _t := 0.0
var _out := ""
var _recording := false
var _player: AudioStreamPlayer3D
var _godot := OS.get_environment("DR_GODOT_DOPPLER") == "1"
var _overtake := OS.get_environment("DR_SCENE") == "overtake"
var _scale := float(OS.get_environment("DR_DOPPLER_SCALE")) if OS.has_environment("DR_DOPPLER_SCALE") else EngineAudio.DOPPLER_SCALE


## This phase's length: an overtake takes 8 s (10 m/s faster, 80 m to cover).
func _dur() -> float:
	if PHASES[_phase][0] == "pass" and _overtake:
		return 8.0
	return PHASES[_phase][1]


func _ready() -> void:
	_out = OS.get_environment("DR_SHOTS") if OS.has_environment("DR_SHOTS") else "user://"
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.current = true
	if _godot:
		_cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	_src = Node3D.new()
	add_child(_src)
	# DR_GEN=tyre tests the tyre generator instead of the engine.
	var tyre := OS.get_environment("DR_GEN") == "tyre"
	var gen = ClassDB.class_call_static("SoundGenerator", "create", "tyre" if tyre else "piston")
	gen.preset = "Knobbly" if tyre else "Blown V8"
	var p := AudioStreamPlayer3D.new()
	p.stream = gen
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.unit_size = 30.0
	p.max_distance = 1000.0
	if _godot:
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	_src.add_child(p)
	_player = p
	p.play()
	_pb = p.get_stream_playback()
	if not tyre:
		_pb.set_param("engine/external_rpm", 1.0)
	_rec = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _rec)
	var amp := AudioEffectAmplify.new()
	amp.volume_db = -80.0   # silent speakers; the recorder is before this
	AudioServer.add_bus_effect(0, amp)
	_next()


func _next() -> void:
	if _recording:
		_rec.set_recording_active(false)
		_rec.get_recording().save_to_wav(_out.path_join("doppler_%s.wav" % PHASES[_phase][0]))
		_recording = false
	_phase += 1
	_t = 0.0
	if _phase >= PHASES.size():
		print("DOPPLER TEST DONE", " (Godot's own Doppler)" if _godot else "")
		get_tree().quit()


func _physics_process(delta: float) -> void:
	if _phase >= PHASES.size():
		return
	if OS.get_environment("DR_GEN") == "tyre":
		_pb.set_inputs({"speed": 0.7, "slip": 0.2, "load": 0.5, "surface": 0.25, "snow": float(OS.get_environment("DR_SNOW")) if OS.has_environment("DR_SNOW") else 0.0})
	else:
		_pb.set_inputs({"rpm": 0.45, "throttle": 0.6, "load": 0.5})
	_t += delta
	var name: String = PHASES[_phase][0]
	var run := _t - SETTLE
	var src_vel := Vector3.ZERO
	var cam_vel := Vector3.ZERO
	match name:
		"still":
			_cam.global_position = Vector3.ZERO
			_src.global_position = Vector3(0, 0, -15)
		"pass":
			if _overtake:
				# Driving along -z: you at 30 m/s with the camera 6 m behind and 2.5 m up, the
				# rival at 40 m/s in the next lane.
				var you := Vector3(0, 0, -30.0 * run)
				_cam.global_position = you + Vector3(0, 2.5, 6)
				cam_vel = Vector3(0, 0, -30.0)
				_src.global_position = Vector3(5, 0, 40.0 - 40.0 * run)
				src_vel = Vector3(0, 0, -40.0)
			else:
				_cam.global_position = Vector3.ZERO
				_src.global_position = Vector3(-SPEED * _dur() * 0.5 + SPEED * run, 0, -15)
				src_vel = Vector3(SPEED, 0, 0)
		"follow":
			var p := Vector3(0, 0, -SPEED * run)
			_cam.global_position = p
			_src.global_position = p + Vector3(0, 0, -10)
			src_vel = Vector3(0, 0, -SPEED)
			cam_vel = src_vel
	if OS.has_environment("DR_WOBBLE"):
		# A ratio that never sits still, like a vehicle's in a race: +-DR_WOBBLE around 1.
		_player.pitch_scale = 1.0 + float(OS.get_environment("DR_WOBBLE")) * sin(TAU * 0.7 * Time.get_ticks_msec() / 1000.0)
	elif OS.has_environment("DR_FIXED_PITCH"):
		_player.pitch_scale = float(OS.get_environment("DR_FIXED_PITCH"))
	elif not _godot:
		_player.pitch_scale = EngineAudio.doppler_pitch(_src.global_position, src_vel, _cam.global_position, cam_vel, _scale)
	_cam.look_at(_cam.global_position + Vector3.FORWARD, Vector3.UP)
	if run >= 0.0 and not _recording:
		_rec.set_recording_active(true)
		_recording = true
	if _t >= SETTLE + _dur():
		_next()
