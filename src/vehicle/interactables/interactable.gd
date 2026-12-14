class_name Interactable
extends StaticBody3D
## Base for things a player can use with E inside the interior proxy
## (seats, hatch, later: stove, generator switches, winch controls).

var crawler: Crawler


func interact_hint(_player: Player) -> String:
	return ""


func interact(_player: Player) -> void:
	pass
