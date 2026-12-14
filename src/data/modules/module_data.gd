class_name ModuleData
extends ContentData
## A vehicle module that fits one of the crawler's six slots.
## One .tres per module tier, e.g. searchlight_mk1.tres, searchlight_mk2.tres.

@export_group("Slot")
@export var slot: DataTypes.ModuleSlot = DataTypes.ModuleSlot.UTILITY
## 1 = starter gear. Higher tiers usually need the previous one unlocked.
@export_range(1, 5) var tier: int = 1
## Module that must be unlocked first (usually the previous tier). Optional.
@export var requires: ModuleData
## Scene with the physical part: mesh, switches, gauges, interactables.
## GUESS: modules are visible in the cabin or on the hull, so each gets a scene.
@export var scene: PackedScene

@export_group("Power and heat")
## Which generator line feeds this module.
@export var power_line: DataTypes.PowerLine = DataTypes.PowerLine.NONE
## Generator draw while switched on, kW.
@export_range(0.0, 500.0, 0.1, "suffix:kW") var power_draw_kw: float = 0.0
## Diesel burned per minute while switched on (stoves, aux engines), litres.
@export_range(0.0, 10.0, 0.01, "suffix:L/min") var fuel_per_minute: float = 0.0
## Heat released into the cabin while switched on, kW. Negative = cools.
@export_range(-50.0, 100.0, 0.1, "suffix:kW") var heat_output_kw: float = 0.0
## Noise while running, 0..1. Adds to what Blizzard Listeners can hear.
@export_range(0.0, 1.0, 0.01) var noise: float = 0.0

@export_group("Durability")
@export_range(1.0, 10000.0) var max_integrity: float = 100.0
## Scrap needed to repair one point of integrity in the field.
@export_range(0.0, 10.0, 0.01) var scrap_per_repair_point: float = 0.2
@export_range(0.0, 20000.0, 1.0, "suffix:kg") var mass_kg: float = 200.0

@export_group("Economy")
## Price to unlock the blueprint (usually anomaly cores).
@export var unlock_cost: Cost
## Price to install it on the crawler at the hub once unlocked.
@export var install_cost: Cost

@export_group("Effects")
## Passive changes to crawler stats while installed and powered.
@export var modifiers: Array[StatModifier] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = super()
	if power_line == DataTypes.PowerLine.NONE and power_draw_kw > 0.0:
		errors.append("draws %.1f kW but power_line is NONE" % power_draw_kw)
	if power_line != DataTypes.PowerLine.NONE and is_zero_approx(power_draw_kw):
		errors.append("on a power line but power_draw_kw is 0")
	if requires == self:
		errors.append("requires itself")
	elif requires != null and requires.slot != slot:
		errors.append("requires a module from a different slot")
	for modifier: StatModifier in modifiers:
		if modifier == null:
			errors.append("empty entry in modifiers")
	return errors
