class_name VehicleSystems
extends Node3D
## The crawler's survival triangle: fuel, generator power, heat.
##
## The host runs the pure-logic parts (FuelTank, Generator, CabinHeat,
## BodyHeat) and pushes results into the world: engine on/off and traction
## into Crawler, warmth into each Player. Clients only see the replicated
## numbers below and draw them on the gauges and lamps in the cab.
## Crew use the breaker panel, stove and ignition; each sends a request to the host.

const SYNC_INTERVAL: float = 0.1
const SEARCHLIGHT_ENERGY_PER_DIVISION: float = 8.0
const SEARCHLIGHT_RANGE_PER_DIVISION: float = 55.0
## The cargo that patches the hull at the workbench.
const REPAIR_CARGO: StringName = &"scrap_crate"
## How close to the workbench the crate must be, m.
const WORKBENCH_REACH: float = 2.0
const DEFAULT_HULL: HullConfig = preload("res://resources/hull/hull_mvp.tres")
const DEFAULT_WINDSHIELD: WindshieldConfig = preload("res://resources/windshield/windshield_mvp.tres")
const FROST_SHADER: Shader = preload("res://src/world/shaders/windshield_frost.gdshader")
## Client scrape requests come this often while E is held, s.
const SCRAPE_INTERVAL: float = 0.25

## Debug/test: frost on the windshield at the start of a match (--frost-now).
static var start_frost: float = 0.0

var crawler: Crawler
var fuel_config: FuelConfig
var generator_config: GeneratorConfig
var heat_config: HeatConfig
var hull_config: HullConfig
var windshield_config: WindshieldConfig = DEFAULT_WINDSHIELD
## Outside temperature, °C: the heat config's default, then the weather's.
var ambient: float

## Replicated from the host.
var fuel: float = 0.0
var cabin_temperature: float = 0.0
var levels: PackedInt32Array = PackedInt32Array()
var fuse_time_left: float = 0.0
var engine_on: bool = true
var stove_lit: bool = false
var fuse_trips: int = 0
var hull_integrity: float = HullDamage.MAX
var hull_impacts: int = 0
## Ice on the windshield, 0..1.
var windshield_frost: float = 0.0

## Host only.
var tank: FuelTank
var generator: Generator
var cabin: CabinHeat
var hull_damage: HullDamage
var windshield: WindshieldFrost
## Host: session time of each peer's last accepted scrape.
var _last_scrape: Dictionary = {}
var stat_repairs: int = 0
var _prev_velocity: Vector3 = Vector3.ZERO
var stat_fuel_out_at: float = -1.0
var _time: float = 0.0

var _fuel_gauge: DialGauge
var _hull_gauge: DialGauge
var _frost_sheet: MeshInstance3D
var _thermometer: DialGauge
var _line_lamps: Array[PanelLamp] = []
var _fuse_lamp: PanelLamp
var _stove_light: OmniLight3D
var _searchlight: SpotLight3D
var _engine_sound: AudioStreamPlayer3D
var _stove_sound: AudioStreamPlayer3D
var _relay_sound: AudioStreamPlayer3D
var _last_levels: PackedInt32Array = PackedInt32Array()
var _last_fuse: bool = false


func setup(p_crawler: Crawler, p_fuel: FuelConfig, p_generator: GeneratorConfig, p_heat: HeatConfig,
		p_hull: HullConfig = DEFAULT_HULL) -> void:
	crawler = p_crawler
	fuel_config = p_fuel
	generator_config = p_generator
	heat_config = p_heat
	hull_config = p_hull
	ambient = heat_config.default_ambient
	crawler.systems = self
	_searchlight = crawler.get_node_or_null("Visuals/Searchlight") as SpotLight3D
	reset()
	_build_interactables()
	_build_cab_instruments()
	_build_sounds()
	_build_synchronizer()
	crawler.hatch_used.connect(_on_hatch_used)


## Host: fresh tank, default switches, warm cabin (new match).
func reset() -> void:
	if not multiplayer.is_server():
		return
	tank = FuelTank.new(fuel_config)
	generator = Generator.new(generator_config)
	cabin = CabinHeat.new(heat_config)
	hull_damage = HullDamage.new(hull_config)
	windshield = WindshieldFrost.new(windshield_config)
	windshield.frost = start_frost
	_last_scrape.clear()
	_prev_velocity = Vector3.ZERO
	engine_on = true
	stove_lit = false
	stat_fuel_out_at = -1.0
	_time = 0.0
	_publish()


