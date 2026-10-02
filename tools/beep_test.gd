extends Node

## Overheat warning check: holds the player's engine hot during a race and lets the log show
## the beeps. Run with DR_AUTOPILOT=1 DR_SFX_LOG=1.

var t := 0.0


var race: Race


func _ready() -> void:
	race = load("res://scenes/race.tscn").instantiate()
	add_child(race)


func _physics_process(delta: float) -> void:
	if race == null or not race.started:
		return
	t += delta
	race.player.heat = clampf(0.6 + t * 0.12, 0.0, 0.99)
	if t > 4.0:
		get_tree().quit()
