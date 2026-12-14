class_name Ignition
extends Interactable
## Ignition key on the dashboard: the engine drives the tracks and the
## generator. Switching it off saves fuel, but the cabin cools and goes dark.


func interact_hint(_player: Player) -> String:
	var systems: VehicleSystems = crawler.systems
	if systems.engine_on:
		return "Двигун працює   E: заглушити"
	if systems.fuel <= 0.0:
		return "Двигун: немає пального"
	return "Двигун заглушено   E: запустити"


func interact(_player: Player) -> void:
	crawler.systems.request_toggle_engine.rpc_id(1)
