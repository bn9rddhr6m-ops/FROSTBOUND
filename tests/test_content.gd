extends SceneTree
## Loads all content and checks it. Exit code 1 on any problem.
##   godot --headless --path . --script res://tests/test_content.gd


func _init() -> void:
	var errors: PackedStringArray = ContentLibrary.load_all()

	# Cross-file checks that a single resource cannot do on its own.
	for module: ModuleData in ContentLibrary.all_modules():
		if module.tier > 1 and module.requires == null:
			errors.append("module %s: tier %d without 'requires'" % [module.id, module.tier])
		if module.requires != null and module.requires.tier >= module.tier:
			errors.append("module %s: requires a module of the same or higher tier" % module.id)
	for slot: int in DataTypes.ModuleSlot.values():
		var starters: int = ContentLibrary.modules_for_slot(slot).filter(
			func(m: ModuleData) -> bool: return m.has_tag(&"starter")).size()
		if starters == 0:
			errors.append("slot %s has no starter module" % DataTypes.ModuleSlot.keys()[slot])
	for region: int in DataTypes.Region.values():
		if ContentLibrary.sectors_in_region(region).is_empty():
			errors.append("region %s has no sectors" % DataTypes.Region.keys()[region])

	errors.append_array(_check_map())

	# StatModifier math.
	var mods: Array[StatModifier] = []
	for pair: Array in [[StatModifier.Op.MULTIPLY, 1.5], [StatModifier.Op.ADD, 10.0]]:
		var m: StatModifier = StatModifier.new()
		m.stat = DataTypes.Stat.MAX_SPEED
		m.op = pair[0]
		m.value = pair[1]
		mods.append(m)
	var speed: float = StatModifier.apply_all(10.0, DataTypes.Stat.MAX_SPEED, mods)
	if not is_equal_approx(speed, 30.0):
		errors.append("StatModifier.apply_all: expected 30, got %s" % speed)

	print("Content: %d modules, %d cargo, %d sectors, %d regions, %d locations" % [
		ContentLibrary.all_modules().size(),
		ContentLibrary.all_cargo().size(),
		ContentLibrary.all_sectors().size(),
		ContentLibrary.all_regions().size(),
		ContentLibrary.all_pois().size(),
	])
	for error: String in errors:
		printerr("  FAIL " + error)
	print("OK" if errors.is_empty() else "%d problem(s)" % errors.size())
	quit(0 if errors.is_empty() else 1)


## Region maps, locations and seeded placement.
func _check_map() -> PackedStringArray:
	var errors: PackedStringArray = []
	var rules: MapRules = RunPlanner.rules()
	if rules == null or rules.fill_chance.size() != DataTypes.PoiState.size():
		errors.append("map_rules.tres missing or fill_chance has the wrong size")
		return errors
	for region: RegionData in ContentLibrary.all_regions():
		for s: RegionSlot in region.slots:
			if RunPlanner.candidates(region.region, s.family).is_empty():
				errors.append("region %s: no location for slot %s (%s)" % [
					region.id, s.id, DataTypes.PoiFamily.keys()[s.family]])
		if region.terrain == null:
			errors.append("region %s: no baked terrain (run tools/terrain/bake.sh)" % region.id)
		elif region.terrain.layout_hash != region.layout_hash():
			errors.append("region %s: terrain was baked for another layout, rebake (tools/terrain/bake.sh)" % region.id)
		var main_m: float = 0.0
		for road: RegionRoad in region.roads:
			if road.kind == DataTypes.RoadKind.MAIN:
				main_m += road.length_m(region)
		if main_m < 8000.0:
			errors.append("region %s: main road is only %.0f m, too short for a long run" % [region.id, main_m])
		print("[map] %s: %.0fx%.0f m, %d slots, %d roads, main road %.1f km" % [
			region.id, region.size_m.x, region.size_m.y, region.slots.size(), region.roads.size(), main_m / 1000.0])
		var plans: Dictionary[String, bool] = {}
		for run_seed: int in range(1, 41):
			var a: RunState = RunPlanner.plan(region, run_seed, rules)
			var b: RunState = RunPlanner.plan(region, run_seed, rules)
			if a.to_dict() != b.to_dict():
				errors.append("region %s: seed %d gives two different plans" % [region.id, run_seed])
			if RunState.from_dict(a.to_dict()).to_dict() != a.to_dict():
				errors.append("region %s: RunState does not survive to_dict/from_dict" % region.id)
			if a.pois.size() != region.slots.size():
				errors.append("region %s: seed %d left a slot empty" % [region.id, run_seed])
			for road_index: int in a.closed_roads:
				if region.roads[road_index].kind == DataTypes.RoadKind.MAIN:
					errors.append("region %s: seed %d closed the main road" % [region.id, run_seed])
			if not region.is_reachable(RegionData.ENTRY, RegionData.EXIT, a.closed_roads):
				errors.append("region %s: seed %d cut off the exit" % [region.id, run_seed])
			plans[a.describe().substr(a.describe().find(" region="))] = true
		if plans.size() < 10:
			errors.append("region %s: 40 seeds gave only %d different plans" % [region.id, plans.size()])
		var sample: RunState = RunPlanner.plan(region, 7, rules)
		print("[map] %s" % sample.describe())

	# Location scenes: a marker for every zone that has a loot table.
	for poi: PoiData in ContentLibrary.all_pois():
		if poi.scene == null:
			continue
		var scene_root: Node = poi.scene.instantiate()
		var found: Dictionary[int, int] = {}
		for spot: Node in scene_root.find_children("*", "LootSpot", true, false):
			found[(spot as LootSpot).zone] = found.get((spot as LootSpot).zone, 0) + 1
		for zone: int in DataTypes.LootZone.values():
			if not poi.loot_for_zone(zone).is_empty() and found.get(zone, 0) == 0:
				errors.append("location %s: has %s loot but no LootSpot in that zone" % [poi.id, DataTypes.LootZone.keys()[zone]])
		scene_root.free()

	# Loot: deterministic, and looted places hold less than occupied ones.
	var zones: PackedInt32Array = []
	for i: int in 30:
		zones.append(i % DataTypes.LootZone.size())
	for poi: PoiData in ContentLibrary.all_pois():
		var first: Array[StringName] = LootRoller.roll(poi, DataTypes.PoiState.INTACT, zones, 11, rules)
		if first != LootRoller.roll(poi, DataTypes.PoiState.INTACT, zones, 11, rules):
			errors.append("location %s: loot roll is not deterministic" % poi.id)
		for item: StringName in first:
			if item != &"" and ContentLibrary.cargo(item) == null:
				errors.append("location %s: rolled unknown cargo '%s'" % [poi.id, item])
	var looted: int = 0
	var occupied: int = 0
	for run_seed: int in 50:
		for poi: PoiData in ContentLibrary.all_pois():
			looted += LootRoller.roll(poi, DataTypes.PoiState.LOOTED, zones, run_seed, rules).count(&"")
			occupied += LootRoller.roll(poi, DataTypes.PoiState.OCCUPIED, zones, run_seed, rules).count(&"")
	if looted <= occupied:
		errors.append("looted places should have more empty markers than occupied ones")
	return errors
