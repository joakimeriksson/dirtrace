extends Node
## What the race scene is made of: mesh surfaces (each is a draw call, again for its overlay and for
## every shadow cascade it falls in), by group.   godot --headless --path . res://tools/draw_census.tscn

func _ready() -> void:
	OS.set_environment("DR_AUTOPILOT", "1")
	var race: Node = load("res://scenes/race.tscn").instantiate()
	add_child(race)
	await get_tree().create_timer(3.0).timeout
	var count := {}
	var stack: Array = [[race, ""]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		var node: Node = top[0]
		var key: String = top[1]
		if node is Vehicle:
			key = "vehicle " + str(node.def.id)
		elif key == "" and node != race:
			key = node.get_script().resource_path.get_file() if node.get_script() else str(node.name).rstrip("0123456789@")
		if node is GeometryInstance3D and node.is_visible_in_tree():
			var mesh: Mesh = node.mesh if node is MeshInstance3D else (node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh else null)
			var c: Dictionary = count.get_or_add(key, {"nodes": 0, "surfaces": 0, "shadow": 0, "overlay": 0, "far": 0})
			var n := mesh.get_surface_count() if mesh else 1
			c.nodes += 1
			c.surfaces += n
			c.shadow += n if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else 0
			c.overlay += n if node.material_overlay else 0
			c.far += n if node.visibility_range_end == 0.0 else 0
		for child in node.get_children():
			stack.append([child, key])
	var keys := count.keys()
	keys.sort_custom(func(a, b): return count[a].surfaces > count[b].surfaces)
	for k in keys.slice(0, 24):
		print("%-28s %s" % [k, count[k]])
	get_tree().quit()
