class_name PlayerDriver
extends Node

## Feeds keyboard/gamepad input into the parent Vehicle.

@onready var vehicle: Vehicle = get_parent()


func _ready() -> void:
	vehicle.assisted = true


func _exit_tree() -> void:
	vehicle.assisted = false


func _physics_process(_delta: float) -> void:
	vehicle.throttle_in = Input.get_action_strength("accelerate")
	vehicle.brake_in = Input.get_action_strength("brake")
	var steer := Input.get_axis("steer_left", "steer_right")
	# A response curve for vehicles that want one: small stick movements make small corrections.
	var expo: float = vehicle.def.get("steer_expo", 1.0)
	vehicle.steer_in = signf(steer) * pow(absf(steer), expo)
	vehicle.lean_in = Input.get_axis("lean_back", "lean_forward")
	vehicle.handbrake_in = Input.is_action_pressed("handbrake")
	vehicle.boost_in = Input.is_action_pressed("boost")
	if Input.is_action_just_pressed("reset") and not vehicle.controls_locked:
		vehicle.reset_to_track()
