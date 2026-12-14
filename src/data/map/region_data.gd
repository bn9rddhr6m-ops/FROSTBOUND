class_name RegionData
extends ContentData
## A fixed, hand-made region map: terrain, slots (at least one per PoiFamily)
## and the roads between them. A region is two legs, entry -> outpost and
## outpost -> exit, and every leg has the same three roads:
##   main road (магістраль): passes a STATION slot, never closed
##   detour    (обʼїзд):     INDUSTRY then SIGNAL slots
##   shortcut  (навпростець): HAZARD then TRACES slots
## Sizes are set for about an hour of play per region (GUESS until playtest).

const ENTRY: StringName = &"entry"
const OUTPOST: StringName = &"outpost"
const EXIT: StringName = &"exit"

@export var region: DataTypes.Region = DataTypes.Region.COASTAL_SHELF
## Terrain3D scene of the region. Empty until it is sculpted.
@export var terrain_scene: PackedScene
## Baked heights and surface masks (tools/terrain/bake.sh).
@export var terrain: RegionTerrain
## The new problem this region brings (design: one per region).
@export var featured_threat: DataTypes.Threat = DataTypes.Threat.LIGHT_EATERS
@export var slots: Array[RegionSlot] = []

@export_group("Fixed nodes")
## Region-local positions. The crawler starts at the entry facing -Z.
## Keep the origin in the middle of the region and every point within ~6 km
## of it: single-precision physics.
@export var entry_position: Vector3 = Vector3(0.0, 0.0, 5500.0)
@export var outpost_position: Vector3 = Vector3.ZERO
@export var exit_position: Vector3 = Vector3(0.0, 0.0, -5500.0)
## Terrain rectangle centred between entry and exit: x = width (across the
## route), y = length (along -Z), metres.
@export var size_m: Vector2 = Vector2(8000.0, 12000.0)

@export_group("Roads")
@export var roads: Array[RegionRoad] = []


func slot(slot_id: StringName) -> RegionSlot:
	for s: RegionSlot in slots:
		if s != null and s.id == slot_id:
			return s
	return null


func node_position(node: StringName) -> Vector3:
	match node:
		ENTRY:
			return entry_position
		OUTPOST:
			return outpost_position
		EXIT:
			return exit_position
	var s: RegionSlot = slot(node)
	return s.position if s != null else Vector3.ZERO


## Centre of the terrain rectangle, on the ground plane.
func center() -> Vector3:
	var c: Vector3 = (entry_position + exit_position) * 0.5
	c.y = 0.0
	return c


func node_ids() -> Array[StringName]:
	var result: Array[StringName] = [ENTRY, OUTPOST, EXIT]
	for s: RegionSlot in slots:
		if s != null:
			result.append(s.id)
	return result


## True if `to` can be reached from `from` along roads (one-way, from -> to).
## closed: indices of closed roads. main_only: use only MAIN roads.
func is_reachable(from: StringName, to: StringName, closed: PackedInt32Array = PackedInt32Array(), main_only: bool = false) -> bool:
	var seen: Dictionary[StringName, bool] = {from: true}
	var queue: Array[StringName] = [from]
	while not queue.is_empty():
		var node: StringName = queue.pop_front()
		if node == to:
			return true
		for i: int in roads.size():
			var road: RegionRoad = roads[i]
			if i in closed or road == null or road.from != node:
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
		if families.get(family, 0) == 0:
			errors.append("needs at least one %s slot" % DataTypes.PoiFamily.keys()[family])
	for road: RegionRoad in roads:
		if road == null:
			errors.append("empty entry in roads")
			continue
		if road.from not in nodes or road.to not in nodes:
			errors.append("road %s -> %s uses an unknown node" % [road.from, road.to])
		if road.sector == null:
			errors.append("road %s -> %s has no sector" % [road.from, road.to])
	if not is_reachable(ENTRY, OUTPOST, [], true) or not is_reachable(OUTPOST, EXIT, [], true):
		errors.append("main road must run entry -> outpost -> exit")
	for node: StringName in nodes:
		if not contains(node_position(node)):
			errors.append("node '%s' lies outside the terrain" % node)
	for road: RegionRoad in roads:
		if road == null:
			continue
		for p: Vector3 in road.waypoints:
			if not contains(p):
				errors.append("road %s -> %s: waypoint %s lies outside the terrain" % [road.from, road.to, p])
	for node: StringName in nodes:
		if not is_reachable(ENTRY, node) or not is_reachable(node, EXIT):
			errors.append("node '%s' is not on a path from entry to exit" % node)
	return errors


## True if a region-local point is inside the terrain with a 100 m margin.
func contains(point: Vector3, margin: float = 100.0) -> bool:
	var local: Vector3 = point - center()
	return absf(local.x) <= size_m.x * 0.5 - margin and absf(local.z) <= size_m.y * 0.5 - margin


## Fingerprint of everything the terrain bake depends on.
func layout_hash() -> int:
	var parts: Array = [size_m, entry_position, outpost_position, exit_position]
	for s: RegionSlot in slots:
		parts.append([String(s.id), s.position])
	for road: RegionRoad in roads:
		parts.append([String(road.from), String(road.to), road.kind, road.waypoints])
	return hash(var_to_str(parts))


## Layout for the terrain baker: size, nodes and road polylines.
func layout_dict() -> Dictionary:
	var nodes: Dictionary = {}
	for node: StringName in node_ids():
		var p: Vector3 = node_position(node)
		nodes[String(node)] = [p.x, p.z]
	var road_list: Array = []
	for road: RegionRoad in roads:
		var points: Array = []
		for p: Vector3 in road.polyline(self):
			points.append([p.x, p.z])
		road_list.append({"from": String(road.from), "to": String(road.to), "kind": road.kind, "points": points})
	var c: Vector3 = center()
	return {
		"id": String(id), "region": region, "size": [size_m.x, size_m.y], "center": [c.x, c.z],
		"nodes": nodes, "roads": road_list, "layout_hash": layout_hash(),
	}
