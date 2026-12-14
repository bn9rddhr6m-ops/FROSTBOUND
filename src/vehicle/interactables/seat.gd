class_name Seat
extends Interactable
## Driver seat. Ownership is decided by the host (see Crawler RPCs).

## Where a seated player's body origin is placed, in interior-space global coords.
var sit_position: Vector3


func interact_hint(player: Player) -> String:
	var peer_id: int = player.get_multiplayer_authority()
	if crawler.driver_peer_id == peer_id:
		return "E: встати з-за керма"
	if crawler.driver_peer_id == 0:
		return "E: сісти за кермо"
	return "Кермо зайняте"


func interact(player: Player) -> void:
	var peer_id: int = player.get_multiplayer_authority()
	if crawler.driver_peer_id == peer_id:
		crawler.request_leave_driver_seat.rpc_id(1)
	elif crawler.driver_peer_id == 0:
		crawler.request_driver_seat.rpc_id(1)
