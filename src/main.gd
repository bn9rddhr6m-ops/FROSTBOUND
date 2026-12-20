extends Node
## Entry point: lobby UI, then builds the world and spawns players.
##
## Command-line options (after `--`), handy for testing two instances:
##   --host                 host immediately
##   --join=ADDRESS         join immediately (e.g. --join=127.0.0.1)
##   --bot-drive            local player takes the wheel and drives in a circle
##   --bot-exit             local player steps out of the rear hatch
##   --quit-after=SECONDS   print a status report and quit (headless tests)
##   --trace                print crawler state once per second
##   --bot-brake            bot drives straight, brakes hard by reversing, then circles
##   --sim-jitter=MS        fake extra network jitter (0..MS ms) on received snapshots
##   --sim-loss=PERCENT     fake packet loss on received snapshots
##   --net-naive            old smoothing (chase the latest packet), for comparison
##   --quick-start          skip the briefing (the match starts at once)
##   --bot-crawl            bot drives stop-and-go straight ahead (sortie tests)
##   --bot-evac             bot drives straight to the evac beacon, sounding the horn once
##   --bot-restart          host starts a new match 2 s after the result screen
##   --bot-sortie=N         local player does N sorties out of the hatch and back
##   --bot-breaker          local player flips the heating switch once after 3 s (trips the fuse)
##   --time-scale=N         run the game N times faster (long balance tests)
##   --quit-on-result       report and quit 1 s after the match ends
##   --seed=N               host plans the first run with seed N (then N+1, N+2...)
##   --bot-carry=N          local player fetches N fuel cans from outside and pours them in
##   --bot-rescue           host freezes the first other player, carries them to the stove, thaws them
##   --region               region landscape plus its locations and loot (all peers)
##   --screenshot=S:PATH    save the local view as PNG after S seconds
##   --test-range           small flat test range instead of the region (all peers; fast tests)
## Without --region or --test-range the game runs on the bare region landscape.
##   --view=X,Y,Z,YAW,PITCH fixed camera on the crawler (crawler-local metres, degrees; look tests)
##   --chase-cam            view the crawler from an orbiting outside camera (showcase, videos)
##   --no-threats           no Світлоїди (balance tests of other systems)
##   --threat-now           host sends one Світлоїд from behind the crawler right away
##   --bot-navigator        local player takes the navigator seat and keeps the beam on the nearest eater
##   --bot-flare            local player steps outside and lights a flare when an eater comes close
##   --bot-ram              driver floors it into a block of ice 40 m ahead (all peers build the block)
##   --bot-repair           local player fetches the scrap crate to the workbench once the hull is dented
##   --frost-now            the windshield starts the match fully iced over
##   --bot-scrape           local player goes out and scrapes the windshield once it has iced up
##   --bot-poles            local player takes the navigator seat and holds the beam on the nearest road pole ahead
##   --road-start=M         the crawler starts M metres along the main road, facing along it
##   --weather-at=SECONDS   start the weather clock this far into the night (look tests)

const INTERIOR_ORIGIN: Vector3 = Vector3(0.0, -500.0, 0.0)
const CRAWLER_SPAWN: Vector3 = Vector3(0.0, 2.5, 0.0)
const CRAWLER_CONFIG: CrawlerConfig = preload("res://resources/crawlers/kv4_mammoth.tres")
const SESSION_CONFIG: SessionConfig = preload("res://resources/session/mvp_session.tres")
const FUEL_CONFIG: FuelConfig = preload("res://resources/power/fuel_mvp.tres")
const GENERATOR_CONFIG: GeneratorConfig = preload("res://resources/power/generator_mvp.tres")
const HEAT_CONFIG: HeatConfig = preload("res://resources/heat/heat_mvp.tres")
const WEATHER_TIMELINE: WeatherTimeline = preload("res://resources/weather_timelines/mvp_night.tres")
const THREAT_CONFIG: ThreatConfig = preload("res://resources/threats/light_eaters_mvp.tres")
## Region whose map and seeded content this build plays.
const REGION_ID: StringName = &"coastal_shelf"
## --bot-crawl drives stop-and-go: full throttle for CRAWL_PUSH s, then coasts
## for the rest of CRAWL_PERIOD. Keyboard throttle is all-or-nothing, so this
## is how a real driver creeps along for crew climbing back in.
const CRAWL_PERIOD: float = 3.0
const CRAWL_PUSH: float = 0.4

