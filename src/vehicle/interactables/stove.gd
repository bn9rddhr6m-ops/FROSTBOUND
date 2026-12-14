class_name Stove
extends Interactable
## Diesel stove: warms the cabin and thaws crew standing next to it, but burns
## the same fuel as the engine.


func interact_hint(_player: Player) -> String:
	var systems: VehicleSystems = crawler.systems
	if systems.stove_lit:
		return "Пічка горить   E: загасити"
	if systems.fuel <= 0.0:
		return "Пічка: немає пального"
	return "Пічка холодна   E: розпалити"


func interact(_player: Player) -> void:
	crawler.systems.request_toggle_stove.rpc_id(1)