func line_at(index: int) -> DataTypes.PowerLine:
	return generator_config.lines[index]


func max_per_line() -> int:
	return generator_config.max_per_line


## Divisions a line receives right now (any peer, from replicated state).
func line_output(line: DataTypes.PowerLine) -> int:
	var i: int = generator_config.lines.find(line)
	if i < 0 or not engine_on or fuse_time_left > 0.0 or i >= levels.size():
		return 0
	return levels[i]


## Host: pour fuel into the tank; returns how much fit.
func add_fuel(amount: float) -> float:
	if not multiplayer.is_server():
		return 0.0
	var accepted: float = tank.add(amount)
	_publish()
	return accepted


# --- Requests from crew (host decides) ---------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request_cycle_line(index: int) -> void:
	if not _accept_request() or index < 0 or index >= generator.line_count():
		return
	generator.cycle(index)
	_publish()


@rpc("any_peer", "call_local", "reliable")
func request_toggle_stove() -> void:
	if not _accept_request():
		return
	stove_lit = not stove_lit and not tank.is_empty()
	_publish()


@rpc("any_peer", "call_local", "reliable")
func request_toggle_engine() -> void:
	if not _accept_request():
		return
	engine_on = not engine_on and not tank.is_empty()
	_publish()


## Patch the hull with the scrap crate in your hands, at the workbench.
@rpc("any_peer", "call_local", "reliable")
func request_repair() -> void:
	if not _accept_request() or crawler.cargo == null:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var player := crawler.interior_space.get_node_or_null(str(sender)) as Player
	var item: CargoItem = crawler.cargo.item_held_by(sender)
	if player == null or item == null or item.data.id != REPAIR_CARGO or hull_damage.integrity >= HullDamage.MAX:
		return
	var bench: Vector3 = crawler.local_to_interior(CrawlerLayout.workbench_box().get_center())
	if player.global_position.distance_to(bench) > WORKBENCH_REACH + 0.8:
		return
	crawler.cargo.consume(item)
	var mended: float = hull_damage.repair()
	stat_repairs += 1
	print("[hull] repaired +%d%% -> %d%%" % [roundi(mended), roundi(hull_damage.integrity)])
	_publish()
	_notice.rpc("Корпус залатано: %d%%" % roundi(hull_damage.integrity))


## Scrape the windshield by hand, standing on the track step outside the cab.
## Sent every SCRAPE_INTERVAL while the player holds E there.
@rpc("any_peer", "call_local", "unreliable_ordered")
func request_scrape() -> void:
	if not multiplayer.is_server() or windshield == null:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var player := crawler.interior_space.get_node_or_null(str(sender)) as Player
	if player == null or not player.outside or not can_scrape_from(player.global_position):
		return
	var last: float = _last_scrape.get(sender, -1.0)
	var seconds: float = SCRAPE_INTERVAL if last < 0.0 else clampf(_time - last, 0.0, SCRAPE_INTERVAL * 1.5)
	_last_scrape[sender] = _time
	windshield.scrape(seconds)
	_publish()


## Can someone at this world position reach the windshield right now?
func can_scrape_from(world_position: Vector3) -> bool:
	if crawler.speed_kmh() > windshield_config.scrape_max_speed_kmh:
		return false
	for point: Vector3 in CrawlerLayout.windshield_scrape_points():
		var offset: Vector3 = crawler.local_to_world(point) - world_position
		offset.y = 0.0
		if offset.length() <= windshield_config.scrape_reach:
			return true
	return false


## Is this world position by the cab's step at all (whatever the speed)?
func near_scrape_point(world_position: Vector3) -> bool:
	for point: Vector3 in CrawlerLayout.windshield_scrape_points():
		var offset: Vector3 = crawler.local_to_world(point) - world_position
		offset.y = 0.0
		if offset.length() <= windshield_config.scrape_reach:
			return true
	return false


## A short line on every crew member's screen.
@rpc("authority", "call_local", "reliable")
func _notice(text: String) -> void:
	var me := crawler.interior_space.get_node_or_null(str(multiplayer.get_unique_id())) as Player
	if me != null:
		me.show_notice(text, 3.0)


## Only the host acts, and only for crew who are inside.
func _accept_request() -> bool:
	if not multiplayer.is_server():
		return false
	var player := crawler.interior_space.get_node_or_null(str(multiplayer.get_remote_sender_id())) as Player
	return player == null or not player.outside