var _lobby: Control
var _address_edit: LineEdit
var _status: Label
var _world: Node3D
var _interior: Node3D
var _crawler: Crawler
var _spawner: MultiplayerSpawner
var _bot_drive: bool = false
var _bot_brake: bool = false
## Client-side smoothness stats of the rendered crawler (see _measure_smoothness).
var _render_history: PackedVector3Array = PackedVector3Array()
var _smooth_sum_sq: float = 0.0
var _smooth_max: float = 0.0
var _smooth_samples: int = 0
## Skip spawn and connection settling before measuring.
var _measure_after: float = 3.0
var _bot_exit: bool = false
var _bot_crawl: bool = false
var _bot_evac: bool = false
var _bot_restart: bool = false
var _bot_sorties: int = 0
var _sortie_bot: SortieBot
var _quick_start: bool = false
var _bot_breaker: bool = false
var _quit_on_result: bool = false
var _session: GameSession
var _run: RunDirector
## Which world every peer builds. All peers must pass the same flag.
enum WorldKind { LANDSCAPE, REGION, TEST_RANGE }
var _world_kind: WorldKind = WorldKind.LANDSCAPE
## Where the crawler started on the region map, for the progress report.
var _region_start: Vector3 = Vector3.ZERO
var _bot_carry: int = 0
var _bot_rescue: bool = false
var _chase_cam: bool = false
## --view: fixed debug camera in crawler-local space (x, y, z, yaw, pitch in degrees).
var _view: PackedFloat64Array = PackedFloat64Array()
## Host: spawn slot of each connected peer (peer id -> slot).
var _spawn_slots: Dictionary = {}
var _carry_bot: CarryBot
var _cargo: CargoManager
var _locations: LocationLayer
var _weather: Weather
var _poles: RoadPoles
## --road-start=M: the crawler starts M metres along the main road (look tests).
var _road_start: float = -1.0
var _threats: ThreatDirector
var _bot_navigator: bool = false
var _bot_flare: bool = false
var _bot_ram: bool = false
var _bot_repair: bool = false
var _bot_scrape: bool = false
var _bot_poles: bool = false
## CPU cost per frame, sampled after the settle time (the [perf] report line).
var _perf_process_ms: PackedFloat32Array = PackedFloat32Array()
var _perf_physics_ms: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	InputSetup.ensure_actions()
	_build_lobby()
	Net.connection_failed.connect(_on_connection_failed)
	Net.server_lost.connect(_on_server_lost)
	_handle_cmdline()


# --- Lobby ------------------------------------------------------------------

func _build_lobby() -> void:
	_lobby = CenterContainer.new()
	_lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_lobby)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360.0, 0.0)
	box.add_theme_constant_override(&"separation", 10)
	_lobby.add_child(box)

	var title := Label.new()
	title.text = "LAST HEAT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 32)
	box.add_child(title)

	var host_button := Button.new()
	host_button.text = "Створити гру (хост)"
	host_button.pressed.connect(_host)
	box.add_child(host_button)

	_address_edit = LineEdit.new()
	_address_edit.text = "127.0.0.1"
	_address_edit.placeholder_text = "IP хоста"
	box.add_child(_address_edit)

	var join_button := Button.new()
	join_button.text = "Приєднатися"
	join_button.pressed.connect(func() -> void: _join(_address_edit.text.strip_edges()))
	box.add_child(join_button)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status)


func _host() -> void:
	var err := Net.host()
	if err != OK:
		_status.text = "Не вдалося створити гру (порт %d зайнятий?)" % Net.DEFAULT_PORT
		return
	_start_world()
	_spawn_crew_member(multiplayer.get_unique_id())
	multiplayer.peer_connected.connect(_spawn_crew_member)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[net] hosting on port %d" % Net.DEFAULT_PORT)


