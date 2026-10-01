class_name PlayerDriver
extends Node

## Feeds keyboard/gamepad input into the parent Vehicle.

@onready var vehicle: Vehicle = get_parent()


func _physics_process(_delta: float) -> void:
	vehicle.throttle_in = Input.get_action_strength("accelerate")
	vehicle.brake_in = Input.get_action_strength("brake")
	vehicle.steer_in = Input.get_axis("steer_left", "steer_right")
	vehicle.lean_in = Input.get_axis("lean_back", "lean_forward")
	vehicle.handbrake_in = Input.is_action_pressed("handbrake")
	vehicle.boost_in = Input.is_action_pressed("boost")
	if Input.is_action_just_pressed("reset") and not vehicle.is_wrecked and not vehicle.controls_locked:
		vehicle.respawn()
