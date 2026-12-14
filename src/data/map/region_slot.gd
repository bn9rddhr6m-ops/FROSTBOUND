class_name RegionSlot
extends Resource
## A fixed place on a region map. It decides WHAT stood here (the family);
## the run seed decides which PoiData of that family and in what state.

@export var id: StringName = &""
@export var family: DataTypes.PoiFamily = DataTypes.PoiFamily.STATION
## Where the location scene is placed on the region terrain.
@export var position: Vector3 = Vector3.ZERO
## Yaw of the location scene, degrees.
@export_range(-180.0, 180.0, 1.0, "suffix:°") var rotation_deg: float = 0.0