func _join(address: String) -> void:
	var err := Net.join(address)
	if err != OK:
		_status.text = "Помилка підключення: %s" % error_string(err)
		return
	# Build the world right away so replicated nodes have somewhere to land.
	_start_world()
	Net.connection_succeeded.connect(func() -> void: print("[net] connected as peer %d" % multiplayer.get_unique_id()))
	print("[net] connecting to %s:%d" % [address, Net.DEFAULT_PORT])


func _on_connection_failed(reason: String) -> void:
	_back_to_lobby(reason)


func _on_server_lost() -> void:
	_back_to_lobby("Хост завершив гру")


func _back_to_lobby(message: String) -> void:
	print("[net] %s" % message)
	if _world != null:
		_world.queue_free()
		_world = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lobby.show()
	_status.text = message


# --- World ------------------------------------------------------------------

func _start_world() -> void:
	_lobby.hide()
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	var spawn: Vector3 = CRAWLER_SPAWN
	var evac: Vector3 = TestRange.EVAC_POSITION
	var region: RegionData = ContentLibrary.region_map(REGION_ID)
	var terrain: RegionWorld = null
	if _world_kind != WorldKind.TEST_RANGE:
		terrain = RegionWorld.new(region).build(_world)
		spawn = region.entry_position + Vector3(0.0, terrain.height_at(region.entry_position) + CRAWLER_SPAWN.y, 0.0)
		evac = region.exit_position
		_region_start = spawn
		print("[region] %s %s size=%.0fx%.0f m built in %.1f s spawn=%s exit=%s" % [
			region.id, WorldKind.keys()[_world_kind].to_lower(), region.size_m.x, region.size_m.y, terrain.build_seconds, spawn.snapped(Vector3.ONE * 0.1), evac])
	else:
		TestRange.build(_world)

	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.position = INTERIOR_ORIGIN
	_world.add_child(_interior)

	_crawler = Crawler.new()
	_crawler.name = "Crawler"
	_crawler.position = spawn
	if terrain != null and _road_start >= 0.0:
		var on_road: Transform3D = RoadPoles.main_road_transform(region, terrain, _road_start)
		_crawler.position = on_road.origin + Vector3.UP * CRAWLER_SPAWN.y
		_crawler.basis = on_road.basis
	_world.add_child(_crawler)
	_crawler.build(CRAWLER_CONFIG, _interior)
	var systems := VehicleSystems.new()
	systems.name = "Systems"
	_crawler.add_child(systems)
	systems.setup(_crawler, FUEL_CONFIG, GENERATOR_CONFIG, HEAT_CONFIG)
	if _chase_cam:
		var chase := ChaseCamera.new()
		chase.name = "ChaseCamera"
		chase.crawler = _crawler
		_world.add_child(chase)
		chase.make_current()
	if _view.size() >= 5:
		var view := Camera3D.new()
		view.name = "ViewCamera"
		view.fov = 75.0
		view.near = 0.05
		view.position = Vector3(_view[0], _view[1], _view[2])
		view.rotation_degrees = Vector3(_view[4], _view[3], 0.0)
		_crawler.add_child(view)
		view.make_current()
		# The local player's camera takes over when it spawns; take it back.
		get_tree().create_timer(1.0).timeout.connect(view.make_current)
	var searchlight := SearchlightControl.new()
	searchlight.name = "SearchlightControl"
	_crawler.add_child(searchlight)
	searchlight.setup(_crawler)
	if terrain != null:
		_poles = RoadPoles.new()
		_poles.name = "RoadPoles"
		_world.add_child(_poles)
		_poles.build(region, terrain, _crawler)

	_cargo = CargoManager.new()
	_cargo.name = "Cargo"
	_world.add_child(_cargo)
	_cargo.setup(_crawler)

	_spawner = MultiplayerSpawner.new()
	_spawner.name = "PlayerSpawner"
	_spawner.spawn_function = _spawn_player
	_world.add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(_interior)

	var config: SessionConfig = SESSION_CONFIG
	if _quick_start:
		config = SESSION_CONFIG.duplicate()
		config.briefing_seconds = 0.0
	_session = GameSession.new()
	_session.name = "GameSession"
	_world.add_child(_session)
	_session.setup(config, _crawler, _interior, evac)
	_weather = Weather.new()
	_weather.name = "Weather"
	_world.add_child(_weather)
	var environments: Array[Node] = _world.find_children("*", "WorldEnvironment", true, false)
	_weather.setup(WEATHER_TIMELINE, _session, _crawler, HEAT_CONFIG.default_ambient,
			environments[0] as WorldEnvironment if not environments.is_empty() else null)
	_threats = ThreatDirector.new()
	_threats.name = "Threats"
	_world.add_child(_threats)
	_threats.setup(THREAT_CONFIG, _session, _crawler)
	if _quit_on_result:
		_session.phase_changed.connect(func(phase: GameSession.Phase) -> void:
			if phase == GameSession.Phase.RESULT:
				get_tree().create_timer(1.0).timeout.connect(_report_and_quit))
	_run = RunDirector.new()
	_run.name = "RunDirector"
	_world.add_child(_run)
	_run.setup(region, _session)
	_locations = null
	if _world_kind == WorldKind.REGION:
		_locations = LocationLayer.new()
		_locations.name = "Locations"
		_locations.placeholder_loot = false
		_world.add_child(_locations)
		_locations.setup(region, terrain, _run)
	# After the locations, so their loot spots exist when the cargo spawns.
	_run.plan_changed.connect(_stock_cargo)
	if _run.plan != null:
		_stock_cargo(_run.plan)
	if _bot_restart:
		_session.phase_changed.connect(func(phase: GameSession.Phase) -> void:
			if phase == GameSession.Phase.RESULT and multiplayer.is_server():
				get_tree().create_timer(2.0).timeout.connect(_session.advance))
	var overlay := SessionOverlay.new()
	overlay.name = "SessionOverlay"
	_world.add_child(overlay)
	overlay.setup(_session)


