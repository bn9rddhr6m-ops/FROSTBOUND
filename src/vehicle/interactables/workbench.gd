class_name Workbench
extends Interactable
## Workbench in the living module: bring a scrap crate here to patch the hull.


func interact_hint(player: Player) -> String:
	var systems: VehicleSystems = crawler.systems
	var line: String = "Верстак. Корпус: %d%%" % roundi(systems.hull_integrity)
	var item: CargoItem = crawler.cargo.item_held_by(player.get_multiplayer_authority()) if crawler.cargo != null else null
	if item != null and item.data.id == VehicleSystems.REPAIR_CARGO:
		return line + ("\nE: розібрати брухт і залатати корпус" if systems.hull_integrity < HullDamage.MAX else "\nКорпус цілий")
	if systems.hull_integrity < HullDamage.MAX:
		return line + "\nПринесіть ящик брухту, щоб залатати"
	return line


func interact(player: Player) -> void:
	if crawler.cargo != null and crawler.cargo.item_held_by(player.get_multiplayer_authority()) != null:
		crawler.systems.request_repair.rpc_id(1)