# --- Simulation (host) ------------------------------------------------------

func _physics_process(delta: float) -> void:
	if multiplayer.is_server() and tank != null:
		_simulate(delta)


func _simulate(delta: float) -> void:
	_time += delta
	generator.step(delta, engine_on)
	var rate: float = tank.burn_rate(engine_on, absf(crawler.throttle), generator.divisions_in_use(), stove_lit)
	tank.step(delta, rate)
	if tank.is_empty():
		if engine_on or stove_lit:
			stat_fuel_out_at = _time
			print("[systems] fuel ran out at %.0f s: engine stalled" % _time)
		engine_on = false
		stove_lit = false

	var weather: Weather = Weather.instance
	var threats: ThreatDirector = ThreatDirector.instance
	ambient = weather.current().outside_temperature if weather != null else heat_config.default_ambient
	var chill: float = weather.wind_chill_factor() if weather != null else 1.0
	var heating: int = generator.output(DataTypes.PowerLine.CABIN_HEATING)
	var hull_drain: float = threats.hull_drain() if threats != null else 0.0
	var wind: float = weather.current().wind if weather != null else 0.0
	windshield.step(delta, ambient, wind, heating)
	_check_impact(delta)
	cabin.step(delta, ambient, cabin.gain(engine_on, heating, stove_lit) - hull_drain - hull_damage.leak())

	crawler.engine_running = engine_on
	var traction: int = generator.output(DataTypes.PowerLine.TRACTION_BOOST)
	crawler.drive_multiplier = (1.0 + generator_config.traction_bonus_per_division * float(traction)) * hull_damage.drive_factor()

	var stove_point: Vector3 = crawler.local_to_interior(CrawlerLayout.stove_box(crawler.config.hull_size).get_center())
	for child: Node in crawler.interior_space.get_children():
		var player := child as Player
		if player == null:
			continue
		var near_stove: bool = stove_lit and not player.outside \
				and (player.global_position + Vector3.UP * 0.9).distance_to(stove_point) <= heat_config.stove_reach
		var drain: float = threats.player_drain(player.get_multiplayer_authority()) if threats != null else 0.0
		player.warmth = BodyHeat.step(player.warmth, delta,
				BodyHeat.rate(heat_config, player.outside, cabin.temperature, near_stove, chill, drain))
	_publish()


## Host: a sudden loss of speed is a hit (ice block, rock, wall).
func _check_impact(delta: float) -> void:
	var velocity: Vector3 = crawler.current_velocity()
	velocity.y = 0.0
	var lost: float = maxf(_prev_velocity.length() - velocity.length(), 0.0)
	_prev_velocity = velocity
	var damage: float = hull_damage.step(delta, lost)
	if damage > 0.0:
		print("[hull] impact at %.1f m/s lost: -%d%% -> %d%%" % [lost, roundi(damage), roundi(hull_damage.integrity)])
		_notice.rpc("Удар! Корпус %d%%" % roundi(hull_damage.integrity))


func _publish() -> void:
	fuel = tank.fuel
	cabin_temperature = cabin.temperature
	levels = generator.levels.duplicate()
	fuse_time_left = generator.fuse_time_left
	fuse_trips = generator.trips
	hull_integrity = hull_damage.integrity
	hull_impacts = hull_damage.impacts
	windshield_frost = windshield.frost


func _on_hatch_used() -> void:
	if multiplayer.is_server() and cabin != null:
		cabin.hatch_used()


# --- Presentation (every peer) ----------------------------------------------

func _process(_delta: float) -> void:
	if _fuel_gauge == null:
		return
	_fuel_gauge.set_value(fuel, "Пальне %d л" % roundi(fuel))
	_thermometer.set_value(cabin_temperature, "Салон %+d °C" % roundi(cabin_temperature))
	_hull_gauge.set_value(hull_integrity, "Корпус %d%%" % roundi(hull_integrity))
	var powered: bool = engine_on and fuse_time_left <= 0.0
	for i: int in _line_lamps.size():
		_line_lamps[i].set_on(powered and i < levels.size() and levels[i] > 0)
	_fuse_lamp.set_on(fuse_time_left > 0.0)
	_stove_light.visible = stove_lit
	_frost_sheet.visible = windshield_frost > 0.005
	(_frost_sheet.material_override as ShaderMaterial).set_shader_parameter(&"frost", windshield_frost)
	_update_sounds()
	if _searchlight != null:
		var beam: int = line_output(DataTypes.PowerLine.SEARCHLIGHT_SONAR)
		_searchlight.visible = beam > 0
		_searchlight.light_energy = SEARCHLIGHT_ENERGY_PER_DIVISION * float(beam)
		_searchlight.spot_range = SEARCHLIGHT_RANGE_PER_DIVISION * float(maxi(beam, 1))


