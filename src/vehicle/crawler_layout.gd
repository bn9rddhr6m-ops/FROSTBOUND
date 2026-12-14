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
	# The stove (rear right corner) is an interactable: see stove_box().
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



## The stove block, rear right corner (crawler-local).
static func stove_box(hull: Vector3) -> AABB:
	var hx: float = hull.x * 0.5
	var hz: float = hull.z * 0.5
	return AABB(Vector3(hx - WALL - 1.0, floor_top(hull), hz - WALL - 1.0), Vector3(1.0, 1.1, 1.0))


## Breaker switch `index` on the left wall, near the rear (crawler-local).
static func breaker_switch_box(hull: Vector3, index: int) -> AABB:
	var hx: float = hull.x * 0.5
	var z: float = 1.4 + 0.45 * float(index)
	return AABB(Vector3(-hx + WALL, floor_top(hull) + 1.2, z), Vector3(0.12, 0.3, 0.25))


## Lamp above breaker switch `index` (crawler-local centre).
static func breaker_lamp_point(hull: Vector3, index: int) -> Vector3:
	var box: AABB = breaker_switch_box(hull, index)
	return box.get_center() + Vector3(0.0, 0.35, 0.0)


## Red fuse lamp, after the switches (crawler-local centre).
static func fuse_lamp_point(hull: Vector3, line_count: int) -> Vector3:
	return breaker_switch_box(hull, line_count).get_center() + Vector3(0.0, 0.35, 0.0)


## Ignition key box on the dashboard, right of the driver (crawler-local).
static func ignition_box(hull: Vector3) -> AABB:
	var fl: float = floor_top(hull)
	return AABB(Vector3(0.55, fl + 0.9, -hull.z * 0.5 + WALL + 0.2), Vector3(0.25, 0.15, 0.25))


## Dashboard dial centres (crawler-local), on the dashboard top.
static func fuel_gauge_point(hull: Vector3) -> Vector3:
	return Vector3(-0.9, floor_top(hull) + 0.9 + 0.12, -hull.z * 0.5 + WALL + 0.3)


static func thermometer_point(hull: Vector3) -> Vector3:
	return Vector3(-1.4, floor_top(hull) + 0.9 + 0.12, -hull.z * 0.5 + WALL + 0.3)


## Tie-down slots on the cabin floor along the right wall.
const CARGO_SLOT_COUNT: int = 4


static func cargo_slot_box(hull: Vector3, index: int) -> AABB:
	var hx: float = hull.x * 0.5
	var z: float = -2.6 + 1.4 * float(index)
	return AABB(Vector3(hx - WALL - 1.3, floor_top(hull), z - 0.6), Vector3(1.3, 0.05, 1.2))


## Fuel filler pipe on the rear wall, left of the hatch (crawler-local).
static func fuel_filler_box(hull: Vector3) -> AABB:
	var x: float = -DOOR_WIDTH * 0.5 - 0.7
	return AABB(Vector3(x, floor_top(hull) + 0.8, hull.z * 0.5 - WALL - 0.25), Vector3(0.4, 0.4, 0.25))


## Navigator seat, right of the driver (crawler-local). From here the
## navigator aims the roof searchlight (SearchlightControl).
static func navigator_seat_box(hull: Vector3) -> AABB:
	var fl: float = floor_top(hull)
	return AABB(Vector3(0.95, fl, -hull.z * 0.5 + 1.4), Vector3(0.9, 0.5, 0.8))


## Searchlight turret on a short mast above the cab roof (crawler-local),
## high enough to sweep the beam over the hull to the rear.
static func searchlight_mount(hull: Vector3) -> Vector3:
	return Vector3(0.0, hull.y * 0.5 + 1.4, -hull.z * 0.5 + 1.6)
