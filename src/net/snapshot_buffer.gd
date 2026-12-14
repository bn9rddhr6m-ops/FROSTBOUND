class_name SnapshotBuffer
extends RefCounted
## Snapshot interpolation for a remotely simulated object.
##
## The sender stamps every state with its own simulation time. The receiver
## keeps a short history and renders slightly in the past (`render_delay`), so
## there are almost always two snapshots around the render time to blend
## between. Uneven packet arrival then no longer shows up as jitter.
##
## Clock sync: we never compare wall clocks between machines. We only track
## `offset = local_arrival_time - sender_time`, keeping its minimum (the
## fastest packets), which drifts slowly with real network delay.
##
## Snapshot layout is a PackedFloat64Array:
##   [0] sender time (s)
##   [1..3] position, [4..7] rotation quaternion (x, y, z, w)
##   [8..10] linear velocity, [11..13] angular velocity
##   [14..] optional extra floats, blended linearly (e.g. felt acceleration)

const POS: int = 1
const ROT: int = 4
const VEL: int = 8
const ANG: int = 11
const EXTRA: int = 14
const HEADER_SIZE: int = 14

## Keep at most this many snapshots (2 s at 30 Hz).
const MAX_SNAPSHOTS: int = 60
## How far past the newest snapshot we dare to extrapolate, s.
const MAX_EXTRAPOLATION: float = 0.25
## Render delay bounds, s. Guess: tune after a real internet playtest.
const MIN_DELAY: float = 0.05
const MAX_DELAY: float = 0.3
## How fast the render clock may be sped up or slowed down to catch the
## target (5 % time stretch, unnoticeable).
const CLOCK_SLEW: float = 0.05
## Further off than this, the render clock just jumps (e.g. after a stall).
const CLOCK_SNAP: float = 0.25
const CLOCK_ERROR_TAU: float = 0.5
## A position jump larger than this is a teleport: snap, don't blend.
const TELEPORT_DISTANCE: float = 8.0

## Testing only: fake network jitter and loss on top of the real network.
static var sim_jitter: float = 0.0
static var sim_loss: float = 0.0

## Expected snapshot spacing from the sender, s.
var send_interval: float = 1.0 / 30.0
## Current render delay behind the newest data, s.
var render_delay: float = 0.1

## Stats for tests and debug overlays.
var stat_received: int = 0
var stat_dropped_late: int = 0
var stat_extrapolated_frames: int = 0
var stat_starved_frames: int = 0
var stat_clock_snaps: int = 0
var stat_max_clock_error: float = 0.0

var _snapshots: Array[PackedFloat64Array] = []
var _pending: Array[Dictionary] = []
var _offset: float = 0.0
var _has_offset: bool = false
var _jitter: float = 0.0
var _last_render_time: float = -INF
var _render_clock: float = 0.0
var _has_clock: bool = false
## Low-passed (target - render clock). Raw error swings by a tick or more as
## ticks bunch up, so correcting on it directly would itself cause stutter.
var _clock_error: float = 0.0


static func now() -> float:
	return float(Time.get_ticks_usec()) / 1_000_000.0


static func pack(time: float, xf: Transform3D, vel: Vector3, ang_vel: Vector3, extra: PackedFloat64Array = PackedFloat64Array()) -> PackedFloat64Array:
	var q: Quaternion = xf.basis.get_rotation_quaternion()
	var s := PackedFloat64Array([
		time,
		xf.origin.x, xf.origin.y, xf.origin.z,
		q.x, q.y, q.z, q.w,
		vel.x, vel.y, vel.z,
		ang_vel.x, ang_vel.y, ang_vel.z,
	])
	s.append_array(extra)
	return s


func is_empty() -> bool:
	return _snapshots.is_empty()


func clear() -> void:
	_snapshots.clear()
	_pending.clear()
	_has_offset = false
	_has_clock = false
	_last_render_time = -INF