## Host: fresh cargo for a new match: the crawler's own load, and the loot of
## this run's locations (or the test range's fuel cache).
func _stock_cargo(_plan: RunState = null) -> void:
	if not multiplayer.is_server():
		return
	_cargo.clear_all()
	var hull: Vector3 = CRAWLER_CONFIG.hull_size
	var floor_y: float = CrawlerLayout.floor_top(hull)
	# A loose scrap crate (it slides when you brake) and a contract crate tied down.
	var slot0: Vector3 = CrawlerLayout.cargo_slot_box(hull, 0).get_center()
	var loose := Vector3(slot0.x - 0.2, floor_y + 0.25, slot0.z)
	_cargo.spawn(&"scrap_crate", Transform3D(Basis.IDENTITY, _crawler.local_to_interior(loose)), true)
	_cargo.spawn_secured(&"seismograph_crate", 1)
	if _locations != null:
		var spawned: int = 0
		for slot_id: StringName in _locations.manifest:
			for entry: Dictionary in _locations.manifest[slot_id]:
				var cargo_id: StringName = entry["cargo"]
				var data: CargoData = ContentLibrary.cargo(cargo_id)
				if data == null:
					continue
				var xf: Transform3D = _locations.spot_transform(slot_id, entry)
				xf.origin.y += data.size.y * 0.5 + 0.05
				if _cargo.spawn(cargo_id, xf) != null:
					spawned += 1
		print("[cargo] spawned %d loot items" % spawned)
	elif _world_kind == WorldKind.TEST_RANGE:
		for offset: Vector3 in TestRange.FUEL_CACHE:
			var at: Vector3 = _crawler.global_transform * offset
			at.y = 0.3
			_cargo.spawn(&"fuel_can_20l", Transform3D(Basis.IDENTITY, at))


## Host: give the new peer the first free spawn slot (join order; a slot
## freed by a player who left is reused) and spawn them on every peer.
func _spawn_crew_member(peer_id: int) -> void:
	var slot: int = 0
	while _spawn_slots.values().has(slot):
		slot += 1
	_spawn_slots[peer_id] = slot
	_spawner.spawn({"peer": peer_id, "slot": slot})


