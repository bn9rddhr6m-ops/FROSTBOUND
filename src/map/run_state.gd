class_name RunState
extends RefCounted
## Everything the seed decided for one run of one region. The host builds it
## with RunPlanner; clients get it as a Dictionary of ids (to_dict / from_dict)
## or rebuild it themselves from the seed.

var run_seed: int = 0
var region_id: StringName = &""
## slot id -> PoiData id
var pois: Dictionary[StringName, StringName] = {}
## slot id -> DataTypes.PoiState
var states: Dictionary[StringName, int] = {}
## Index into RegionData.roads, -1 if every road is open.
var closed_road: int = -1
## Weather id per road index (&"" when the sector has no weather pool).
var road_weather: Array[StringName] = []


func to_dict() -> Dictionary:
	return {
		"seed": run_seed,
		"region": String(region_id),
		"pois": pois.duplicate(),
		"states": states.duplicate(),
		"closed_road": closed_road,
		"road_weather": road_weather.duplicate(),
	}


static func from_dict(data: Dictionary) -> RunState:
	var state: RunState = RunState.new()
	state.run_seed = int(data.get("seed", 0))
	state.region_id = StringName(data.get("region", ""))
	state.pois.assign(data.get("pois", {}))
	state.states.assign(data.get("states", {}))
	state.closed_road = int(data.get("closed_road", -1))
	state.road_weather.assign(data.get("road_weather", []))
	return state


func describe() -> String:
	var parts: PackedStringArray = []
	var slot_ids: Array[StringName] = pois.keys()
	slot_ids.sort()
	for slot_id: StringName in slot_ids:
		parts.append("%s=%s(%s)" % [slot_id, pois[slot_id], DataTypes.PoiState.keys()[states[slot_id]]])
	return "seed=%d region=%s %s closed_road=%d" % [run_seed, region_id, " ".join(parts), closed_road]
