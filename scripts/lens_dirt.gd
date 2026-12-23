class_name LensDirt
extends CanvasLayer

## Mud, water and snow spattering the camera: from the player's own wheels, from landing in it,
## and from driving in another machine's spray.

const COLORS := {
	Vehicle.Surface.MUD: Color(0.17, 0.125, 0.085),
	Vehicle.Surface.WATER: Color(0.42, 0.38, 0.32),
	Vehicle.Surface.POWDER: Color(0.88, 0.92, 0.97),
}

var player: Vehicle
var _amount := 0.0
var _mat: ShaderMaterial
var _rect: ColorRect


func setup(v: Vehicle) -> void:
	player = v
	name = "LensDirt"
	layer = 0   # under the HUD
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/lens_dirt.gdshader")
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)
	v.landed.connect(func(impact: float) -> void:
		if COLORS.has(v.surface):
			_amount = minf(_amount + impact * 0.06, 1.0))


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var on := _source(player, 1.0)
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v == player or not v is Vehicle:
			continue
		# Close behind someone, their roost comes straight at us.
		var ahead: Vector3 = player.global_transform.affine_inverse() * (v as Vehicle).global_position
		if ahead.z < -3.0 and ahead.z > -22.0 and absf(ahead.x) < 4.0:
			on = maxf(on, _source(v, 1.0 - absf(ahead.z) / 26.0))
	_amount = move_toward(_amount, on, delta * (0.9 if on > _amount else 0.25))
	_rect.visible = _amount > 0.02
	if _rect.visible:
		_mat.set_shader_parameter("amount", _amount)
		var size := _rect.size
		_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))


func _source(v: Vehicle, near: float) -> float:
	if not v.grounded or not COLORS.has(v.surface):
		return 0.0
	_mat.set_shader_parameter("color", COLORS[v.surface])
	return clampf(absf(v.speed) / 28.0, 0.0, 1.0) * near * (0.85 if v.surface == Vehicle.Surface.MUD else 0.6)
