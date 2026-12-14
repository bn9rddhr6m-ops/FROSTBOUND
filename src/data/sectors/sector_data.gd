class_name SectorData
extends ContentData
## One stretch of a run between route choices. The run generator picks sectors
## from the current region's pool and chains them on the map.

@export_group("Placement")
@export var region: DataTypes.Region = DataTypes.Region.COASTAL_SHELF
@export var kind: DataTypes.SectorKind = DataTypes.SectorKind.TRAVERSE
## 1 = easiest. Generator prefers sectors near the run's current difficulty.
@export_range(1, 10) var difficulty: int = 1
## Relative chance to be picked among valid sectors.
@export_range(0.0, 10.0, 0.1) var pick_weight: float = 1.0
## Appears at most once per run (landmarks, outposts, finales).
@export var unique: bool = false

@export_group("Terrain")
## Hand-made sector scene. Leave empty to use procedural terrain.
## GUESS: mixed approach, hand-made landmarks plus procedural traverses.
@export var scene: PackedScene
## Seed for procedural terrain. 0 = random each run.
@export var terrain_seed: int = 0
## Distance from entry to exit, metres.
@export_range(100.0, 10000.0, 10.0, "suffix:m") var length_m: float = 1500.0

@export_group("Environment")
@export_range(-80.0, 10.0, 0.5, "suffix:°C") var base_temperature_c: float = -25.0
@export_range(5.0, 2000.0, 5.0, "suffix:m") var base_visibility_m: float = 300.0
## Weather the director may roll here. Empty = clear the whole time.
@export var weather_pool: Array[WeatherData] = []

@export_group("Content")
@export var threats: Array[ThreatSpawn] = []
@export var loot: Array[LootEntry] = []
## Points where a contract can drop off or pick up cargo.
@export_range(0, 8) var contract_points: int = 0

@export_group("Rewards")
## Paid once for reaching the exit.
@export var completion_reward: Cost


func validate() -> PackedStringArray:
	var errors: PackedStringArray = super()
	for spawn: ThreatSpawn in threats:
		if spawn == null:
			errors.append("empty entry in threats")
	for entry: LootEntry in loot:
		if entry == null:
			errors.append("empty entry in loot")
		elif entry.cargo == null:
			errors.append("loot entry without cargo")
		elif entry.min_count > entry.max_count:
			errors.append("loot '%s': min_count > max_count" % entry.cargo.id)
	for weather: WeatherData in weather_pool:
		if weather == null:
			errors.append("empty entry in weather_pool")
	return errors
