@tool
class_name LootSpot
extends Marker3D
## A place in a location scene where one piece of loot may lie. Which item,
## if any, is decided per run by LootRoller from the location's zone table.

@export var zone: DataTypes.LootZone = DataTypes.LootZone.NEAR:
	set(value):
		zone = value
		gizmo_extents = 0.6 + 0.4 * float(zone)