func _spawn_player(data: Variant) -> Node:
	var info: Dictionary = data
	var peer_id: int = info["peer"]
	var player := Player.new()
	# Each slot is its own place on the living-module floor, so players never overlap.
	player.setup(peer_id, _crawler, CrawlerLayout.spawn_point(CRAWLER_CONFIG.hull_size, int(info["slot"])))
	var local: bool = peer_id == multiplayer.get_unique_id()
	if _bot_ram and local:
		player.autopilot = Vector2(1.0, 0.0)
		get_tree().create_timer(1.0).timeout.connect(func() -> void: _crawler.request_driver_seat.rpc_id(1))
	if _bot_repair and local:
		var repair := RepairBot.new()
		repair.name = "RepairBot"
		repair.player = player
		add_child(repair)
	if _bot_poles and local:
		var pole_bot := PoleBot.new()
		pole_bot.name = "PoleBot"
		pole_bot.player = player
		add_child(pole_bot)
	if _bot_scrape and local:
		var scrape := ScrapeBot.new()
		scrape.name = "ScrapeBot"
		scrape.player = player
		add_child(scrape)
	if (_bot_drive or _bot_brake or _bot_crawl or _bot_evac) and local:
		player.autopilot = Vector2(1.0, 0.35)
		if _bot_crawl:
			player.autopilot = Vector2(1.0, 0.0)
			var pulse := Timer.new()
			pulse.wait_time = 0.1
			pulse.autostart = true
			var clock: Array[float] = [0.0]
			pulse.timeout.connect(func() -> void:
				clock[0] = fmod(clock[0] + 0.1, CRAWL_PERIOD)
				player.autopilot = Vector2(1.0, 0.0) if clock[0] < CRAWL_PUSH else Vector2(0.0, 0.0))
			player.add_child(pulse)
		elif _bot_evac:
			player.autopilot = Vector2(1.0, 0.0)
			get_tree().create_timer(3.0).timeout.connect(func() -> void: _crawler.request_horn.rpc_id(1))
		elif _bot_brake:
			player.autopilot = Vector2(1.0, 0.0)
			_schedule(player, 7.0, Vector2(-1.0, 0.0))  # hard brake: full reverse
			_schedule(player, 8.5, Vector2(1.0, 0.6))  # then a tight turn
		get_tree().create_timer(1.0).timeout.connect(func() -> void: _crawler.request_driver_seat.rpc_id(1))
	if _bot_exit and local:
		get_tree().create_timer(1.0).timeout.connect(player.request_hatch)
	if _bot_breaker and local:
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			_crawler.systems.request_cycle_line.rpc_id(1, GENERATOR_CONFIG.lines.find(DataTypes.PowerLine.CABIN_HEATING)))
	if _bot_rescue and local:
		var rescue := RescueBot.new()
		rescue.name = "RescueBot"
		rescue.player = player
		add_child(rescue)
	if (_bot_navigator or _bot_flare) and local:
		var threat_bot := ThreatBot.new()
		threat_bot.name = "ThreatBot"
		threat_bot.player = player
		threat_bot.mode = ThreatBot.Mode.NAVIGATOR if _bot_navigator else ThreatBot.Mode.FLARE
		add_child(threat_bot)
	if _bot_carry > 0 and local:
		_carry_bot = CarryBot.new()
		_carry_bot.name = "CarryBot"
		_carry_bot.player = player
		_carry_bot.target = _bot_carry
		add_child(_carry_bot)
	if _bot_sorties > 0 and local:
		_sortie_bot = SortieBot.new()
		_sortie_bot.name = "SortieBot"
		_sortie_bot.player = player
		_sortie_bot.target = _bot_sorties
		add_child(_sortie_bot)
	return player


func _schedule(player: Player, at: float, drive: Vector2) -> void:
	get_tree().create_timer(at).timeout.connect(func() -> void: player.autopilot = drive)


func _on_peer_disconnected(peer_id: int) -> void:
	_spawn_slots.erase(peer_id)
	var player := _interior.get_node_or_null(str(peer_id))
	if player != null:
		player.queue_free()


# --- Test harness -----------------------------------------------------------

