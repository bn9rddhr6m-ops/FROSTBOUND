class_name LightEaterBrain
extends RefCounted
## What one Світлоїд does, as pure logic on the ground plane (y is ignored):
## creep toward the nearest warmth, feed on it, run from direct light, and
## dissolve after enough of it. The host runs it inside LightEater.

enum State {
	APPROACH,  ## Creeping toward the target.
	FEED,      ## In reach: drains heat.
	FLEE,      ## Burnt by light or a flare: runs away from it.
	GONE,      ## Dissolved by light. Remove it.
}

var config: ThreatConfig
var position: Vector3
var state: State = State.APPROACH
var lit_seconds: float = 0.0
var flee_left: float = 0.0
var _flee_from: Vector3


func _init(p_config: ThreatConfig, p_position: Vector3) -> void:
	config = p_config
	position = p_position


## One tick. target: the warm point it wants; reach: how close it must get.
## lit: in the searchlight beam this tick; scared: near a flare.
## scare_from: where the light or flare is.
func step(delta: float, target: Vector3, reach: float, lit: bool, scared: bool, scare_from: Vector3) -> void:
	if state == State.GONE:
		return
	if lit:
		lit_seconds += delta
		if lit_seconds >= config.banish_lit_seconds:
			state = State.GONE
			return
	if lit or scared:
		state = State.FLEE
		flee_left = config.flee_seconds
		_flee_from = scare_from
	if state == State.FLEE:
		flee_left -= delta
		var away: Vector3 = _flat(position - _flee_from)
		if away.length() < 0.01:
			away = Vector3.FORWARD
		position += away.normalized() * config.flee_speed * delta
		if flee_left <= 0.0:
			state = State.APPROACH
		return
	var to_target: Vector3 = _flat(target - position)
	var distance: float = to_target.length()
	if distance <= reach:
		state = State.FEED
		return
	state = State.APPROACH
	position += to_target / distance * minf(config.approach_speed * delta, distance - reach * 0.9)


func is_feeding() -> bool:
	return state == State.FEED


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
