class_name BreakerSwitch
extends Interactable
## One switch on the generator breaker panel: cycles its line 0 -> 1 -> 2 -> 0.

const LINE_NAMES: Dictionary = {
	DataTypes.PowerLine.CABIN_HEATING: "Обігрів",
	DataTypes.PowerLine.SEARCHLIGHT_SONAR: "Прожектор",
	DataTypes.PowerLine.TRACTION_BOOST: "Тяга",
	DataTypes.PowerLine.EXTERNAL_SYSTEMS: "Зовнішні системи",
}

var index: int = 0


func interact_hint(_player: Player) -> String:
	var systems: VehicleSystems = crawler.systems
	var line: DataTypes.PowerLine = systems.line_at(index)
	var text: String = "%s: %d з %d   E: перемкнути" % [LINE_NAMES.get(line, "?"), systems.levels[index], systems.max_per_line()]
	if systems.fuse_time_left > 0.0:
		text += "\nЗапобіжник вибило: %d с" % ceili(systems.fuse_time_left)
	return text


func interact(_player: Player) -> void:
	crawler.systems.request_cycle_line.rpc_id(1, index)
