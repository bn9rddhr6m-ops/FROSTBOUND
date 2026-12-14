class_name RegionTerrain
extends Resource
## Baked terrain of a region: heights and surface masks on a regular grid.
## Made by tools/terrain/bake.sh from the RegionData layout; never edited by
## hand. Rebake whenever the region's nodes, roads or size change (the
## content test compares layout_hash).

## Heights in metres, FORMAT_RF, width x depth samples. Row 0 is the region's
## min z, column 0 its min x.
@export var height: Image
## Surface masks, FORMAT_RGBA8, same grid: R road, G sea ice, B road kind
## (0 main, 0.5 detour, 1 shortcut), A rock exposure (wind-scoured, cliffs).
@export var mask: Image
## Distance between samples, metres.
@export var cell: float = 4.0
## RegionData.layout_hash() at bake time.
@export var layout_hash: int = 0
