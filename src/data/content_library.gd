class_name ContentLibrary
extends RefCounted
## Loads every content .tres under res://resources/ and indexes it by id.
##
## Multiplayer and save files should only ever pass ids around:
##   rpc("spawn_cargo", cargo.id, position)
##   var cargo: CargoData = ContentLibrary.cargo(id)

const MODULES_DIR: String = "res://resources/modules"
const CARGO_DIR: String = "res://resources/cargo"
const SECTORS_DIR: String = "res://resources/sectors"
const WEATHER_DIR: String = "res://resources/weather"
const POIS_DIR: String = "res://resources/pois"
const REGIONS_DIR: String = "res://resources/regions"

static var _modules: Dictionary[StringName, ModuleData] = {}
static var _cargo: Dictionary[StringName, CargoData] = {}
static var _sectors: Dictionary[StringName, SectorData] = {}
static var _weather: Dictionary[StringName, WeatherData] = {}
static var _pois: Dictionary[StringName, PoiData] = {}
static var _regions: Dictionary[StringName, RegionData] = {}
static var _loaded: bool = false


## Loads everything. Safe to call more than once. Returns all problems found.
static func load_all() -> PackedStringArray:
	var errors: PackedStringArray = []
	_modules.clear()
	_cargo.clear()
	_sectors.clear()
	_weather.clear()
	_pois.clear()
	_regions.clear()
	for item: ContentData in _load_dir(MODULES_DIR, errors):
		_add(_modules, item as ModuleData, item, errors)
	for item: ContentData in _load_dir(CARGO_DIR, errors):
		_add(_cargo, item as CargoData, item, errors)
	for item: ContentData in _load_dir(SECTORS_DIR, errors):
		_add(_sectors, item as SectorData, item, errors)
	for item: ContentData in _load_dir(WEATHER_DIR, errors):
		_add(_weather, item as WeatherData, item, errors)
	for item: ContentData in _load_dir(POIS_DIR, errors):
		_add(_pois, item as PoiData, item, errors)
	for item: ContentData in _load_dir(REGIONS_DIR, errors):
		_add(_regions, item as RegionData, item, errors)
	_loaded = true
	return errors


static func module(id: StringName) -> ModuleData:
	_ensure_loaded()
	return _modules.get(id)


static func cargo(id: StringName) -> CargoData:
	_ensure_loaded()
	return _cargo.get(id)


static func sector(id: StringName) -> SectorData:
	_ensure_loaded()
	return _sectors.get(id)


static func weather(id: StringName) -> WeatherData:
	_ensure_loaded()
	return _weather.get(id)


static func poi(id: StringName) -> PoiData:
	_ensure_loaded()
	return _pois.get(id)


static func region_map(id: StringName) -> RegionData:
	_ensure_loaded()
	return _regions.get(id)


static func all_pois() -> Array[PoiData]:
	_ensure_loaded()
	var result: Array[PoiData] = []
	result.assign(_pois.values())
	return result


static func all_regions() -> Array[RegionData]:
	_ensure_loaded()
	var result: Array[RegionData] = []
	result.assign(_regions.values())
	return result


static func all_modules() -> Array[ModuleData]:
	_ensure_loaded()
	var result: Array[ModuleData] = []
	result.assign(_modules.values())
	return result


static func all_cargo() -> Array[CargoData]:
	_ensure_loaded()
	var result: Array[CargoData] = []
	result.assign(_cargo.values())
	return result


static func all_sectors() -> Array[SectorData]:
	_ensure_loaded()
	var result: Array[SectorData] = []
	result.assign(_sectors.values())
	return result


static func modules_for_slot(slot: DataTypes.ModuleSlot) -> Array[ModuleData]:
	var result: Array[ModuleData] = []
	result.assign(all_modules().filter(func(m: ModuleData) -> bool: return m.slot == slot))
	return result


static func sectors_in_region(region: DataTypes.Region) -> Array[SectorData]:
	var result: Array[SectorData] = []
	result.assign(all_sectors().filter(func(s: SectorData) -> bool: return s.region == region))
	return result


static func _ensure_loaded() -> void:
	if not _loaded:
		for error: String in load_all():
			push_error("ContentLibrary: " + error)


## Walks a folder recursively. ResourceLoader.list_directory also works in
## exported builds, where .tres files are remapped.
static func _load_dir(path: String, errors: PackedStringArray) -> Array[ContentData]:
	var result: Array[ContentData] = []
	if not DirAccess.dir_exists_absolute(path):
		return result
	for entry: String in ResourceLoader.list_directory(path):
		var full: String = path.path_join(entry)
		if entry.ends_with("/"):
			result.append_array(_load_dir(full.trim_suffix("/"), errors))
			continue
		if not entry.ends_with(".tres"):
			continue
		var data: ContentData = load(full) as ContentData
		if data == null:
			errors.append("%s is not a ContentData resource" % full)
			continue
		for problem: String in data.validate():
			errors.append("%s: %s" % [full, problem])
		result.append(data)
	return result


static func _add(table: Dictionary, typed: ContentData, item: ContentData, errors: PackedStringArray) -> void:
	if typed == null:
		errors.append("%s is in the wrong folder for its type" % item.resource_path)
		return
	if table.has(item.id):
		errors.append("duplicate id '%s' in %s and %s" % [item.id, table[item.id].resource_path, item.resource_path])
		return
	table[item.id] = item
