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

const INTERIOR_ORIGIN: Vector3 = Vector3(0.0, -500.0, 0.0)
const CRAWLER_SPAWN: Vector3 = Vector3(0.0, 2.5, 0.0)
const CRAWLER_CONFIG: CrawlerConfig = preload("res://resources/crawlers/kv4_mammoth.tres")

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
	title.text = "FROSTBOUND\nКрижаний Конвой"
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
	_spawner.spawn(multiplayer.get_unique_id())
	multiplayer.peer_connected.connect(func(id: int) -> void: _spawner.spawn(id))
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
	TestRange.build(_world)

	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.position = INTERIOR_ORIGIN
	_world.add_child(_interior)

	_crawler = Crawler.new()
	_crawler.name = "Crawler"
	_crawler.position = CRAWLER_SPAWN
	_world.add_child(_crawler)
	_crawler.build(CRAWLER_CONFIG, _interior)

	_spawner = MultiplayerSpawner.new()
	_spawner.name = "PlayerSpawner"
	_spawner.spawn_function = _spawn_player
	_world.add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(_interior)


func _spawn_player(data: Variant) -> Node:
	var peer_id: int = data
	var player := Player.new()
	# Spread spawn points across the cabin floor so players don't overlap.
	var slot: float = float(peer_id % 4) - 1.5
	var floor_y: float = CrawlerLayout.floor_top(CRAWLER_CONFIG.hull_size)
	player.setup(peer_id, _crawler, Vector3(slot * 0.9, floor_y + 0.05, 1.5))
	if (_bot_drive or _bot_brake) and peer_id == multiplayer.get_unique_id():
		player.autopilot = Vector2(1.0, 0.35)
		if _bot_brake:
			player.autopilot = Vector2(1.0, 0.0)
			_schedule(player, 7.0, Vector2(-1.0, 0.0))  # hard brake: full reverse
			_schedule(player, 8.5, Vector2(1.0, 0.6))  # then a tight turn
		get_tree().create_timer(1.0).timeout.connect(func() -> void: _crawler.request_driver_seat.rpc_id(1))
	if _bot_exit and peer_id == multiplayer.get_unique_id():
		get_tree().create_timer(1.0).timeout.connect(player.go_outside)
	return player


func _schedule(player: Player, at: float, drive: Vector2) -> void:
	get_tree().create_timer(at).timeout.connect(func() -> void: player.autopilot = drive)


func _on_peer_disconnected(peer_id: int) -> void:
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
		elif arg == "--trace":
			var timer := Timer.new()
			timer.wait_time = 1.0
			timer.autostart = true
			timer.timeout.connect(_trace)
			add_child(timer)
		elif arg.begins_with("--quit-after="):
			quit_after = arg.get_slice("=", 1).to_float()
	if action.is_valid():
		action.call()
	if quit_after > 0.0:
		get_tree().create_timer(quit_after).timeout.connect(_report_and_quit)


## On clients: how much the rendered crawler's acceleration jumps tick to tick.
## A heavy crawler's real motion is smooth, so large values mean visible jitter.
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