## Call when a snapshot arrives from the network.
func receive(snapshot: PackedFloat64Array) -> void:
	if snapshot.size() < HEADER_SIZE:
		return
	if sim_loss > 0.0 and randf() < sim_loss:
		return
	var arrival: float = now()
	if sim_jitter > 0.0:
		arrival += randf() * sim_jitter
	_pending.append({"at": arrival, "s": snapshot})


## Blends the state at the current render time. Returns an empty array until
## the first snapshot arrives. Call once per physics tick with its delta.
##
## The render clock advances by exactly `delta` per tick and is only nudged
## toward the wall-clock target. Physics ticks often run back to back inside
## one frame, so reading the wall clock directly would make motion stutter.
func sample(delta: float) -> PackedFloat64Array:
	_flush_pending()
	if _snapshots.is_empty():
		return PackedFloat64Array()

	render_delay = clampf(send_interval * 1.5 + _jitter * 2.5, MIN_DELAY, MAX_DELAY)
	var target: float = now() - _offset - render_delay
	if not _has_clock or absf(target - (_render_clock + delta)) > CLOCK_SNAP:
		if _has_clock:
			stat_clock_snaps += 1
		_render_clock = target
		_clock_error = 0.0
		_has_clock = true
	else:
		_render_clock += delta
		var error: float = target - _render_clock
		stat_max_clock_error = maxf(stat_max_clock_error, absf(error))
		_clock_error = lerpf(_clock_error, error, 1.0 - exp(-delta / CLOCK_ERROR_TAU))
		# Close the filtered error over ~1 s, never faster than CLOCK_SLEW.
		_render_clock += clampf(_clock_error * delta, -CLOCK_SLEW * delta, CLOCK_SLEW * delta)
	# Never go back in time.
	var render_time: float = maxf(_render_clock, _last_render_time)
	_last_render_time = render_time

	var oldest: PackedFloat64Array = _snapshots[0]
	if render_time <= oldest[0]:
		return oldest
	for i: int in range(_snapshots.size() - 1):
		var a: PackedFloat64Array = _snapshots[i]
		var b: PackedFloat64Array = _snapshots[i + 1]
		if render_time < b[0]:
			_trim(i)
			return _blend(a, b, render_time)

	# Ran past the newest snapshot: the network is late. Extrapolate briefly.
	var newest: PackedFloat64Array = _snapshots[_snapshots.size() - 1]
	var ahead: float = render_time - newest[0]
	if ahead <= MAX_EXTRAPOLATION:
		stat_extrapolated_frames += 1
		return _extrapolate(newest, ahead)
	stat_starved_frames += 1
	return _extrapolate(newest, MAX_EXTRAPOLATION)


static func position_of(s: PackedFloat64Array) -> Vector3:
	return Vector3(s[POS], s[POS + 1], s[POS + 2])


static func rotation_of(s: PackedFloat64Array) -> Quaternion:
	return Quaternion(s[ROT], s[ROT + 1], s[ROT + 2], s[ROT + 3]).normalized()


static func transform_of(s: PackedFloat64Array) -> Transform3D:
	return Transform3D(Basis(rotation_of(s)), position_of(s))


static func velocity_of(s: PackedFloat64Array) -> Vector3:
	return Vector3(s[VEL], s[VEL + 1], s[VEL + 2])


static func angular_velocity_of(s: PackedFloat64Array) -> Vector3:
	return Vector3(s[ANG], s[ANG + 1], s[ANG + 2])


static func extra_vector_of(s: PackedFloat64Array, index: int) -> Vector3:
	var i: int = EXTRA + index
	if s.size() < i + 3:
		return Vector3.ZERO
	return Vector3(s[i], s[i + 1], s[i + 2])


# --- Internals --------------------------------------------------------------

