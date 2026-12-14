class_name ThreatDirector
extends Node3D
## Sends Світлоїди against the crew and doses the pressure by match time and
## weather (ROADMAP M5). The host spawns, steers and removes eaters and flares;
## a MultiplayerSpawner mirrors them on clients. Every peer draws the warnings:
## frost on the glass, flickering cabin lights.
##
## Rules: eaters rise in the dark (never inside the beam), creep toward the
## nearest warmth (a player outside, or the hull), and feed on it. Direct
## searchlight or a burning flare drives them off; enough light dissolves them.

const KIND_EATER: int = 0
const KIND_FLARE: int = 1

static var instance: ThreatDirector
## Tests: --threat-now sends one eater from behind at once.
static var test_rush: bool = false
## Tests of other systems: --no-threats keeps the night empty.
static var disabled: bool = false

var config: ThreatConfig
var session: GameSession
var crawler: Crawler

## Host stats for the test report.
var stat_spawned: int = 0
var stat_banished: int = 0
var stat_hull_drained: float = 0.0
var stat_crew_drained: float = 0.0
var stat_flares_lit: int = 0
var stat_fled_from_flare: int = 0
## Any peer: most eaters it has seen at once.
var stat_seen_max: int = 0

var _spawner: MultiplayerSpawner
var _next_id: int = 1
var _spawn_cooldown: float = 0.0
var _rng := RandomNumberGenerator.new()
## Host: drain rates this tick. Peer id -> warmth/s; the hull in °C/s.
var _player_drain: Dictionary[int, float] = {}
var _hull_drain: float = 0.0
var _frost: FrostOverlay
var _cabin_light: OmniLight3D
var _cabin_light_energy: float = 0.0


func setup(p_config: ThreatConfig, p_session: GameSession, p_crawler: Crawler) -> void:
	config = p_config
	session = p_session
	crawler = p_crawler
	instance = self
	_rng.seed = 9001
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	_spawner.spawn_function = _spawn_node
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(self)
	_frost = FrostOverlay.new()
	_frost.name = "Frost"
	add_child(_frost)
	_cabin_light = crawler.get_node_or_null("Visuals/CabinLight") as OmniLight3D
	if _cabin_light != null:
		_cabin_light_energy = _cabin_light.light_energy
	session.phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Are Світлоїди in this game at all? Off by default; --threat-now forces them on.
func is_active() -> bool:
	return test_rush or (config.enabled and not disabled)


## Most eaters allowed to hunt at once at this match time.
static func budget(p_config: ThreatConfig, clock: float, storm: bool) -> int:
	var allowed: int = 0
	for i: int in p_config.pressure_times.size():
		if clock >= p_config.pressure_times[i]:
			allowed = p_config.max_alive[i]
	if storm and allowed > 0:
		allowed += p_config.storm_bonus
	return allowed


func eaters() -> Array[LightEater]:
	var result: Array[LightEater] = []
	for child: Node in get_children():
		if child is LightEater and not (child as LightEater).is_gone():
			result.append(child as LightEater)
	return result


func flares() -> Array[Flare]:
	var result: Array[Flare] = []
	for child: Node in get_children():
		if child is Flare:
			result.append(child as Flare)
	return result


## Host: warmth per second eaters take from this player now.
func player_drain(peer_id: int) -> float:
	return _player_drain.get(peer_id, 0.0)


## Host: °C per second eaters take from the cabin now.
func hull_drain() -> float:
	return _hull_drain


## Ground under a point (world layer), or `fallback` if nothing is there.
func ground_height(at: Vector3, fallback: float) -> float:
	var from := Vector3(at.x, at.y + 50.0, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 150.0, Crawler.WORLD_LAYER)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else fallback


# --- Flares -----------------------------------------------------------------

## A player outside lights a flare at their feet.
@rpc("any_peer", "call_local", "reliable")
func request_flare() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var player := crawler.interior_space.get_node_or_null(str(sender)) as Player
	if player == null or not player.outside or player.flares <= 0 or session.phase != GameSession.Phase.PLAYING:
		return
	player.flares -= 1
	var at: Vector3 = player.global_position + player.global_basis * Vector3(0.0, 0.0, -0.8)
	at.y = ground_height(at, player.global_position.y)
	_spawner.spawn({"kind": KIND_FLARE, "id": _take_id(), "at": at, "seconds": config.flare_seconds})
	stat_flares_lit += 1


# --- Host simulation ----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_player_drain.clear()
	_hull_drain = 0.0
	for flare: Flare in flares():
		flare.burn_left -= delta
		if flare.burn_left <= 0.0:
			flare.queue_free()
	if session.phase != GameSession.Phase.PLAYING or not is_active():
		return
	_maybe_spawn(delta)
	var crew_outside: Array[Player] = []
	for player: Player in session.players():
		if player.outside:
			crew_outside.append(player)
	for eater: LightEater in eaters():
		_steer(eater, delta, crew_outside)
	for peer: int in _player_drain:
		stat_crew_drained += _player_drain[peer] * delta
	stat_hull_drained += _hull_drain * delta


