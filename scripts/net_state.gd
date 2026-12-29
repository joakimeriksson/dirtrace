class_name NetState

## One vehicle's state as it travels between machines, 30 times a second: SIZE bytes, first byte
## the vehicle's place on the grid. Lost packets don't matter, the next one says it all again;
## that is why a wreck and a reset travel here too, as a flag and a counter.

const SIZE := 82
const REASONS := ["crash", "overheat", "flipped", "fell"]
const FLOATS := 16


static func write(race: Race, index: int, stamp: float) -> PackedByteArray:
	var v := race.vehicles[index]
	var b := PackedByteArray()
	b.resize(SIZE)
	b[0] = index
	b[1] = int(v.handbrake_in) | int(v.boosting) << 1 | int(v.grounded) << 2 | int(v.is_wrecked) << 3 | int(v.assisted) << 4
	b[2] = maxi(REASONS.find(v.wreck_reason), 0)
	b[3] = clampi(race.lap_of(v), 0, 255)
	b[4] = roundi(clampf(v.throttle_in, 0.0, 1.0) * 255.0)
	b[5] = roundi(clampf(v.brake_in, 0.0, 1.0) * 255.0)
	b.encode_s8(6, roundi(clampf(v.steer_in, -1.0, 1.0) * 127.0))
	b.encode_s8(7, roundi(clampf(v.lean_in, -1.0, 1.0) * 127.0))
	b.encode_double(8, stamp)
	var p := v.global_position
	var q := v.global_basis.get_rotation_quaternion()
	var vel := v.impact_velocity if v.is_wrecked else v.linear_velocity
	var spin := v.angular_velocity
	var at := 16
	for x in [p.x, p.y, p.z, q.x, q.y, q.z, q.w, vel.x, vel.y, vel.z, spin.x, spin.y, spin.z, v.heat, v.progress, race.best_lap(v)]:
		b.encode_float(at, x)
		at += 4
	b[at] = v.places & 255
	return b


## Empty if it makes no sense.
static func read(b: PackedByteArray, now: float) -> Dictionary:
	var stamp := b.decode_double(8)
	var f := PackedFloat32Array()
	for i in FLOATS:
		f.append(b.decode_float(16 + i * 4))
		if not is_finite(f[i]):
			return {}
	var q := Quaternion(f[3], f[4], f[5], f[6])
	if not is_finite(stamp) or stamp > now + 1.0 or q.length_squared() < 0.5:
		return {}
	return {
		"stamp": stamp,
		"handbrake": b[1] & 1 != 0,
		"boost": b[1] & 2 != 0,
		"grounded": b[1] & 4 != 0,
		"wrecked": b[1] & 8 != 0,
		"assisted": b[1] & 16 != 0,
		"reason": REASONS[mini(b[2], REASONS.size() - 1)],
		"laps": b[3],
		"throttle": b[4] / 255.0,
		"brake": b[5] / 255.0,
		"steer": b.decode_s8(6) / 127.0,
		"lean": b.decode_s8(7) / 127.0,
		"position": Vector3(f[0], f[1], f[2]),
		"rotation": q.normalized(),
		"velocity": Vector3(f[7], f[8], f[9]).limit_length(150.0),
		"spin": Vector3(f[10], f[11], f[12]).limit_length(30.0),
		"heat": clampf(f[13], 0.0, 0.99),
		"progress": f[14],
		"best_lap": f[15],
		"places": b[16 + FLOATS * 4],
	}
