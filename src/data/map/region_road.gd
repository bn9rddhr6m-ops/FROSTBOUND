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
## Bends between the two nodes, region-local (y is ignored: roads follow the
## ground). Empty = straight line.
@export var waypoints: PackedVector3Array = PackedVector3Array()


## The whole road on the ground plane: from, waypoints, to.
func polyline(region: RegionData) -> PackedVector3Array:
	var points: PackedVector3Array = [region.node_position(from)]
	for p: Vector3 in waypoints:
		points.append(Vector3(p.x, 0.0, p.z))
	points.append(region.node_position(to))
	for i: int in points.size():
		points[i].y = 0.0
	return points


## Driving distance along the polyline, metres.
func length_m(region: RegionData) -> float:
	var points: PackedVector3Array = polyline(region)
	var total: float = 0.0
	for i: int in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	return total