func _flush_pending() -> void:
	if _pending.is_empty():
		return
	var local_now: float = now()
	var still_pending: Array[Dictionary] = []
	for entry: Dictionary in _pending:
		var at: float = entry["at"]
		if at > local_now:
			still_pending.append(entry)
		else:
			_insert(entry["s"], at)
	_pending = still_pending


func _insert(snapshot: PackedFloat64Array, arrival: float) -> void:
	var time: float = snapshot[0]
	stat_received += 1

	# Track the clock offset (minimum transit) and arrival jitter.
	var sample_offset: float = arrival - time
	if not _has_offset:
		_offset = sample_offset
		_has_offset = true
	elif sample_offset < _offset:
		_offset = sample_offset
	else:
		_offset = lerpf(_offset, sample_offset, 0.002)
	_jitter = lerpf(_jitter, sample_offset - _offset, 0.1)

	if time <= _last_render_time:
		stat_dropped_late += 1
		return
	if not _snapshots.is_empty():
		var newest: PackedFloat64Array = _snapshots[_snapshots.size() - 1]
		if position_of(newest).distance_to(position_of(snapshot)) > TELEPORT_DISTANCE and time > newest[0]:
			_snapshots.clear()
			_last_render_time = -INF
	# Insert sorted by time (packets may arrive out of order); skip duplicates.
	var index: int = _snapshots.size()
	while index > 0 and _snapshots[index - 1][0] >= time:
		if _snapshots[index - 1][0] == time:
			return
		index -= 1
	_snapshots.insert(index, snapshot)
	if _snapshots.size() > MAX_SNAPSHOTS:
		_snapshots.remove_at(0)


## Drops snapshots that are entirely in the past (keeps `keep_from` onward).
func _trim(keep_from: int) -> void:
	if keep_from > 0:
		_snapshots = _snapshots.slice(keep_from)


static func _blend(a: PackedFloat64Array, b: PackedFloat64Array, time: float) -> PackedFloat64Array:
	var span: float = b[0] - a[0]
	var t: float = clampf((time - a[0]) / span, 0.0, 1.0)

	# Cubic Hermite on position, using the velocities as tangents: follows the
	# real curved path instead of cutting corners between snapshots.
	var p0: Vector3 = position_of(a)
	var p1: Vector3 = position_of(b)
	var v0: Vector3 = velocity_of(a) * span
	var v1: Vector3 = velocity_of(b) * span
	var t2: float = t * t
	var t3: float = t2 * t
	var pos: Vector3 = p0 * (2.0 * t3 - 3.0 * t2 + 1.0) + v0 * (t3 - 2.0 * t2 + t) \
			+ p1 * (-2.0 * t3 + 3.0 * t2) + v1 * (t3 - t2)
	var rot: Quaternion = rotation_of(a).slerp(rotation_of(b), t)

	var out := PackedFloat64Array(a)
	out[0] = time
	out[POS] = pos.x
	out[POS + 1] = pos.y
	out[POS + 2] = pos.z
	out[ROT] = rot.x
	out[ROT + 1] = rot.y
	out[ROT + 2] = rot.z
	out[ROT + 3] = rot.w
	for i: int in range(VEL, mini(a.size(), b.size())):
		out[i] = lerpf(a[i], b[i], t)
	return out


static func _extrapolate(s: PackedFloat64Array, ahead: float) -> PackedFloat64Array:
	var out := PackedFloat64Array(s)
	var pos: Vector3 = position_of(s) + velocity_of(s) * ahead
	var ang: Vector3 = angular_velocity_of(s)
	var rot: Quaternion = rotation_of(s)
	if ang.length_squared() > 0.000001:
		rot = (Quaternion(ang.normalized(), ang.length() * ahead) * rot).normalized()
	out[0] = s[0] + ahead
	out[POS] = pos.x
	out[POS + 1] = pos.y
	out[POS + 2] = pos.z
	out[ROT] = rot.x
	out[ROT + 1] = rot.y
	out[ROT + 2] = rot.z
	out[ROT + 3] = rot.w
	return out
