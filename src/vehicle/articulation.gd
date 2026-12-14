class_name Articulation
extends RefCounted
## The joint between the KV-4's tractor and its living module.
##
## Like real articulated snow crawlers, the two sections are steered by
## hydraulic rams in the hitch: the joint angle follows the path the crawler
## actually drives (curvature = yaw rate / speed), at the rams' limited rate,
## and the module pitches to follow the ground under its tracks.
##
## Physics stays one rigid body (one set of suspension rays, one net
## snapshot); this angle bends the rear collision box, the rear half of the
## model and every gameplay point in the rear section (hatch, crew, cargo).
## Pure logic: no nodes, testable on its own.

## Distance between the two sections' track centres through the hitch, m:
## tractor tracks centre to hitch (~3.3) plus hitch to module tracks centre (~6.1).
const WHEELBASE: float = 9.4
## Hitch limits, rad.
const MAX_YAW: float = 0.6
const MAX_PITCH: float = 0.14
## Hydraulic rams: how fast the joint can swing, rad/s.
const YAW_RATE: float = 0.45
const PITCH_RATE: float = 0.35
## Below this speed curvature is taken at this speed (pivot turns on the spot
## still bend the joint, but not to the stop).
const MIN_SPEED: float = 1.5

## Joint yaw about the crawler's up axis, rad. Positive = module swung to the
## right of the tractor's rear axis (as in a right turn).
var yaw: float = 0.0
## Joint pitch about the crawler's right axis, rad. Negative lifts the rear end.
var pitch: float = 0.0


## The joint angle for a crawler moving at `forward_speed` (m/s, negative in
## reverse) while turning at `yaw_rate` (rad/s about up; positive = left turn).
static func target_yaw(forward_speed: float, yaw_rate: float) -> float:
	var v: float = forward_speed
	if absf(v) < MIN_SPEED:
		v = MIN_SPEED if v >= 0.0 else -MIN_SPEED
	return clampf(-atan(WHEELBASE * yaw_rate / v), -MAX_YAW, MAX_YAW)


## Pitch that puts the module's rear end on ground `rise` metres above (positive)
## or below the tractor's ground plane, `distance` metres behind the hitch.
static func target_pitch(rise: float, distance: float) -> float:
	return clampf(-atan2(rise, maxf(distance, 0.1)), -MAX_PITCH, MAX_PITCH)


## One step of the rams towards the targets.
func step(delta: float, yaw_target: float, pitch_target: float) -> void:
	yaw = move_toward(yaw, clampf(yaw_target, -MAX_YAW, MAX_YAW), YAW_RATE * delta)
	pitch = move_toward(pitch, clampf(pitch_target, -MAX_PITCH, MAX_PITCH), PITCH_RATE * delta)


func reset() -> void:
	yaw = 0.0
	pitch = 0.0


## Rotation of the rear section about the hitch.
func basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)


## Rear-section transform in crawler-local space for a hitch at `pivot`
## (crawler-local): maps rest positions of the rear section to bent ones.
func rear_transform(pivot: Vector3) -> Transform3D:
	return Transform3D(basis(), pivot) * Transform3D(Basis.IDENTITY, -pivot)
