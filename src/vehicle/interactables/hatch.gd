class_name Hatch
extends Interactable
## Rear hatch. Using it from inside moves the player out into the blizzard for
## a short sortie. From outside, players use it by walking up to the hatch and
## pressing E (handled in Player, since the outside has no interior proxy).
## Either way the host approves the move (see Player.request_hatch).


func interact_hint(_player: Player) -> String:
	return "E: вийти назовні"


func interact(player: Player) -> void:
	player.request_hatch()
