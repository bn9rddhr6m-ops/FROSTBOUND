class_name MapRules
extends Resource
## Global numbers for seeded placement. GUESS: all values until playtest.

## Chance that a loot marker holds an item, per PoiState in enum order.
@export var fill_chance: PackedFloat32Array = PackedFloat32Array([0.2, 0.6, 0.6, 0.9])
## Chance that the seed closes one non-main road in each leg of the region
## (entry -> outpost, outpost -> exit). The exit always stays reachable.
@export_range(0.0, 1.0, 0.05) var close_road_chance: float = 1.0