func _handle_cmdline() -> void:
	var quit_after: float = 0.0
	var action: Callable = Callable()
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--host":
			action = _host
		elif arg.begins_with("--join="):
			var address: String = arg.get_slice("=", 1)
			action = func() -> void: _join(address)
		elif arg == "--bot-drive":
			_bot_drive = true
		elif arg == "--bot-brake":
			_bot_brake = true
		elif arg.begins_with("--sim-jitter="):
			SnapshotBuffer.sim_jitter = arg.get_slice("=", 1).to_float() / 1000.0
		elif arg.begins_with("--sim-loss="):
			SnapshotBuffer.sim_loss = arg.get_slice("=", 1).to_float() / 100.0
		elif arg == "--net-naive":
			Crawler.naive_smoothing = true
		elif arg == "--bot-exit":
			_bot_exit = true
		elif arg == "--bot-crawl":
			_bot_crawl = true
		elif arg == "--bot-evac":
			_bot_evac = true
		elif arg == "--bot-restart":
			_bot_restart = true
		elif arg.begins_with("--bot-sortie="):
			_bot_sorties = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seed="):
			RunDirector.forced_seed = arg.get_slice("=", 1).to_int()
		elif arg == "--bot-rescue":
			_bot_rescue = true
		elif arg.begins_with("--view="):
			for part: String in arg.get_slice("=", 1).split(","):
				_view.append(part.to_float())
		elif arg == "--chase-cam":
			_chase_cam = true
		elif arg.begins_with("--bot-carry="):
			_bot_carry = arg.get_slice("=", 1).to_int()
		elif arg == "--no-threats":
			ThreatDirector.disabled = true
		elif arg == "--bot-ram":
			_bot_ram = true
			TestRange.ram_wall = true
		elif arg == "--bot-repair":
			_bot_repair = true
			TestRange.ram_wall = true
		elif arg == "--frost-now":
			VehicleSystems.start_frost = 1.0
		elif arg.begins_with("--road-start="):
			_road_start = arg.get_slice("=", 1).to_float()
		elif arg == "--bot-poles":
			_bot_poles = true
		elif arg == "--bot-scrape":
			_bot_scrape = true
		elif arg == "--threat-now":
			ThreatDirector.test_rush = true
		elif arg == "--bot-navigator":
			_bot_navigator = true
		elif arg == "--bot-flare":
			_bot_flare = true
		elif arg.begins_with("--weather-at="):
			GameSession.clock_offset = arg.get_slice("=", 1).to_float()
		elif arg == "--region":
			_world_kind = WorldKind.REGION
		elif arg == "--test-range":
			_world_kind = WorldKind.TEST_RANGE
		elif arg == "--quick-start":
			_quick_start = true
		elif arg == "--bot-breaker":
			_bot_breaker = true
		elif arg == "--quit-on-result":
			_quit_on_result = true
		elif arg.begins_with("--time-scale="):
			var scale: int = maxi(arg.get_slice("=", 1).to_int(), 1)
			# Keep the physics step at 1/60 s so the simulation behaves the same.
			Engine.time_scale = float(scale)
			Engine.physics_ticks_per_second = 60 * scale
			Engine.max_physics_steps_per_frame = 8 * scale
		elif arg == "--trace":
			var timer := Timer.new()
			timer.wait_time = 1.0
			timer.autostart = true
			timer.timeout.connect(_trace)
			add_child(timer)
		elif arg.begins_with("--screenshot="):
			# --screenshot=SECONDS:PATH saves what the local player sees.
			var spec: String = arg.get_slice("=", 1)
			var path: String = spec.get_slice(":", 1)
			get_tree().create_timer(spec.get_slice(":", 0).to_float()).timeout.connect(func() -> void:
				get_viewport().get_texture().get_image().save_png(path)
				print("[shot] %s" % path))
		elif arg.begins_with("--quit-after="):
			quit_after = arg.get_slice("=", 1).to_float()
	if action.is_valid():
		action.call()
	if quit_after > 0.0:
		get_tree().create_timer(quit_after).timeout.connect(_report_and_quit)


## On clients: how much the rendered crawler's acceleration jumps tick to tick.
## A heavy crawler's real motion is smooth, so large values mean visible jitter.
func _process(_delta: float) -> void:
	if _crawler == null or _measure_after > 0.0:
		return
	_perf_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_perf_physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)


