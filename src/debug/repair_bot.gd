class_name RepairBot
extends Node
## Test bot: once the hull is dented, fetch the loose scrap crate in the
## living module, carry it to the workbench and patch the hull.

enum Step { WAIT_DAMAGE, TO_CRATE, WAIT_PICKUP, TO_BENCH, WAIT_REPAIR, DONE }

const REACH: float = 1.1

var player: Player
var _step: Step = Step.WAIT_DAMAGE
var _time: float = 0.0
var _crate: CargoItem
var _start_integrity: float = 0.0


func _physics_process(delta: float) -> void:
	if player == null or _step == Step.DONE:
		return
	_time += delta
	var crawler: Crawler = player.crawler
	var systems: VehicleSystems = crawler.systems
	match _step:
		Step.WAIT_DAMAGE:
			if systems.hull_integrity < HullDamage.MAX - 1.0:
				for item: CargoItem in crawler.cargo.items():
					if item.data.id == VehicleSystems.REPAIR_CARGO and item.inside:
						_crate = item
				if _crate != null:
					print("[repair-bot] hull at %d%%, fetching scrap" % roundi(systems.hull_integrity))
					_step = Step.TO_CRATE
		Step.TO_CRATE:
			if _walk_to(_crate.global_position):
				crawler.cargo.request_pickup.rpc_id(1, _crate.net_id)
				_step = Step.WAIT_PICKUP
		Step.WAIT_PICKUP:
			if crawler.cargo.item_held_by(player.get_multiplayer_authority()) == _crate:
				_step = Step.TO_BENCH
			elif fmod(_time, 1.0) < delta:
				if not _walk_to(_crate.global_position):
					_step = Step.TO_CRATE
				else:
					crawler.cargo.request_pickup.rpc_id(1, _crate.net_id)
		Step.TO_BENCH:
			var bench: Vector3 = crawler.local_to_interior(CrawlerLayout.workbench_box(crawler.config.hull_size).get_center())
			if _walk_to(bench + Vector3(1.0, 0.0, 0.0)):
				_start_integrity = systems.hull_integrity
				systems.request_repair.rpc_id(1)
				_step = Step.WAIT_REPAIR
		Step.WAIT_REPAIR:
			if systems.hull_integrity > _start_integrity + 1.0:
				print("[repair-bot] finished hull=%d%%" % roundi(systems.hull_integrity))
				_step = Step.DONE
			elif fmod(_time, 1.0) < delta:
				systems.request_repair.rpc_id(1)


func _walk_to(point: Vector3) -> bool:
	player.bot_walk_target = point
	var flat := point - player.global_position
	flat.y = 0.0
	player.bot_walk_active = flat.length() > REACH
	return not player.bot_walk_active
