class_name FuelFiller
extends Interactable
## Tank filler pipe inside, by the hatch: pour a carried fuel can into the tank.


func interact_hint(player: Player) -> String:
	var item: CargoItem = crawler.cargo.item_held_by(player.get_multiplayer_authority()) if crawler.cargo != null else null
	var tank: String = "Бак: %d з %d л" % [roundi(crawler.systems.fuel), roundi(crawler.systems.fuel_config.capacity)]
	if item != null and item.is_fuel():
		return tank + ("\nE: залити каністру" if item.litres > 0.0 else "\nКаністра порожня")
	return tank + "\nПринесіть каністру, щоб заправитись"


func interact(player: Player) -> void:
	if crawler.cargo != null and crawler.cargo.item_held_by(player.get_multiplayer_authority()) != null:
		crawler.cargo.request_pour.rpc_id(1)
