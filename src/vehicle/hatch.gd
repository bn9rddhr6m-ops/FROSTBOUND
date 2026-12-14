class_name Hatch
extends Interactable
## Rear hatch. Using it from inside moves the player out into the blizzard,
## clipped onto the safety tether. From outside, players use it by walking up
## to the hatch and pressing E (handled in Player, since the outside has no proxy).


func interact_hint(_player: Player) -> String:
	return "E: вийти назовні (трос пристебнеться)"


func interact(player: Player) -> void:
	player.go_outside()
