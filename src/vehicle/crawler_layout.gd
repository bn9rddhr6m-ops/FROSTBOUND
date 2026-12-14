class_name CrawlerLayout
extends RefCounted
## Solid pieces of the crawler body in crawler-local space (forward is -Z).
## The same list builds the visible hull in the world AND the collision
## of the interior proxy, so what players see always matches what they walk on.

const WALL: float = 0.2
const FLOOR_THICKNESS: float = 0.4
## Windshield opening, in crawler-local Y.
const WINDOW_BOTTOM: float = 0.0
const WINDOW_TOP: float = 1.0
## Rear hatch opening.
const DOOR_WIDTH: float = 1.2
const DOOR_HEIGHT: float = 2.0


class Piece:
	var box: AABB
	var glass: bool

	func _init(p_box: AABB, p_glass: bool = false) -> void:
		box = p_box
		glass = p_glass


static func floor_top(hull: Vector3) -> float:
	return -hull.y * 0.5 + FLOOR_THICKNESS


static func pieces(hull: Vector3) -> Array[Piece]:
	var hx: float = hull.x * 0.5
	var hy: float = hull.y * 0.5
	var hz: float = hull.z * 0.5
	var t: float = WALL
	var result: Array[Piece] = []
	# Floor and roof.
	result.append(Piece.new(AABB(Vector3(-hx, -hy, -hz), Vector3(hull.x, FLOOR_THICKNESS, hull.z))))
	result.append(Piece.new(AABB(Vector3(-hx, hy - t, -hz), Vector3(hull.x, t, hull.z))))
	# Side walls.
	result.append(Piece.new(AABB(Vector3(-hx, -hy, -hz), Vector3(t, hull.y, hull.z))))
	result.append(Piece.new(AABB(Vector3(hx - t, -hy, -hz), Vector3(t, hull.y, hull.z))))
	# Rear wall around the hatch opening (the hatch itself is a separate piece).
	var dw: float = DOOR_WIDTH * 0.5
	var fl_rear: float = floor_top(hull)
	result.append(Piece.new(AABB(Vector3(-hx, -hy, hz - t), Vector3(hx - dw, hull.y, t))))
	result.append(Piece.new(AABB(Vector3(dw, -hy, hz - t), Vector3(hx - dw, hull.y, t))))
	result.append(Piece.new(AABB(Vector3(-dw, fl_rear + DOOR_HEIGHT, hz - t), Vector3(DOOR_WIDTH, hy - fl_rear - DOOR_HEIGHT, t))))
	# Front wall with a windshield opening.
	result.append(Piece.new(AABB(Vector3(-hx, -hy, -hz), Vector3(hull.x, WINDOW_BOTTOM + hy, t))))
	result.append(Piece.new(AABB(Vector3(-hx, WINDOW_TOP, -hz), Vector3(hull.x, hy - WINDOW_TOP, t))))
	result.append(Piece.new(AABB(Vector3(-hx, WINDOW_BOTTOM, -hz + 0.05), Vector3(hull.x, WINDOW_TOP - WINDOW_BOTTOM, 0.08)), true))
	# Dashboard under the windshield.
	var fl: float = floor_top(hull)
	result.append(Piece.new(AABB(Vector3(-hx + t, fl, -hz + t), Vector3(hull.x - 2.0 * t, 0.9, 0.6))))
	# Stove block, rear right corner (heat source later).
	result.append(Piece.new(AABB(Vector3(hx - t - 1.0, fl, hz - t - 1.0), Vector3(1.0, 1.1, 1.0))))
	return result


## Where the driver seat sits (crawler-local), and its collision size.
static func driver_seat_box(hull: Vector3) -> AABB:
	var fl: float = floor_top(hull)
	return AABB(Vector3(-0.45, fl, -hull.z * 0.5 + 1.4), Vector3(0.9, 0.5, 0.8))


## The closed hatch panel in the rear wall (crawler-local).
static func hatch_box(hull: Vector3) -> AABB:
	var fl: float = floor_top(hull)
	return AABB(Vector3(-DOOR_WIDTH * 0.5, fl, hull.z * 0.5 - WALL), Vector3(DOOR_WIDTH, DOOR_HEIGHT, WALL))


## Where a player stands after climbing in through the hatch (crawler-local).
static func hatch_inside_point(hull: Vector3) -> Vector3:
	return Vector3(0.0, floor_top(hull) + 0.05, hull.z * 0.5 - 1.0)


## Where a player lands after stepping out of the hatch (crawler-local).
static func hatch_outside_point(hull: Vector3) -> Vector3:
	return Vector3(0.0, floor_top(hull), hull.z * 0.5 + 1.2)


## Safety tether anchor on the outside of the hatch frame (crawler-local).
static func tether_anchor(hull: Vector3) -> Vector3:
	return Vector3(0.6, floor_top(hull) + 1.2, hull.z * 0.5 + 0.1)
