class_name Track
extends RefCounted

## A baked track's racing lines (tracks/<name>/track.json): the main loop and an optional
## branch that leaves and rejoins it. Samples are `step` metres apart along the line.
## Everything that needs to know "where along the lap is this?" asks here.

class Line:
	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var rights := PackedVector3Array()
	var width := PackedFloat32Array()
	var radius := PackedFloat32Array()
	var bank := PackedFloat32Array()
	## The ground under each sample (a Vehicle.Surface), filled in once the terrain is loaded.
	var surfaces := PackedInt32Array()
	var closed := true
	## Branch only: the main-loop sample each branch sample stands for (for lap progress),
	## the main samples where it leaves and rejoins, and what sort of route it is.
	var main_index := PackedInt32Array()
	var from := -1
	var to := -1
	var name := ""
	var kind := "dirt"

	func size() -> int:
		return points.size()

	func at(i: int) -> int:
		return posmod(i, points.size()) if closed else clampi(i, 0, points.size() - 1)

	func frame(i: int) -> Transform3D:
		i = at(i)
		var t := tangents[i]
		var r := rights[i]
		var up := r.cross(t).normalized()
		return Transform3D(Basis(r, up, -t), points[i])

	func nearest(p: Vector3, hint: int, window: int) -> int:
		var best := hint
		var best_d := INF
		var n := points.size()
		if hint < 0:
			for i in n:
				var d := points[i].distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = i
			return best
		for k in range(-window, window + 1):
			var i := at(hint + k)
			var d := points[i].distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = i
		return best


## How many main-loop samples past a fork a vehicle can still be picked up as being on the
## branch. A driver heading for a branch keeps aiming at it for this long.
const FORK_REACH := 80

var id := ""
var name := ""
var blurb := ""
var laps := 3
var step := 2.0
var main := Line.new()
var branches: Array[Line] = []
var props := {}
var env := {}
var info := {}


static func load_from(dir: String) -> Track:
	var t := Track.new()
	var text := FileAccess.get_file_as_string(dir.path_join("track.json"))
	t.info = JSON.parse_string(text)
	t.id = t.info.get("id", dir.get_file())
	t.name = t.info.name
	t.blurb = t.info.get("blurb", "")
	t.laps = int(t.info.get("laps", 3))
	t.step = float(t.info.step)
	t.env = t.info.get("env", {})
	t.main = _line(t.info.main, true)
	for b in t.info.get("branches", []):
		var line := _line(b, false)
		for v in b.main_index:
			line.main_index.append(int(v))
		line.from = int(b.from)
		line.to = int(b.to)
		line.name = b.get("name", "")
		line.kind = b.get("kind", "dirt")
		t.branches.append(line)
	t.props = t.info.get("props", {})
	return t


static func _line(d: Dictionary, closed: bool) -> Line:
	var l := Line.new()
	l.closed = closed
	for p in d.points:
		l.points.append(Vector3(p[0], p[1], p[2]))
	for v in d.width:
		l.width.append(v)
	for v in d.radius:
		l.radius.append(v)
	for v in d.bank:
		l.bank.append(v)
	var n := l.points.size()
	for i in n:
		var a := l.points[l.at(i - 1)]
		var b := l.points[l.at(i + 1)]
		var t := (b - a).normalized()
		l.tangents.append(t)
		var flat := Vector3(t.x, 0.0, t.z).normalized()
		l.rights.append(Vector3(-flat.z, 0.0, flat.x))
	return l


## Note the ground under every sample of every line, so drivers can look ahead for ice.
func sample_surfaces(terrain: Terrain) -> void:
	for l in [main] + branches:
		l.surfaces.resize(l.size())
		for i in l.size():
			l.surfaces[i] = terrain.surface_at(l.points[i])


func length() -> float:
	return main.size() * step


## Where a vehicle is: which line (`branch`: -1 the main loop, else an index into `branches`),
## which sample there, and the main-loop sample that counts for progress. `state` is the
## vehicle's previous answer (or {} the first time).
func locate(p: Vector3, state: Dictionary) -> Dictionary:
	var on: int = state.get("branch", -1)
	var hint: int = state.get("index", -1)
	if on >= 0:
		var br := branches[on]
		var bi := br.nearest(p, hint, 12)
		var to_main := main.nearest(p, br.main_index[bi], 30)
		var d_branch := br.points[bi].distance_to(p)
		var d_main := main.points[to_main].distance_to(p)
		# Leave the branch at its end, or if the vehicle is clearly back on the main line.
		if bi >= br.size() - 2 or (d_main + 4.0 < d_branch and d_main < main.width[to_main] * 0.5):
			return {"branch": -1, "index": to_main, "main": to_main}
		return {"branch": on, "index": bi, "main": br.main_index[bi]}
	var mi := main.nearest(p, hint, 14)
	var n := main.size()
	for k in branches.size():
		var br := branches[k]
		var past := posmod(mi - br.from, n)
		if past < FORK_REACH or past > n - 10:
			var bi := br.nearest(p, -1, 0)
			if bi < br.size() / 2:
				var d_branch := br.points[bi].distance_to(p)
				var d_main := main.points[mi].distance_to(p)
				# Onto the branch once it's clearly the nearer road; it takes more than that to
				# be put back on the main line (above), so a vehicle between the two doesn't flicker.
				if d_branch + 1.5 < d_main and d_branch < br.width[bi] * 0.5 + 2.0:
					return {"branch": k, "index": bi, "main": br.main_index[bi]}
	return {"branch": -1, "index": mi, "main": mi}


func line_of(state: Dictionary) -> Line:
	var on: int = state.get("branch", -1)
	return branches[on] if on >= 0 else main


## Lateral offset from the line's centre (+ right) and the half-width there.
func lateral(p: Vector3, state: Dictionary) -> float:
	var l := line_of(state)
	var i: int = state.get("index", 0)
	return (p - l.points[i]).dot(l.rights[i])


## Back on the track after a wreck: on the line at the last good spot, nudged toward the
## middle, a little above the ground, facing the way of the race.
func respawn_transform(state: Dictionary, lateral_offset: float) -> Transform3D:
	var l := line_of(state)
	var i: int = state.get("index", 0)
	var f := l.frame(i)
	var half := l.width[i] * 0.5
	var off := clampf(lateral_offset * 0.5, -half * 0.5, half * 0.5)
	var flat_fwd := Vector3(-f.basis.z.x, 0.0, -f.basis.z.z).normalized()
	var basis := Basis.looking_at(flat_fwd, Vector3.UP)
	return Transform3D(basis, f.origin + f.basis.x * off + Vector3.UP * 1.6)


## Starting grid: two staggered columns behind the line, front row first.
func grid_slot(slot: int) -> Transform3D:
	var row := slot / 2
	var col := slot % 2
	var back := 8 + row * 5 + col * 2   # samples behind the line
	var i := main.at(-back)
	var f := main.frame(i)
	var half := main.width[i] * 0.5
	var x := (-0.28 if col == 0 else 0.28) * half * 2.0
	var flat_fwd := Vector3(-f.basis.z.x, 0.0, -f.basis.z.z).normalized()
	return Transform3D(Basis.looking_at(flat_fwd, Vector3.UP), f.origin + f.basis.x * x + Vector3.UP * 1.2)
