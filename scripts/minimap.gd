class_name Minimap
extends Control

## The track from above in a corner of the HUD: the main loop and its branches, the start line,
## and a dot per racer in their paint colour, with the player as an arrow pointing the way
## they're driving. North-up, so the shape of the track stays put and can be learned.
##
## Plain 2D drawing, no second camera. The track is drawn once and kept by the renderer; only
## the racers' dots, on a child layer, are redrawn each frame.

const BONE := Color(0.95, 0.88, 0.74)
const RUST := Color(0.86, 0.42, 0.14)
const INK := Color(0.06, 0.045, 0.035)

var race: Race
var _main := PackedVector2Array()
var _branches: Array[PackedVector2Array] = []
var _start: Array[Vector2] = []    ## the start line's two ends
var _origin := Vector2.ZERO       ## world x,z at the map's centre
var _scale := 1.0                 ## map pixels per metre


func setup(p_race: Race) -> void:
	race = p_race
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track: Track = race.track
	# Fit the whole track, branches included, into the box with a margin.
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var lines: Array = [track.main]
	lines.append_array(track.branches)
	for line in lines:
		for p in (line as Track.Line).points:
			lo = lo.min(Vector2(p.x, p.z))
			hi = hi.max(Vector2(p.x, p.z))
	_origin = (lo + hi) * 0.5
	var span := maxf(hi.x - lo.x, hi.y - lo.y)
	_scale = (minf(size.x, size.y) - 28.0) / maxf(span, 1.0)
	_main = _polyline(track.main, true)
	for b in track.branches:
		_branches.append(_polyline(b, false))
	var f := track.main.frame(0)
	var half: float = track.main.width[0] * 0.9
	_start = [_to_map(f.origin - f.basis.x * half), _to_map(f.origin + f.basis.x * half)]


func _polyline(line: Track.Line, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	# Every third sample (6 m apart) is plenty at this size.
	for i in range(0, line.size(), 3):
		out.append(_to_map(line.points[i]))
	if closed:
		out.append(out[0])
	else:
		out.append(_to_map(line.points[line.size() - 1]))
	return out


func _to_map(p: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(p.x, p.z) - _origin) * _scale


var _dots: Control
var _disc: Texture2D   ## a white disc, tinted per dot: cheaper than draw_circle's geometry


static func _disc_texture() -> Texture2D:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf(n * 0.5 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _ready() -> void:
	_disc = _disc_texture()
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dots.draw.connect(_draw_racers)
	add_child(_dots)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_dots.queue_redraw()


## The panel and the track: drawn once (and again only if the HUD is resized).
func _draw() -> void:
	if race == null:
		return
	# Backing: a dark rounded panel so the line reads over any sky or ground.
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(INK.r, INK.g, INK.b, 0.55)
	panel.set_corner_radius_all(14)
	panel.border_color = Color(RUST.r, RUST.g, RUST.b, 0.55)
	panel.set_border_width_all(2)
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	# Track: a dark outline under a bone line; branches thinner and dimmer.
	for b in _branches:
		draw_polyline(b, INK, 6.0, true)
	draw_polyline(_main, INK, 8.0, true)
	for b in _branches:
		draw_polyline(b, Color(BONE.r, BONE.g, BONE.b, 0.55), 3.0, true)
	draw_polyline(_main, BONE, 4.0, true)
	draw_line(_start[0], _start[1], Color.WHITE, 3.0, true)


## Racers: rivals as dots in their paint, then the player on top as an arrow.
func _draw_racers() -> void:
	if race == null:
		return
	var c := _dots
	for v in race.vehicles:
		if v == race.player:
			continue
		var at := _to_map(v.global_position)
		var col := v.paint.lightened(0.25)
		if v.is_wrecked:
			col = Color(0.5, 0.5, 0.5, 0.6)
		c.draw_texture_rect(_disc, Rect2(at - Vector2(6.5, 6.5), Vector2(13, 13)), false, INK)
		c.draw_texture_rect(_disc, Rect2(at - Vector2(4.5, 4.5), Vector2(9, 9)), false, col)
	var p := race.player
	if p:
		var at := _to_map(p.global_position)
		var fwd := Vector2(-p.global_basis.z.x, -p.global_basis.z.z).normalized()
		var side := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([at + fwd * 11.0, at - fwd * 7.0 + side * 7.5, at - fwd * 3.5, at - fwd * 7.0 - side * 7.5])
		var outline := PackedVector2Array([at + fwd * 14.0, at - fwd * 9.5 + side * 10.0, at - fwd * 5.0, at - fwd * 9.5 - side * 10.0])
		c.draw_colored_polygon(outline, INK)
		c.draw_colored_polygon(tri, RUST if not p.is_wrecked else Color(0.6, 0.6, 0.6))
