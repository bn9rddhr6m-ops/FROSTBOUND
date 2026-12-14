class_name LootRoller
extends RefCounted
## Decides what lies on each LootSpot marker of a location. Runs on the host;
## clients receive only cargo ids per marker index.


## zones: the LootZone of every marker in the scene, in scene order.
## Returns one cargo id per marker, &"" for an empty marker.
static func roll(poi: PoiData, state: DataTypes.PoiState, zones: PackedInt32Array,
		run_seed: int, map_rules: MapRules = null) -> Array[StringName]:
	if map_rules == null:
		map_rules = RunPlanner.rules()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, String(poi.id)])
	var fill: float = map_rules.fill_chance[state] if state < map_rules.fill_chance.size() else 0.0
	var result: Array[StringName] = []
	for zone: int in zones:
		var table: Array[LootEntry] = poi.loot_for_zone(zone)
		# Roll fill first, then the item, so both always use the same number of draws.
		var filled: bool = rng.randf() < fill
		var item: StringName = _pick(table, rng)
		result.append(item if filled else &"")
	return result


static func _pick(table: Array[LootEntry], rng: RandomNumberGenerator) -> StringName:
	var total: float = 0.0
	for entry: LootEntry in table:
		total += entry.weight
	var roll: float = rng.randf() * total
	for entry: LootEntry in table:
		roll -= entry.weight
		if roll < 0.0:
			return entry.cargo.id
	return &""
