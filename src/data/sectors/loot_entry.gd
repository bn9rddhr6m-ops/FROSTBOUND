class_name LootEntry
extends Resource
## One row of a sector's loot table.

@export var cargo: CargoData
## Relative chance against the other rows.
@export_range(0.0, 100.0, 0.1) var weight: float = 1.0
@export_range(0, 50) var min_count: int = 1
@export_range(0, 50) var max_count: int = 1
