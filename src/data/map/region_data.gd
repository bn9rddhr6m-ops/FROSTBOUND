class_name RegionData
extends ContentData
## A fixed, hand-made region map: terrain, five slots (one per PoiFamily) and
## the roads between them. Every region uses the same layout:
##   entry -> station -> outpost -> exit         (main road)
##   entry -> industry -> signal -> exit         (detour)
##   entry -> hazard -> traces / outpost -> exit (shortcut)

const ENTRY: StringName = &"entry"
const OUTPOST: StringName = &"outpost"
const EXIT: StringName = &"exit"

@export var region: DataTypes.Region = DataTypes.Region.COASTAL_SHELF
## Terrain3D scene of the region. Empty until it is sculpted.
@export var terrain_scene: PackedScene
## The new problem this region brings (design: one per region).
@export var featured_threat: DataTypes.Threat = DataTypes.Threat.LIGHT_EATERS
@export var slots: Array[RegionSlot] = []
@export var roads: Array[RegionRoad] = []


func slot(slot_id: StringName) -> RegionSlot:
	for s: RegionSlot in slots:
		if s != null and s.id == slot_id:
			return s
	return null


func node_ids() -> Array[StringName]:
	var result: Array[StringName] = [ENTRY, OUTPOST, EXIT]
	for s: RegionSlot in slots:
		if s != null:
			result.append(s.id)
	return result


## True if `to` can be reached from `from` along roads (one-way, from -> to).
## skip_road: index of a closed road. main_only: use only MAIN roads.
func is_reachable(from: StringName, to: StringName, skip_road: int = -1, main_only: bool = false) -> bool:
	var seen: Dictionary[StringName, bool] = {from: true}
	var queue: Array[StringName] = [from]
	while not queue.is_empty():
		var node: StringName = queue.pop_front()
		if node == to:
			return true
		for i: int in roads.size():
			var road: RegionRoad = roads[i]
			if i == skip_road or road == null or road.from != node:
				continue
			if main_only and road.kind != DataTypes.RoadKind.MAIN:
				continue
			if not seen.has(road.to):
				seen[road.to] = true
				queue.append(road.to)
	return false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = super()
	var nodes: Array[StringName] = node_ids()
	var families: Dictionary[int, int] = {}
	for s: RegionSlot in slots:
		if s == null:
			errors.append("empty entry in slots")
			continue
		if s.id in [ENTRY, OUTPOST, EXIT] or s.id == &"":
			errors.append("slot id '%s' is empty or reserved" % s.id)
		if nodes.count(s.id) > 1:
			errors.append("duplicate slot id '%s'" % s.id)
		families[s.family] = families.get(s.family, 0) + 1
	for family: int in DataTypes.PoiFamily.values():
		if families.get(family, 0) != 1:
			errors.append("needs exactly one %s slot, has %d" % [DataTypes.PoiFamily.keys()[family], families.get(family, 0)])
	for road: RegionRoad in roads:
		if road == null:
			errors.append("empty entry in roads")
			continue
		if road.from not in nodes or road.to not in nodes:
			errors.append("road %s -> %s uses an unknown node" % [road.from, road.to])
		if road.sector == null:
			errors.append("road %s -> %s has no sector" % [road.from, road.to])
	if not is_reachable(ENTRY, OUTPOST, -1, true) or not is_reachable(OUTPOST, EXIT, -1, true):
		errors.append("main road must run entry -> outpost -> exit")
	for node: StringName in nodes:
		if not is_reachable(ENTRY, node) or not is_reachable(node, EXIT):
			errors.append("node '%s' is not on a path from entry to exit" % node)
	return errors
