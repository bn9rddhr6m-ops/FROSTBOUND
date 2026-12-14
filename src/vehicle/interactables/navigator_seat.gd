class_name NavigatorSeat
extends Interactable
## Navigator seat: whoever sits here aims the roof searchlight by looking.
## Ownership is decided by the host (SearchlightControl RPCs).

## Where a seated player's body origin is placed, in interior-space global coords.
var sit_position: Vector3


func interact_hint(player: Player) -> String:
	var control: SearchlightControl = crawler.searchlight
	var peer_id: int = player.get_multiplayer_authority()
	if control.navigator_peer_id == peer_id:
		return "E: встати з місця штурмана"
	if control.navigator_peer_id == 0:
		return "E: сісти за прожектор (місце штурмана)"
	return "Місце штурмана зайняте"


func interact(player: Player) -> void:
	var control: SearchlightControl = crawler.searchlight
	if control.navigator_peer_id == player.get_multiplayer_authority():
		control.request_leave_seat.rpc_id(1)
	elif control.navigator_peer_id == 0:
		control.request_seat.rpc_id(1)
