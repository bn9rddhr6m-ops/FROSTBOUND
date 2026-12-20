class_name PoleBot
extends Node
## Test bot for white-outs: takes the navigator seat and sweeps the roof
## searchlight onto the nearest road pole ahead, the way a navigator finds the
## road when the snow closes in.

const MIN_DISTANCE: float = 12.0
const MAX_DISTANCE: float = 50.0

var player: Player
var _time: float = 0.0


func _physics_process(delta: float) -> void:
	if player == null or RoadPoles.instance == null:
		return
	_time += delta
	var crawler: Crawler = player.crawler
	if _time < 1.5:
		return
	if not player.is_navigating():
		if fmod(_time, 1.0) < delta:
			crawler.searchlight.request_seat.rpc_id(1)
		return
	var pole: Vector3 = RoadPoles.instance.nearest_ahead(crawler.global_transform, MIN_DISTANCE, MAX_DISTANCE)
	if pole == Vector3.INF:
		return
	var target: Vector3 = pole + Vector3.UP * RoadPoles.REFLECTOR_HEIGHT
	var local: Vector3 = crawler.global_basis.inverse() * (target - crawler.searchlight.beam_origin())
	player.rotation.y = atan2(-local.x, -local.z)
	player.pitch = atan2(local.y, Vector2(local.x, local.z).length()) - SearchlightControl.REST_PITCH