func _physics_process(delta: float) -> void:
	if _crawler == null or not Net.is_online():
		return
	_measure_after -= delta
	if _measure_after > 0.0:
		return
	_render_history.append(_crawler.global_position)
	if _render_history.size() > 4:
		_render_history.remove_at(0)
	if _render_history.size() < 4:
		return
	var p: PackedVector3Array = _render_history
	# Third difference = jerk (m/s^3). Snapshot stepping shows up as big spikes.
	var jerk: float = (p[3] - 3.0 * p[2] + 3.0 * p[1] - p[0]).length() / (delta * delta * delta)
	_smooth_sum_sq += jerk * jerk
	_smooth_max = maxf(_smooth_max, jerk)
	_smooth_samples += 1


func _trace() -> void:
	if _crawler == null:
		return
	print("[trace] pos=%s speed=%.1f km/h grounded=%s throttle=%.2f steer=%.2f" % [
		_crawler.global_position.snapped(Vector3.ONE * 0.01), _crawler.speed_kmh(),
		_crawler.is_grounded(), _crawler.throttle, _crawler.steer,
	])


func _report_and_quit() -> void:
	if _crawler != null:
		var players: PackedStringArray = []
		for child: Node in _interior.get_children():
			if child is Player:
				var p := child as Player
				var state: String = ""
				if p.is_driving():
					state = " (driver)"
				elif p.outside:
					state = " (outside, warmth %d%%)" % roundi(p.warmth)
				players.append("%s@%s%s" % [p.name, p.position.snapped(Vector3.ONE * 0.01), state])
		var local: Player = _interior.get_node_or_null(str(multiplayer.get_unique_id())) as Player
		if local != null:
			print("[inertia] peer=%d max_stagger=%.2f m/s stagger_distance=%.2f m" % [
				multiplayer.get_unique_id(), local.stat_max_stagger, local.stat_stagger_distance])
		if _smooth_samples > 0:
			var b: SnapshotBuffer = _crawler.net_buffer
			print("[smooth] jerk_rms=%.1f jerk_max=%.1f m/s^3 received=%d late=%d extrapolated=%d starved=%d delay=%.0f ms clock_snaps=%d clock_err_max=%.0f ms" % [
				sqrt(_smooth_sum_sq / float(_smooth_samples)), _smooth_max,
				b.stat_received, b.stat_dropped_late, b.stat_extrapolated_frames, b.stat_starved_frames,
				b.render_delay * 1000.0, b.stat_clock_snaps, b.stat_max_clock_error * 1000.0])
		if _world_kind != WorldKind.TEST_RANGE:
			print("[region] peer=%d progress=%.0f m" % [multiplayer.get_unique_id(), _region_start.z - _crawler.global_position.z])
		if _run != null and _run.plan != null:
			print("[run] peer=%d plans=%d %s" % [multiplayer.get_unique_id(), _run.plans_built, _run.plan.describe()])
		print("[session] peer=%d phase=%s time=%.1f victory=%s matches=%d match_time=%.0f reason=%s" % [
			multiplayer.get_unique_id(), GameSession.Phase.keys()[_session.phase], _session.phase_time,
			_session.victory, _session.matches_started, _session.match_time, _session.result_reason])
		if _sortie_bot != null:
			print("[sortie] peer=%d done=%d target=%d stuck=%d refusals=%d falls=%d" % [
				multiplayer.get_unique_id(), _sortie_bot.done, _sortie_bot.target, _sortie_bot.stuck,
				_sortie_bot.refusals, _sortie_bot.player.stat_falls])
		var sys: VehicleSystems = _crawler.systems
		print("[systems] peer=%d fuel=%.1f cabin=%.1f engine=%s stove=%s levels=%s fuse_trips=%d fuel_out_at=%.0f" % [
			multiplayer.get_unique_id(), sys.fuel, sys.cabin_temperature, sys.engine_on, sys.stove_lit,
			sys.levels, sys.fuse_trips, sys.stat_fuel_out_at])
		var loose_slide: float = 0.0
		var knocks: int = 0
		for item: CargoItem in _cargo.items():
			loose_slide = maxf(loose_slide, item.stat_slide)
			knocks += item.stat_knocks
		var fallen: int = _cargo.items().filter(func(i: CargoItem) -> bool: return not i.inside and i.global_position.y < -20.0).size()
		print("[cargo] peer=%d items=%d fallen=%d held=%d secured=%d poured=%.0f loose_slide_max=%.2f knocks=%d" % [
			multiplayer.get_unique_id(), _cargo.items().size(), fallen,
			_cargo.items().filter(func(i: CargoItem) -> bool: return i.is_carried()).size(),
			_cargo.items().filter(func(i: CargoItem) -> bool: return i.is_secured()).size(),
			_cargo.stat_poured_litres, loose_slide, knocks])
		if not _perf_process_ms.is_empty():
			var sorted_process: PackedFloat32Array = _perf_process_ms.duplicate()
			sorted_process.sort()
			var sorted_physics: PackedFloat32Array = _perf_physics_ms.duplicate()
			sorted_physics.sort()
			print("[perf] peer=%d frames=%d process_ms_p50=%.2f process_ms_p99=%.2f physics_ms_p50=%.2f physics_ms_p99=%.2f players=%d" % [
				multiplayer.get_unique_id(), sorted_process.size(),
				sorted_process[sorted_process.size() / 2], sorted_process[int(sorted_process.size() * 0.99)],
				sorted_physics[sorted_physics.size() / 2], sorted_physics[int(sorted_physics.size() * 0.99)],
				_session.players().size()])
		print("[hull] peer=%d integrity=%.0f impacts=%d repairs=%d drive=%.2f" % [
			multiplayer.get_unique_id(), sys.hull_integrity, sys.hull_impacts, sys.stat_repairs,
			sys.hull_damage.drive_factor() if sys.hull_damage != null else 1.0])
		print("[windshield] peer=%d frost=%.2f scraped_s=%.1f" % [
			multiplayer.get_unique_id(), sys.windshield_frost,
			sys.windshield.scraped_seconds if sys.windshield != null else 0.0])
		var w: WeatherState = _weather.current()
		print("[weather] peer=%d stage=%s visibility=%.0f min_visibility=%.0f outside=%.1f wind=%.2f whiteout=%.2f" % [
			multiplayer.get_unique_id(), w.stage.id, w.visibility, _weather.stat_min_visibility,
			w.outside_temperature, w.wind, w.whiteout])
		if _poles != null:
			print("[poles] peer=%d count=%d lit=%d beam=%s" % [multiplayer.get_unique_id(), _poles.points.size(),
				_poles.lit_count(), _crawler.searchlight.is_on()])
		var beam: SearchlightControl = _crawler.searchlight
		print("[threat] peer=%d alive=%d seen_max=%d spawned=%d banished=%d hull_drained=%.2f crew_drained=%.1f flares_lit=%d fled_from_flare=%d navigator=%d aim=%s" % [
			multiplayer.get_unique_id(), _threats.eaters().size(), _threats.stat_seen_max, _threats.stat_spawned,
			_threats.stat_banished, _threats.stat_hull_drained, _threats.stat_crew_drained, _threats.stat_flares_lit,
			_threats.stat_fled_from_flare, beam.navigator_peer_id, beam.aim.snapped(Vector2.ONE * 0.01)])
		if multiplayer.is_server():
			var approved: PackedStringArray = []
			for p: Player in _session.players():
				approved.append("%s:%d" % [p.name, p.stat_hatch_approved])
			print("[hatch] approved=[%s] horns=%d" % [", ".join(approved), _crawler.stat_horns])
		if _crawler.visuals != null:
			print("[visuals] peer=%d %s" % [multiplayer.get_unique_id(), _crawler.visuals.summary()])
		print("[report] peer=%d crawler_pos=%s speed=%.1f km/h grounded=%s up=%s driver=%d players=[%s]" % [
			multiplayer.get_unique_id(),
			_crawler.global_position.snapped(Vector3.ONE * 0.01),
			_crawler.speed_kmh(),
			_crawler.is_grounded(),
			_crawler.global_basis.y.snapped(Vector3.ONE * 0.01),
			_crawler.driver_peer_id,
			", ".join(players),
		])
	Net.leave()
	get_tree().quit()
