class_name Hatch
extends Interactable
## Rear hatch. Using it from inside moves the player out into the blizzard for
## a short sortie. From outside, players use it by walking up to the hatch and
## pressing E (handled in Player, since the outside has no interior proxy).


func interact_hint(_player: Player) -> String:
	return "E: вийти назовні"


func interact(player: Player) -> void:
	player.go_outside()