# --- Building ---------------------------------------------------------------

func _build_interactables() -> void:
	var hull: Vector3 = crawler.config.hull_size
	var stove := Stove.new()
	stove.name = "Stove"
	_add_interactable(stove, CrawlerLayout.stove_box(hull))
	var filler := FuelFiller.new()
	filler.name = "FuelFiller"
	_add_interactable(filler, CrawlerLayout.fuel_filler_box(hull))
	var ignition := Ignition.new()
	ignition.name = "Ignition"
	_add_interactable(ignition, CrawlerLayout.ignition_box(hull))
	var bench := Workbench.new()
	bench.name = "Workbench"
	# A hair bigger than the furniture block, so a look at the bench hits the interactable.
	_add_interactable(bench, CrawlerLayout.workbench_box().grow(0.03))
	for i: int in generator_config.lines.size():
		var breaker := BreakerSwitch.new()
		breaker.name = "Breaker%d" % i
		breaker.index = i
		_add_interactable(breaker, CrawlerLayout.breaker_switch_box(hull, i))


## Collision in the interior proxy, matching box mesh on the crawler.
func _add_interactable(item: Interactable, box: AABB) -> void:
	item.crawler = crawler
	item.collision_layer = Crawler.INTERIOR_LAYER
	item.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = box.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = box.get_center()
	item.add_child(collision)
	crawler.interior_space.add_child(item)

	if (item is Stove or item is Workbench) and crawler.has_furnished_interior():
		return  # the prop is drawn by CrawlerInterior
	var mesh := BoxMesh.new()
	mesh.size = box.size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.2, 0.22) if item is not Stove else Color(0.12, 0.1, 0.09)
	material.metallic = 0.7
	material.roughness = 0.5
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = item.name
	visual.mesh = mesh
	visual.position = box.get_center()
	if item is Ignition:
		_add_ignition_key(visual, box.size)
	crawler.attach_visual(visual, self)


func _build_cab_instruments() -> void:
	var hull: Vector3 = crawler.config.hull_size
	_fuel_gauge = DialGauge.new()
	_fuel_gauge.name = "FuelGauge"
	_fuel_gauge.position = CrawlerLayout.fuel_gauge_point(hull)
	add_child(_fuel_gauge)
	_fuel_gauge.build("Пальне", 0.0, fuel_config.capacity, Color(0.9, 0.86, 0.72))

	_thermometer = DialGauge.new()
	_thermometer.name = "Thermometer"
	_thermometer.position = CrawlerLayout.thermometer_point(hull)
	add_child(_thermometer)
	_thermometer.build("Салон", -40.0, 40.0, Color(0.8, 0.86, 0.9))

	_hull_gauge = DialGauge.new()
	_hull_gauge.name = "HullGauge"
	_hull_gauge.position = CrawlerLayout.hull_gauge_point(hull)
	add_child(_hull_gauge)
	_hull_gauge.build("Корпус", 0.0, HullDamage.MAX, Color(0.85, 0.8, 0.75))

	for i: int in generator_config.lines.size():
		var lamp := PanelLamp.new()
		lamp.name = "LineLamp%d" % i
		lamp.position = CrawlerLayout.breaker_lamp_point(hull, i)
		crawler.attach_visual(lamp, self)
		lamp.build(Color(1.0, 0.75, 0.3))
		_line_lamps.append(lamp)
	_fuse_lamp = PanelLamp.new()
	_fuse_lamp.name = "FuseLamp"
	_fuse_lamp.position = CrawlerLayout.fuse_lamp_point(hull, generator_config.lines.size())
	crawler.attach_visual(_fuse_lamp, self)
	_fuse_lamp.build(Color(1.0, 0.1, 0.05))

	_stove_light = OmniLight3D.new()
	_stove_light.name = "StoveGlow"
	_stove_light.light_color = Color(1.0, 0.45, 0.15)
	_stove_light.light_energy = 1.4
	_stove_light.omni_range = 4.0
	_stove_light.position = CrawlerLayout.stove_box(hull).get_center() + Vector3(-0.6, 0.2, 0.0)
	crawler.attach_visual(_stove_light, self)

	# Ice on the windshield: a sheet just behind the glass, so the driver looks through it.
	var sheet_box: AABB = CrawlerLayout.windshield_frost_box()
	var quad := QuadMesh.new()
	quad.size = Vector2(sheet_box.size.x, sheet_box.size.y)
	var frost_material := ShaderMaterial.new()
	frost_material.shader = FROST_SHADER
	_frost_sheet = MeshInstance3D.new()
	_frost_sheet.name = "WindshieldFrost"
	_frost_sheet.mesh = quad
	_frost_sheet.material_override = frost_material
	_frost_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frost_sheet.position = sheet_box.get_center()
	_frost_sheet.visible = false
	crawler.attach_visual(_frost_sheet, self)


