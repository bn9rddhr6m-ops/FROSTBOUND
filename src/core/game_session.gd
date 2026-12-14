class_name GameSession
extends Node
## One match: briefing -> playing -> result, then a new match without
## restarting the game. The host owns the phase; clients follow through a
## MultiplayerSynchronizer.
##
## The session only reads the world (crawler, players) and pushes a few
## switches (Crawler.controls_locked, player resets). Win and loss rules
## live here, so later systems (fuel, heat, threats) just report into it.

signal phase_changed(phase: Phase)

enum Phase { BRIEFING, PLAYING, RESULT }

const SYNC_INTERVAL: float = 0.1

var config: SessionConfig
var crawler: Crawler
## Parent of all Player nodes.
var players_root: Node
var evac_position: Vector3
var crawler_spawn: Transform3D

## Replicated from the host.
var phase: Phase = Phase.BRIEFING:
	set = _set_phase
## Seconds since the current phase began.
var phase_time: float = 0.0
var victory: bool = false
var result_reason: String = ""
## Length of the last finished match, s.
var match_time: float = 0.0
var matches_started: int = 0
## The result screen's numbers, written by the host when the match ends.
var result_details: String = ""
## Tests and look checks: the night starts this many seconds in (--weather-at).
static var clock_offset: float = 0.0

var _frozen_time: float = 0.0
## Host: this match's tallies for the result screen.
var _distance: float = 0.0
var _last_crawler_position: Vector3 = Vector3.INF
var _hatch_passes: int = 0
var _poured_at_start: float = 0.0
var _ever_frozen: Dictionary[String, bool] = {}


func setup(p_config: SessionConfig, p_crawler: Crawler, p_players_root: Node, p_evac: Vector3) -> void:
	config = p_config
	crawler = p_crawler
	players_root = p_players_root
	evac_position = p_evac
	crawler_spawn = crawler.global_transform
	crawler.hatch_used.connect(_on_hatch_used)
	_build_synchronizer()
	if multiplayer.is_server():
		_enter(Phase.BRIEFING)


## Seconds into the current match on every peer: 0 in the briefing, frozen
## at the final time on the result screen. Weather and threats run on it.
func clock() -> float:
	match phase:
		Phase.PLAYING:
			return phase_time + clock_offset
		Phase.RESULT:
			return match_time + clock_offset
	return clock_offset


func players() -> Array[Player]:
	var result: Array[Player] = []
	for child: Node in players_root.get_children():
		if child is Player:
			result.append(child as Player)
	return result


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"session_advance"):
		request_advance.rpc_id(1)


## Host decides: skip the briefing, or start a new match from the result screen.
@rpc("any_peer", "call_local", "reliable")
func request_advance() -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != 1:
		return
	advance()


## Host only.
func advance() -> void:
	match phase:
		Phase.BRIEFING:
			_enter(Phase.PLAYING)
		Phase.RESULT:
			new_match()


## Host only: end the match now.
func finish(p_victory: bool, reason: String) -> void:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return
	victory = p_victory
	result_reason = reason
	match_time = phase_time
	result_details = _describe_match()
	print("[result] %s" % result_details.replace("\n", " | "))
	_enter(Phase.RESULT)


## Host: the lines under the result headline.
func _describe_match() -> String:
	var lines: PackedStringArray = []
	lines.append("Пройдено: %s" % ("%.1f км" % (_distance / 1000.0) if _distance >= 1000.0 else "%d м" % roundi(_distance)))
	if crawler.systems != null:
		lines.append("Пального в баку: %d л" % roundi(crawler.systems.fuel))
	if crawler.cargo != null:
		var poured: float = crawler.cargo.stat_poured_litres - _poured_at_start
		if poured > 0.0:
			lines.append("Залито з каністр: %d л" % roundi(poured))
	lines.append("Вилазок: %d" % (_hatch_passes / 2))
	var frozen: PackedStringArray = []
	for name: String in _ever_frozen:
		frozen.append(name)
	lines.append("Замерзали: %s" % (", ".join(frozen) if not frozen.is_empty() else "ніхто"))
	return "\n".join(lines)


## A short label for a crew member on the result screen.
static func crew_label(player: Player) -> String:
	return "гравець %s" % ("хоста" if player.get_multiplayer_authority() == 1 else player.name.right(4))


## Host only: reset the crawler and crew, back to the briefing.
func new_match() -> void:
	if not multiplayer.is_server():
		return
	crawler.reset_to(crawler_spawn)
	if crawler.systems != null:
		crawler.systems.reset()
	if crawler.searchlight != null:
		crawler.searchlight.reset()
	_reset_players.rpc()
	_enter(Phase.BRIEFING)


@rpc("authority", "call_local", "reliable")
func _reset_players() -> void:
	for player: Player in players():
		player.reset_for_new_match()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	phase_time += delta
	match phase:
		Phase.BRIEFING:
			if phase_time >= config.briefing_seconds:
				_enter(Phase.PLAYING)
		Phase.PLAYING:
			_tally()
			_check_rules(delta)


func _tally() -> void:
	var at: Vector3 = crawler.global_position
	if _last_crawler_position != Vector3.INF:
		_distance += Vector2(at.x - _last_crawler_position.x, at.z - _last_crawler_position.z).length()
	_last_crawler_position = at
	for player: Player in players():
		if player.is_frozen():
			_ever_frozen[crew_label(player)] = true


func _on_hatch_used() -> void:
	if multiplayer.is_server() and phase == Phase.PLAYING:
		_hatch_passes += 1


func _check_rules(delta: float) -> void:
	var flat := crawler.global_position - evac_position
	flat.y = 0.0
	if flat.length() <= config.evac_radius:
		finish(true, "«Мамонт» дістався маяка евакуації")
		return
	var crew: Array[Player] = players()
	var all_frozen: bool = not crew.is_empty()
	for player: Player in crew:
		if not player.is_frozen():
			all_frozen = false
			break
	_frozen_time = _frozen_time + delta if all_frozen else 0.0
	if _frozen_time >= config.freeze_defeat_seconds:
		finish(false, "Екіпаж замерз")


func _enter(new_phase: Phase) -> void:
	phase_time = 0.0
	_frozen_time = 0.0
	if new_phase == Phase.BRIEFING:
		victory = false
		result_reason = ""
	elif new_phase == Phase.PLAYING:
		matches_started += 1
		result_details = ""
		_distance = 0.0
		_last_crawler_position = Vector3.INF
		_hatch_passes = 0
		_ever_frozen.clear()
		_poured_at_start = crawler.cargo.stat_poured_litres if crawler.cargo != null else 0.0
	phase = new_phase


func _set_phase(value: Phase) -> void:
	var changed: bool = value != phase
	phase = value
	if crawler != null and multiplayer.is_server():
		crawler.controls_locked = phase != Phase.PLAYING
	if changed:
		print("[session] phase=%s" % Phase.keys()[phase])
		phase_changed.emit(phase)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	for property: String in [".:phase", ".:phase_time", ".:victory", ".:result_reason", ".:match_time", ".:matches_started", ".:result_details"]:
		var path := NodePath(property)
		replication.add_property(path)
		replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = SYNC_INTERVAL
	add_child(sync)
