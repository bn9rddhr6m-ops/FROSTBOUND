class_name RescueBot
extends Node
## Test bot on the host: freezes the first other crew member (debug), carries
## them to the stove, lights it and waits until they thaw and are let go.
## The debug chill holds them at 0 warmth until the stove is lit, so the
## reported thaw time is the stove's doing, not the warm cabin's.

enum Step { WAIT_MATE, TO_MATE, WAIT_CARRY, TO_STOVE, WAIT_THAW, DONE }

var player: Player
var _step: Step = Step.WAIT_MATE
var _time: float = 0.0
var _mate: Player
var _lit_at: float = 0.0


func _physics_process(delta: float) -> void:
	if player == null or _step == Step.DONE:
		return
	_time += delta
	var crawler: Crawler = player.crawler
	if _mate != null and _step < Step.WAIT_THAW:
		_mate.warmth = 0.0
	match _step:
		Step.WAIT_MATE:
			for child: Node in player.get_parent().get_children():
				if child is Player and child != player and _time > 3.0:
					_mate = child as Player
					_step = Step.TO_MATE
		Step.TO_MATE:
			if _walk_to(_mate.global_position, 1.0):
				crawler.cargo.request_carry_teammate.rpc_id(1, _mate.get_multiplayer_authority())
				_step = Step.WAIT_CARRY
		Step.WAIT_CARRY:
			if _mate.carried_by == player.get_multiplayer_authority():
				_step = Step.TO_STOVE
			elif fmod(_time, 1.0) < delta:
				crawler.cargo.request_carry_teammate.rpc_id(1, _mate.get_multiplayer_authority())
		Step.TO_STOVE:
			var stove: Vector3 = crawler.local_to_interior(CrawlerLayout.stove_box(crawler.config.hull_size).get_center())
			if _walk_to(stove + Vector3(-1.1, 0.0, 0.0), 0.3):
				crawler.systems.request_toggle_stove.rpc_id(1)
				_lit_at = _time
				_step = Step.WAIT_THAW
		Step.WAIT_THAW:
			if _mate.carried_by == 0:
				print("[rescue] carried to the stove, thawed %.1f s after lighting it, warmth=%d stove=%s" % [
						_time - _lit_at, roundi(_mate.warmth), crawler.systems.stove_lit])
				_step = Step.DONE


func _walk_to(point: Vector3, reach: float) -> bool:
	player.bot_walk_target = point
	var flat := point - player.global_position
	flat.y = 0.0
	player.bot_walk_active = flat.length() > reach
	return not player.bot_walk_active