# --- Sound (synthesized, see ProceduralSounds) -------------------------------

func _build_sounds() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var hull: Vector3 = crawler.config.hull_size
	_engine_sound = _sound_at("EngineSound", ProceduralSounds.diesel_loop(), Vector3(0.0, 0.0, -hull.z * 0.25), 3.0)
	_stove_sound = _sound_at("StoveSound", ProceduralSounds.stove_loop(), CrawlerLayout.stove_box(hull).get_center(), 0.6)
	_relay_sound = _sound_at("RelaySound", ProceduralSounds.relay_click(), CrawlerLayout.breaker_switch_box(hull, 0).get_center(), 0.8)
	_engine_sound.play()
	_stove_sound.play()


func _sound_at(node_name: String, stream: AudioStream, at: Vector3, unit_size: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = node_name
	player.stream = stream
	player.unit_size = unit_size
	player.position = at
	add_child(player)
	return player


func _update_sounds() -> void:
	if _engine_sound == null:
		return
	var load_share: float = clampf(crawler.speed_kmh() / maxf(crawler.config.max_speed * 3.6, 1.0), 0.0, 1.0)
	_engine_sound.volume_db = 0.0 if engine_on else -80.0
	_engine_sound.pitch_scale = lerpf(_engine_sound.pitch_scale, 0.85 + 0.6 * load_share, 0.05)
	_stove_sound.volume_db = -4.0 if stove_lit else -80.0
	var fuse: bool = fuse_time_left > 0.0
	if (levels != _last_levels and not _last_levels.is_empty()) or fuse != _last_fuse:
		_relay_sound.play()
	_last_levels = levels.duplicate()
	_last_fuse = fuse


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	for property: String in [".:fuel", ".:cabin_temperature", ".:levels", ".:fuse_time_left", ".:engine_on", ".:stove_lit", ".:fuse_trips", ".:hull_integrity", ".:hull_impacts", ".:windshield_frost"]:
		var path := NodePath(property)
		replication.add_property(path)
		replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = SYNC_INTERVAL
	add_child(sync)


## Brass lock barrel with a key in it on the ignition box's face (towards the driver, +Z).
static func _add_ignition_key(box_visual: MeshInstance3D, size: Vector3) -> void:
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.62, 0.46, 0.2)
	brass.metallic = 1.0
	brass.roughness = 0.3
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.025
	barrel.bottom_radius = 0.03
	barrel.height = 0.03
	barrel.material = brass
	var lock := MeshInstance3D.new()
	lock.mesh = barrel
	lock.rotation.x = PI * 0.5
	lock.position = Vector3(0.0, 0.0, size.z * 0.5 + 0.015)
	box_visual.add_child(lock)
	var blade := BoxMesh.new()
	blade.size = Vector3(0.012, 0.05, 0.04)
	blade.material = brass
	var key := MeshInstance3D.new()
	key.mesh = blade
	key.position = Vector3(0.0, 0.0, size.z * 0.5 + 0.045)
	box_visual.add_child(key)
	var bow := TorusMesh.new()
	bow.inner_radius = 0.012
	bow.outer_radius = 0.025
	bow.material = brass
	var ring := MeshInstance3D.new()
	ring.mesh = bow
	ring.rotation.z = PI * 0.5
	ring.position = Vector3(0.0, 0.0, size.z * 0.5 + 0.08)
	box_visual.add_child(ring)
