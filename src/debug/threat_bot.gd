class_name ThreatBot
extends Node
## Test bot for the Світлоїди (M5).
##   NAVIGATOR: takes the navigator seat and keeps the beam on the nearest eater.
##   FLARE: steps out of the hatch and lights a flare when an eater comes close.

enum Mode { NAVIGATOR, FLARE }

## A flare goes down when an eater is this close, m.
const FLARE_DISTANCE: float = 18.0

var player: Player
var mode: Mode = Mode.NAVIGATOR
var _time: float = 0.0
var _asked: bool = false
var _seconds_aimed: float = 0.0


func _physics_process(delta: float) -> void:
	if player == null or ThreatDirector.instance == null:
		return
	_time += delta
	var crawler: Crawler = player.crawler
	if _time < 1.5:
		return
	if mode == Mode.NAVIGATOR:
		if not player.is_navigating():
			if fmod(_time, 1.0) < delta:
				crawler.searchlight.request_seat.rpc_id(1)
			return
		var eater: LightEater = _nearest(crawler.global_position)
		if eater == null:
			return
		# Aim the way a person would: look at it from the seat.
		var target: Vector3 = eater.position + Vector3.UP * LightEater.HEIGHT * 0.5
		var local: Vector3 = crawler.global_basis.inverse() * (target - crawler.searchlight.beam_origin())
		player.rotation.y = atan2(-local.x, -local.z)
		player.pitch = atan2(local.y, Vector2(local.x, local.z).length()) - SearchlightControl.REST_PITCH
		_seconds_aimed += delta
	else:
		if not player.outside:
			if not _asked:
				_asked = true
				player.request_hatch()
			return
		var eater: LightEater = _nearest(player.global_position)
		if eater != null and player.flares > 0 \
				and Vector2(eater.position.x - player.global_position.x, eater.position.z - player.global_position.z).length() < FLARE_DISTANCE \
				and ThreatDirector.instance.flares().is_empty():
			print("[flare-bot] lighting a flare, eater at %.1f m" % eater.position.distance_to(player.global_position))
			player.light_flare()


func _nearest(from: Vector3) -> LightEater:
	var best: LightEater = null
	var best_distance: float = INF
	for eater: LightEater in ThreatDirector.instance.eaters():
		var d: float = eater.position.distance_to(from)
		if d < best_distance:
			best_distance = d
			best = eater
	return best
