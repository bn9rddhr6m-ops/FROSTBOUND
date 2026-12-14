class_name RunPlanner
extends RefCounted
## Turns a region and a seed into a RunState. Pure and deterministic: the same
## region, seed and content always give the same plan, on every peer.

const RULES_PATH: String = "res://resources/map/map_rules.tres"


static func rules() -> MapRules:
	return load(RULES_PATH) as MapRules


static func plan(region: RegionData, run_seed: int, map_rules: MapRules = null) -> RunState:
	if map_rules == null:
		map_rules = rules()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, String(region.id)])
	var state: RunState = RunState.new()
	state.run_seed = run_seed
	state.region_id = region.id

	for s: RegionSlot in region.slots:
		var poi: PoiData = _pick_poi(region.region, s.family, rng)
		if poi == null:
			continue
		state.pois[s.id] = poi.id
		state.states[s.id] = _pick_weighted(poi.state_weights, rng)

	# One closure per leg: the half before the outpost, then the half after.
	for leg: Array in [[RegionData.ENTRY, RegionData.OUTPOST], [RegionData.OUTPOST, RegionData.EXIT]]:
		var closable: Array[int] = []
		for i: int in region.roads.size():
			var road: RegionRoad = region.roads[i]
			if road.kind == DataTypes.RoadKind.MAIN or not _in_leg(region, road, leg[0], leg[1]):
				continue
			var trial: PackedInt32Array = state.closed_roads.duplicate()
			trial.append(i)
			if region.is_reachable(RegionData.ENTRY, RegionData.EXIT, trial):
				closable.append(i)
		if not closable.is_empty() and rng.randf() < map_rules.close_road_chance:
			state.closed_roads.append(closable[rng.randi_range(0, closable.size() - 1)])
	state.closed_roads.sort()

	for road: RegionRoad in region.roads:
		var pool: Array[WeatherData] = road.sector.weather_pool if road.sector != null else ([] as Array[WeatherData])
		state.road_weather.append(pool[rng.randi_range(0, pool.size() - 1)].id if not pool.is_empty() else &"")
	return state


## True if the road lies between leg_from and leg_to: reachable from leg_from
## and leading on to leg_to.
static func _in_leg(region: RegionData, road: RegionRoad, leg_from: StringName, leg_to: StringName) -> bool:
	return region.is_reachable(leg_from, road.from) and region.is_reachable(road.to, leg_to) \
		and road.from != leg_to and road.to != leg_from


## Candidates sorted by id so that load order never changes the result.
static func candidates(region: DataTypes.Region, family: DataTypes.PoiFamily) -> Array[PoiData]:
	var result: Array[PoiData] = []
	result.assign(ContentLibrary.all_pois().filter(
		func(p: PoiData) -> bool: return p.region == region and p.family == family and p.pick_weight > 0.0))
	result.sort_custom(func(a: PoiData, b: PoiData) -> bool: return String(a.id) < String(b.id))
	return result


static func _pick_poi(region: DataTypes.Region, family: DataTypes.PoiFamily, rng: RandomNumberGenerator) -> PoiData:
	var options: Array[PoiData] = candidates(region, family)
	if options.is_empty():
		return null
	var weights: PackedFloat32Array = []
	for p: PoiData in options:
		weights.append(p.pick_weight)
	return options[_pick_weighted(weights, rng)]


static func _pick_weighted(weights: PackedFloat32Array, rng: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += maxf(w, 0.0)
	var roll: float = rng.randf() * total
	for i: int in weights.size():
		roll -= maxf(weights[i], 0.0)
		if roll < 0.0:
			return i
	return weights.size() - 1
