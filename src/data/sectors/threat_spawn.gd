class_name ThreatSpawn
extends Resource
## How strongly one threat family shows up in a sector.

@export var threat: DataTypes.Threat = DataTypes.Threat.BLIZZARD_LISTENERS
## Relative weight for the AI director. 0 = never.
@export_range(0.0, 10.0, 0.1) var weight: float = 1.0
## Most of this threat alive at once.
@export_range(0, 32) var max_active: int = 2
## Run difficulty from which it appears at all.
@export_range(0, 10) var min_difficulty: int = 0
