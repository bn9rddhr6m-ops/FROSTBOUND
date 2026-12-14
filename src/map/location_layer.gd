class_name LocationLayer
extends Node3D
## Puts the run's locations on the region's slots and lays out their loot.
## Rebuilt on every peer whenever RunDirector produces a new plan, so the
## same seed gives the same places and the same loot everywhere.
##
## Loot is kept in `manifest`; the host spawns real cargo from it (see
## main.gd, CargoManager). Without a cargo system, `placeholder_loot` shows
## labelled boxes instead.

## Fallback when a location has no scene yet.
const PLACEHOLDER_SIZE: Vector3 = Vector3(14.0, 7.0, 10.0)
## Locations stand beside the road, not on it.
const ROADSIDE_OFFSET: float = 22.0

var region: RegionData
var terrain: RegionWorld
## slot id -> Array of {"spot": NodePath, "zone": int, "cargo": StringName}
var manifest: Dictionary[StringName, Array] = {}
## Show visual-only boxes for loot (when nothing spawns real cargo).
var placeholder_loot: bool = true
var stat_spots: int = 0
var stat_filled: int = 0


func setup(p_region: RegionData, p_terrain: RegionWorld, director: RunDirector) -> void:
	region = p_region
	terrain = p_terrain
	director.plan_changed.connect(_rebuild)
	if director.plan != null:
		_rebuild(director.plan)


func _rebuild(plan: RunState) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	manifest.clear()
	stat_spots = 0
	stat_filled = 0
	for s: RegionSlot in region.slots:
		var poi: PoiData = ContentLibrary.poi(plan.pois.get(s.id, &""))
		if poi == null:
			continue
		var state: DataTypes.PoiState = plan.states.get(s.id, DataTypes.PoiState.INTACT)
		var location: Node3D = _place(s, poi, state)
		manifest[s.id] = _lay_loot(location, poi, state, plan.run_seed)
	print("[loot] peer=%d seed=%d slots=%d spots=%d filled=%d layout=%d" % [
		multiplayer.get_unique_id(), plan.run_seed, manifest.size(), stat_spots, stat_filled, layout_hash()])


## Fingerprint of what lies where, to compare peers in tests.
func layout_hash() -> int:
	var slot_ids: Array[StringName] = manifest.keys()
	slot_ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var parts: PackedStringArray = []
	for slot_id: StringName in slot_ids:
		for entry: Dictionary in manifest[slot_id]:
			parts.append("%s/%s=%s" % [slot_id, entry["spot"], entry["cargo"]])
	return hash(";".join(parts))


func _place(s: RegionSlot, poi: PoiData, state: DataTypes.PoiState) -> Node3D:
	var location: Node3D
	if poi.scene != null:
		location = poi.scene.instantiate() as Node3D
	else:
		location = Node3D.new()
		location.add_child(_box(PLACEHOLDER_SIZE, Color(0.32, 0.33, 0.35)))
	location.name = String(s.id)
	var pos: Vector3 = s.position + Vector3(ROADSIDE_OFFSET, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(s.rotation_deg))
	pos.y = terrain.height_at(pos)
	location.position = pos
	location.rotation.y = deg_to_rad(s.rotation_deg)
	add_child(location)
	var label := Label3D.new()
	label.text = "%s\n%s" % [poi.display_name, DataTypes.PoiState.keys()[state].to_lower()]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 128
	label.position = Vector3(0.0, 14.0, 0.0)
	location.add_child(label)
	return location


func _lay_loot(location: Node3D, poi: PoiData, state: DataTypes.PoiState, run_seed: int) -> Array:
	var spots: Array[LootSpot] = []
	for node: Node in location.find_children("*", "LootSpot", true, false):
		spots.append(node as LootSpot)
	var zones := PackedInt32Array()
	for spot: LootSpot in spots:
		zones.append(spot.zone)
		# Spots out in the open follow the ground; inside ones keep the floor height.
		if spot.zone != DataTypes.LootZone.INSIDE:
			spot.global_position.y = terrain.height_at(spot.global_position)
	var items: Array[StringName] = LootRoller.roll(poi, state, zones, run_seed)
	var result: Array = []
	for i: int in spots.size():
		stat_spots += 1
		result.append({"spot": location.get_path_to(spots[i]), "zone": zones[i], "cargo": items[i]})
		if items[i] != &"":
			stat_filled += 1
		if items[i] != &"" and placeholder_loot:
			var cargo: CargoData = ContentLibrary.cargo(items[i])
			var size: Vector3 = cargo.size if cargo != null else Vector3.ONE * 0.5
			var crate: Node3D = _box(size, Color(0.75, 0.45, 0.15))
			crate.position.y = size.y * 0.5
			var tag := Label3D.new()
			tag.text = cargo.display_name if cargo != null else String(items[i])
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font_size = 32
			tag.position.y = 1.0
			crate.add_child(tag)
			spots[i].add_child(crate)
	return result


## Global pose of a manifest entry's spot (for spawning its cargo).
func spot_transform(slot_id: StringName, entry: Dictionary) -> Transform3D:
	var location := get_node_or_null(String(slot_id)) as Node3D
	if location == null:
		return Transform3D.IDENTITY
	var spot := location.get_node_or_null(entry["spot"]) as Node3D
	return spot.global_transform if spot != null else location.global_transform


## Visual-only box (loot placeholders and fallback buildings have no collision
## here: buildings in scenes bring their own).
static func _box(size: Vector3, color: Color) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var holder := Node3D.new()
	holder.add_child(instance)
	return holder
