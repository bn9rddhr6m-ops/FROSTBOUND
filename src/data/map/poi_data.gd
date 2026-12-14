class_name PoiData
extends ContentData
## One location variant, e.g. "станція зимника" for the STATION family on the
## Shelf. The scene holds LootSpot markers; this file holds what can lie on them.

@export var family: DataTypes.PoiFamily = DataTypes.PoiFamily.STATION
@export var region: DataTypes.Region = DataTypes.Region.COASTAL_SHELF
## Hand-made location scene with LootSpot markers. Empty until it is built.
@export var scene: PackedScene
## Relative chance against other locations of the same family and region.
@export_range(0.0, 10.0, 0.1) var pick_weight: float = 1.0
## Relative chance of each PoiState, in enum order: looted, intact, buried, occupied.
@export var state_weights: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0])

@export_group("Loot by zone")
## Each filled marker gets ONE item, picked from its zone's table by weight.
## LootEntry min/max counts are not used here.
@export var loot_near: Array[LootEntry] = []
@export var loot_edge: Array[LootEntry] = []
@export var loot_inside: Array[LootEntry] = []


func loot_for_zone(zone: DataTypes.LootZone) -> Array[LootEntry]:
	match zone:
		DataTypes.LootZone.NEAR:
			return loot_near
		DataTypes.LootZone.EDGE:
			return loot_edge
		_:
			return loot_inside


func validate() -> PackedStringArray:
	var errors: PackedStringArray = super()
	if state_weights.size() != DataTypes.PoiState.size():
		errors.append("state_weights needs %d values, one per PoiState" % DataTypes.PoiState.size())
	else:
		var total: float = 0.0
		for w: float in state_weights:
			if w < 0.0:
				errors.append("state_weights must not be negative")
			total += w
		if total <= 0.0:
			errors.append("state_weights are all zero")
	for zone: int in DataTypes.LootZone.values():
		for entry: LootEntry in loot_for_zone(zone):
			if entry == null or entry.cargo == null:
				errors.append("loot zone %s has an entry without cargo" % DataTypes.LootZone.keys()[zone])
	return errors
