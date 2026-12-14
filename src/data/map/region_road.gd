class_name RegionRoad
extends Resource
## A road between two nodes of a region graph. Nodes are slot ids plus the
## fixed RegionData.ENTRY, OUTPOST and EXIT.

@export var from: StringName = &""
@export var to: StringName = &""
@export var kind: DataTypes.RoadKind = DataTypes.RoadKind.MAIN
## Environment of this stretch: temperature, visibility, weather, threats.
## Several roads may share one sector.
@export var sector: SectorData
## Driving distance, metres.
@export_range(50.0, 5000.0, 10.0, "suffix:m") var length_m: float = 600.0