func _steer(eater: LightEater, delta: float, crew_outside: Array[Player]) -> void:
	var at: Vector3 = eater.position
	# Nearest warmth: the hull, or a player outside (who smells warmer).
	var hull_point: Vector3 = _closest_hull_point(at)
	var target: Vector3 = hull_point
	var reach: float = config.hull_reach
	var target_peer: int = 0
	var best: float = _flat_distance(at, hull_point)
	for player: Player in crew_outside:
		var d: float = _flat_distance(at, player.global_position) - config.player_bait
		if d < best:
			best = d
			target = player.global_position
			reach = config.player_reach
			target_peer = player.get_multiplayer_authority()
	if best > config.give_up_distance:
		eater.queue_free()
		return
	var centre: Vector3 = at + Vector3.UP * LightEater.HEIGHT * 0.5
	var lit: bool = crawler.searchlight != null and crawler.searchlight.lights(centre)
	var scared: bool = false
	var scare_from: Vector3 = crawler.searchlight.beam_origin() if crawler.searchlight != null else crawler.global_position
	if not lit:
		for flare: Flare in flares():
			if _flat_distance(at, flare.position) < config.flare_radius:
				scared = true
				scare_from = flare.position
				if eater.brain.state != LightEaterBrain.State.FLEE:
					stat_fled_from_flare += 1
				break
	eater.think(delta, target, reach, target_peer, lit, scared, scare_from)
	if eater.is_gone():
		stat_banished += 1
		print("[threat] an eater dissolved in the searchlight")
		get_tree().create_timer(1.5).timeout.connect(eater.queue_free)
		return
	if eater.feeding_on > 0:
		_player_drain[eater.feeding_on] = player_drain(eater.feeding_on) + config.player_drain
	elif eater.feeding_on == 0:
		_hull_drain += config.hull_drain


func _maybe_spawn(delta: float) -> void:
	_spawn_cooldown -= delta
	if _spawn_cooldown > 0.0:
		return
	var storm: bool = Weather.instance != null and Weather.instance.current().is_storm
	var allowed: int = budget(config, session.clock(), storm)
	if test_rush:
		allowed = maxi(allowed, 1)
	if eaters().size() >= allowed:
		return
	var at: Vector3 = _dark_spawn_point()
	if at == Vector3.INF:
		_spawn_cooldown = 1.0
		return
	_spawn_cooldown = config.spawn_interval
	_spawner.spawn({"kind": KIND_EATER, "id": _take_id(), "at": at})
	stat_spawned += 1
	print("[threat] an eater rises %.0f m from the crawler" % _flat_distance(at, crawler.global_position))


## A spot in the dark around the crawler, outside the beam and away from flares.
func _dark_spawn_point() -> Vector3:
	for attempt: int in 12:
		var angle: float = _rng.randf_range(0.0, TAU)
		var distance: float = _rng.randf_range(config.spawn_distance.x, config.spawn_distance.y)
		if test_rush:
			# Straight from behind (the crawler faces -Z), close: a quick, repeatable test.
			angle = crawler.global_rotation.y + _rng.randf_range(-0.3, 0.3)
			distance = 28.0
		var offset := Vector3(sin(angle), 0.0, cos(angle)) * distance
		var at: Vector3 = crawler.global_position + offset
		at.y = ground_height(at, crawler.global_position.y - 1.5) + LightEater.HOVER
		var centre: Vector3 = at + Vector3.UP * LightEater.HEIGHT * 0.5
		if crawler.searchlight != null and crawler.searchlight.lights(centre):
			continue
		var near_flare: bool = false
		for flare: Flare in flares():
			if _flat_distance(at, flare.position) < config.flare_radius * 2.0:
				near_flare = true
		if not near_flare:
			return at
	return Vector3.INF


func _closest_hull_point(at: Vector3) -> Vector3:
	var local: Vector3 = crawler.global_transform.affine_inverse() * at
	var half: Vector3 = crawler.config.hull_size * 0.5
	local = local.clamp(-half, half)
	return crawler.global_transform * local


func _on_phase_changed(phase: GameSession.Phase) -> void:
	if not multiplayer.is_server():
		return
	_spawn_cooldown = 1.0 if test_rush else 0.0
	if phase != GameSession.Phase.PLAYING:
		for child: Node in get_children():
			if child is LightEater or child is Flare:
				child.queue_free()
	if phase == GameSession.Phase.PLAYING:
		for player: Player in session.players():
			player.flares = config.flares_per_player if is_active() else 0


func _take_id() -> int:
	_next_id += 1
	return _next_id


func _spawn_node(data: Variant) -> Node:
	var d: Dictionary = data
	if int(d["kind"]) == KIND_FLARE:
		var flare := Flare.new()
		flare.setup(int(d["id"]), d["at"], float(d["seconds"]))
		return flare
	var eater := LightEater.new()
	eater.setup(self, int(d["id"]), d["at"])
	return eater


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Warnings (every peer) ---------------------------------------------------

func _process(delta: float) -> void:
	var list: Array[LightEater] = eaters()
	stat_seen_max = maxi(stat_seen_max, list.size())
	# How close the nearest eater is to where *I* am: me outside, or the crawler.
	var me := crawler.interior_space.get_node_or_null(str(multiplayer.get_unique_id())) as Player
	var here: Vector3 = crawler.global_position
	var radius: float = crawler.config.hull_size.z * 0.5
	if me != null and me.outside:
		here = me.global_position
		radius = 0.0
	var dread: float = 0.0
	var near_crawler: float = 0.0
	for eater: LightEater in list:
		var d: float = maxf(_flat_distance(eater.position, here) - radius, 0.0)
		dread = maxf(dread, 1.0 - d / config.warning_distance)
		var dc: float = maxf(_flat_distance(eater.position, crawler.global_position) - crawler.config.hull_size.z * 0.5, 0.0)
		near_crawler = maxf(near_crawler, 1.0 - dc / config.warning_distance)
	_frost.set_target(clampf(dread, 0.0, 1.0))
	# They eat light: the cabin lamp stutters when one is close to the hull.
	if _cabin_light != null:
		var flicker: float = 1.0
		if near_crawler > 0.0:
			var noise: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.031) * sin(Time.get_ticks_msec() * 0.017)
			flicker = lerpf(1.0, noise * 0.6 + 0.1, near_crawler)
		_cabin_light.light_energy = _cabin_light_energy * flicker
