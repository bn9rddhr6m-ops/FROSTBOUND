class_name CarryBot
extends Node
## Test bot: fetches fuel cans from outside and pours them into the tank.
## Goes out through the hatch, picks up the nearest full can, brings it back
## in, pours it at the filler, then ties the empty can down in a free slot.

enum Step { TO_HATCH_INSIDE, WAIT_EXIT, TO_CAN, WAIT_PICKUP, TO_HATCH_OUTSIDE, WAIT_ENTRY, TO_FILLER, WAIT_POUR, TO_SLOT, WAIT_DROP }

const STEP_TIMEOUT: float = 30.0
const REACH: float = 0.9

var player: Player
var target: int = 2
var done: int = 0
var stuck: int = 0
var _step: Step = Step.TO_HATCH_INSIDE
var _step_time: float = 0.0
var _can: CargoItem
var _elapsed: float = 0.0
var _litres_before: float = 0.0


func _physics_process(delta: float) -> void:
	if player == null or done >= target:
		if player != null:
			player.bot_walk_active = false
		return
	_step_time += delta
	_elapsed += delta
	if _step_time > STEP_TIMEOUT:
		stuck += 1
		_go(Step.TO_CAN if player.outside else Step.TO_HATCH_INSIDE)
	var crawler: Crawler = player.crawler
	var cargo: CargoManager = crawler.cargo
	var hull: Vector3 = crawler.config.hull_size
	var me: int = player.get_multiplayer_authority()
	match _step:
		Step.TO_HATCH_INSIDE:
			if player.outside:
				_go(Step.TO_CAN)
			elif _walk_to(crawler.local_to_interior(CrawlerLayout.hatch_inside_point(hull))):
				player.request_hatch()
				_go(Step.WAIT_EXIT)
		Step.WAIT_EXIT:
			if not player.is_hatch_pending() and _step_time > 0.2:
				_go(Step.TO_CAN if player.outside else Step.TO_HATCH_INSIDE)
		Step.TO_CAN:
			_can = _nearest_full_can(cargo)
			if _can == null:
				return
			var stand: Vector3 = _can.global_position + (player.global_position - _can.global_position).normalized() * 0.6
			if _walk_to(stand):
				_face(_can.global_position)
				cargo.request_pickup.rpc_id(1, _can.net_id)
				_go(Step.WAIT_PICKUP)
		Step.WAIT_PICKUP:
			if cargo.item_held_by(me) != null:
				_go(Step.TO_HATCH_OUTSIDE)
			elif _step_time > 1.0:
				_go(Step.TO_CAN)
		Step.TO_HATCH_OUTSIDE:
			if _walk_to(crawler.local_to_world(CrawlerLayout.hatch_outside_point(hull))):
				player.request_hatch()
				_go(Step.WAIT_ENTRY)
		Step.WAIT_ENTRY:
			if not player.is_hatch_pending() and _step_time > 0.2:
				_go(Step.TO_HATCH_OUTSIDE if player.outside else Step.TO_FILLER)
		Step.TO_FILLER:
			var filler: Vector3 = crawler.local_to_interior(CrawlerLayout.fuel_filler_box(hull).get_center())
			var stand: Vector3 = crawler.local_to_interior(CrawlerLayout.fuel_filler_box(hull).get_center() + Vector3(0.0, 0.0, -0.9))
			stand.y = player.global_position.y
			if _walk_to(stand):
				_face(filler)
				_litres_before = _can.litres if _can != null else 0.0
				cargo.request_pour.rpc_id(1)
				_go(Step.WAIT_POUR)
		Step.WAIT_POUR:
			if _can == null or _can.litres < _litres_before or _step_time > 1.0:
				_go(Step.TO_SLOT)
		Step.TO_SLOT:
			var slot_point: Vector3 = crawler.local_to_interior(CrawlerLayout.cargo_slot_box(hull, 2 + done % 2).get_center())
			# Stand so the hands (in front) are over the slot.
			var stand: Vector3 = slot_point + Vector3(-CargoManager.HAND_FORWARD, 0.0, 0.0)
			stand.y = player.global_position.y
			if _walk_to(stand):
				_face(Vector3(slot_point.x, player.global_position.y, slot_point.z))
				cargo.request_drop.rpc_id(1)
				_go(Step.WAIT_DROP)
		Step.WAIT_DROP:
			if cargo.item_held_by(me) == null:
				done += 1
				if done == target:
					print("[carry] finished peer=%d done=%d in %.0f s stuck=%d" % [me, done, _elapsed, stuck])
				_go(Step.TO_HATCH_INSIDE)


func _nearest_full_can(cargo: CargoManager) -> CargoItem:
	var best: CargoItem = null
	var best_distance: float = INF
	for item: CargoItem in cargo.items():
		if not item.is_fuel() or item.litres <= 0.0 or item.inside or item.is_carried():
			continue
		var d: float = item.global_position.distance_to(player.global_position)
		if d < best_distance:
			best_distance = d
			best = item
	return best


func _walk_to(point: Vector3) -> bool:
	player.bot_walk_target = point
	var flat := point - player.global_position
	flat.y = 0.0
	player.bot_walk_active = flat.length() > REACH
	return not player.bot_walk_active


func _face(point: Vector3) -> void:
	var to := point - player.global_position
	player.rotation.y = atan2(-to.x, -to.z)


func _go(step: Step) -> void:
	_step = step
	_step_time = 0.0
