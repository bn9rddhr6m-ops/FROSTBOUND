class_name SortieBot
extends Node
## Test bot: drives its local player through repeated sorties while the
## crawler moves. Walks to the rear hatch inside, asks to go out, walks a few
## metres away, comes back to the hatch and asks to climb in. Each round trip
## the host approved counts as one sortie.

enum Step { TO_HATCH_INSIDE, WAIT_EXIT, AWAY, TO_HATCH_OUTSIDE, WAIT_ENTRY }

## Seconds per step before it counts as stuck and starts over.
const STEP_TIMEOUT: float = 30.0
## How far to wander from the hatch, m (sideways and behind).
const AWAY_OFFSET: Vector3 = Vector3(4.0, 0.0, 4.0)
const AWAY_SECONDS: float = 1.5
const REACH: float = 1.2

var player: Player
var target: int = 10
var done: int = 0
var stuck: int = 0
var refusals: int = 0

var _step: Step = Step.TO_HATCH_INSIDE
var _step_time: float = 0.0
var _was_pending: bool = false
var _elapsed: float = 0.0


func _physics_process(delta: float) -> void:
	if player == null or done >= target:
		if player != null:
			player.bot_walk_active = false
		return
	_step_time += delta
	_elapsed += delta
	if _step_time > STEP_TIMEOUT:
		stuck += 1
		_go(Step.TO_HATCH_OUTSIDE if player.outside else Step.TO_HATCH_INSIDE)
	var hull: Vector3 = player.crawler.config.hull_size
	match _step:
		Step.TO_HATCH_INSIDE:
			if player.outside:
				_go(Step.AWAY)
				return
			if _walk_to(player.crawler.local_to_interior(CrawlerLayout.hatch_inside_point(hull))):
				player.request_hatch()
				_go(Step.WAIT_EXIT)
		Step.WAIT_EXIT:
			if _answered():
				_go(Step.AWAY if player.outside else Step.TO_HATCH_INSIDE)
		Step.AWAY:
			var hatch_out: Vector3 = CrawlerLayout.hatch_outside_point(hull)
			_walk_to(player.crawler.local_to_world(hatch_out + AWAY_OFFSET))
			if _step_time >= AWAY_SECONDS:
				_go(Step.TO_HATCH_OUTSIDE)
		Step.TO_HATCH_OUTSIDE:
			if _walk_to(player.crawler.local_to_world(CrawlerLayout.hatch_outside_point(hull))):
				player.request_hatch()
				_go(Step.WAIT_ENTRY)
		Step.WAIT_ENTRY:
			if _answered():
				if player.outside:
					refusals += 1
					_go(Step.TO_HATCH_OUTSIDE)
				else:
					done += 1
					if done == target:
						print("[sortie] finished peer=%d done=%d in %.0f s stuck=%d refusals=%d falls=%d" % [
							player.get_multiplayer_authority(), done, _elapsed, stuck, refusals, player.stat_falls])
					_go(Step.TO_HATCH_INSIDE)


func _walk_to(point: Vector3) -> bool:
	player.bot_walk_target = point
	var flat := point - player.global_position
	flat.y = 0.0
	player.bot_walk_active = flat.length() > REACH
	return not player.bot_walk_active


## True once the host has answered the hatch request just sent.
func _answered() -> bool:
	player.bot_walk_active = false
	var pending: bool = player.is_hatch_pending()
	var answered: bool = _was_pending and not pending
	_was_pending = pending
	return answered


func _go(step: Step) -> void:
	_step = step
	_step_time = 0.0
	_was_pending = true
