class_name Seat
extends StaticBody3D
## Interactable seat inside the interior proxy. Lives on the "interior" layer.

var crawler: Crawler
## Where a seated player's body origin is placed, in interior-space global coords.
var sit_position: Vector3


func interact_hint(peer_id: int) -> String:
	if crawler.driver_peer_id == peer_id:
		return "E: встати з-за керма"
	if crawler.driver_peer_id == 0:
		return "E: сісти за кермо"
	return "Кермо зайняте"


func interact(peer_id: int) -> void:
	if crawler.driver_peer_id == peer_id:
		crawler.request_leave_driver_seat.rpc_id(1)
	elif crawler.driver_peer_id == 0:
		crawler.request_driver_seat.rpc_id(1)
