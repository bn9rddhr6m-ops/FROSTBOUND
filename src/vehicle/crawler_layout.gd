class_name CrawlerLayout
extends RefCounted
## Walkable interior of the two-section KV-4 "Mammoth" in crawler-local space
## (forward is -Z, metres). The same pieces build the interior visuals AND the
## collision of the interior proxy, so what players see matches what they walk on.
##
## Layout, front to back (see tools/blender/kv4_mammoth/README.md):
##   cab for two (driver + navigator) -> corridor along the engine bay ->
##   gangway over the articulation joint -> living module (stove, cargo, breakers)
##   -> rear hatch 1.2 x 2.0 m.
##
## Coordinates are authored in the Blender model's frame (x right, y forward,
## z up, ground at z = 0) and converted with `_m()`. The physics hull keeps the
## old role (raycast suspension + chassis box); `hull` arguments are kept for API
## compatibility but the interior no longer scales with it.

const WALL: float = 0.15
const FLOOR_THICKNESS: float = 0.3
## Rear hatch opening.
const DOOR_WIDTH: float = 1.2
const DOOR_HEIGHT: float = 2.0
## Doorways cab -> corridor and gangway -> living module.
const PASSAGE_HALF_WIDTH: float = 0.65
const PASSAGE_HEIGHT: float = 2.05

## Where the model's ground (z = 0) and its y = -1.28 m (centre of the tracks)
## sit in crawler-local space. Ground matches the raycast suspension at rest.
const MODEL_OFFSET: Vector3 = Vector3(0.0, -2.3, -1.28)

## Model-frame heights and stations (metres).
const FLOOR_Z: float = 1.75
## Cab (inside faces).
const CAB_X: float = 1.95
const CAB_Y_REAR: float = 4.25
const CAB_Y_FRONT: float = 6.75
const CAB_CEIL: float = 3.95
const WINDSHIELD_BOTTOM: float = 3.12
const WINDSHIELD_TOP: float = 3.98
## Corridor + gangway between the sections.
const CORRIDOR_CEIL: float = 3.8
## Living module (inside faces).
const LIV_X: float = 2.0
const LIV_Y_FRONT: float = -1.3
const LIV_Y_REAR: float = -10.15
const LIV_CEIL: float = 4.55


class Piece:
	var box: AABB
	var glass: bool

	func _init(p_box: AABB, p_glass: bool = false) -> void:
		box = p_box
		glass = p_glass


## Model point (x right, y forward, z up) -> crawler-local point.
static func _m(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y) + MODEL_OFFSET


## Model-frame box from two corners -> crawler-local AABB.
static func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> AABB:
	var a: Vector3 = _m(minf(x0, x1), maxf(y0, y1), minf(z0, z1))
	var b: Vector3 = _m(maxf(x0, x1), minf(y0, y1), maxf(z0, z1))
	return AABB(a, b - a)


static func floor_top(_hull: Vector3 = Vector3.ZERO) -> float:
	return FLOOR_Z + MODEL_OFFSET.y


## Wall across the vehicle (constant y) with an opening of half-width `hw`
## from the floor up to `open_top` (no opening when hw <= 0).
static func _cross_wall(out: Array[Piece], half_x: float, y0: float, y1: float, ceil_z: float,
		hw: float, open_top: float) -> void:
	if hw <= 0.0:
		out.append(Piece.new(_box(-half_x, half_x, y0, y1, FLOOR_Z, ceil_z)))
		return
	out.append(Piece.new(_box(-half_x, -hw, y0, y1, FLOOR_Z, ceil_z)))
	out.append(Piece.new(_box(hw, half_x, y0, y1, FLOOR_Z, ceil_z)))
	if open_top < ceil_z:
		out.append(Piece.new(_box(-hw, hw, y0, y1, open_top, ceil_z)))


static func pieces(_hull: Vector3 = Vector3.ZERO) -> Array[Piece]:
	var t: float = WALL
	var f0: float = FLOOR_Z - FLOOR_THICKNESS
	var result: Array[Piece] = []
	var hw: float = PASSAGE_HALF_WIDTH
	var door_top: float = FLOOR_Z + PASSAGE_HEIGHT

	# --- cab
	result.append(Piece.new(_box(-CAB_X - t, CAB_X + t, CAB_Y_REAR - t, CAB_Y_FRONT + t, f0, FLOOR_Z)))
	result.append(Piece.new(_box(-CAB_X - t, CAB_X + t, CAB_Y_REAR - t, CAB_Y_FRONT + t, CAB_CEIL, CAB_CEIL + t)))
	for s: float in [-1.0, 1.0]:
		result.append(Piece.new(_box(s * CAB_X, s * (CAB_X + t), CAB_Y_REAR, CAB_Y_FRONT, FLOOR_Z, CAB_CEIL)))
	# front wall with the windshield
	var fy0: float = CAB_Y_FRONT
	var fy1: float = CAB_Y_FRONT + t
	result.append(Piece.new(_box(-CAB_X, CAB_X, fy0, fy1, FLOOR_Z, WINDSHIELD_BOTTOM)))
	result.append(Piece.new(_box(-CAB_X, CAB_X, fy0, fy1, WINDSHIELD_TOP, CAB_CEIL)))
	result.append(Piece.new(_box(-CAB_X, CAB_X, fy0 + 0.04, fy0 + 0.1, WINDSHIELD_BOTTOM, WINDSHIELD_TOP), true))
	# dashboard under the windshield (drawn by the Dashboard prop)
	result.append(Piece.new(dashboard_box()))
	# rear wall with the doorway to the corridor
	_cross_wall(result, CAB_X, CAB_Y_REAR - t, CAB_Y_REAR, CAB_CEIL, hw, door_top)

	# --- corridor along the engine bay + gangway over the joint (one straight tube)
	var cy0: float = LIV_Y_FRONT + t
	var cy1: float = CAB_Y_REAR - t
	result.append(Piece.new(_box(-hw - t, hw + t, cy0, cy1, f0, FLOOR_Z)))
	result.append(Piece.new(_box(-hw - t, hw + t, cy0, cy1, CORRIDOR_CEIL, CORRIDOR_CEIL + 0.1)))
	for s: float in [-1.0, 1.0]:
		result.append(Piece.new(_box(s * hw, s * (hw + t), cy0, cy1, FLOOR_Z, CORRIDOR_CEIL)))

	# --- living module
	result.append(Piece.new(_box(-LIV_X - t, LIV_X + t, LIV_Y_REAR - t, LIV_Y_FRONT + t, f0, FLOOR_Z)))
	result.append(Piece.new(_box(-LIV_X - t, LIV_X + t, LIV_Y_REAR - t, LIV_Y_FRONT + t, LIV_CEIL, LIV_CEIL + t)))
	for s: float in [-1.0, 1.0]:
		result.append(Piece.new(_box(s * LIV_X, s * (LIV_X + t), LIV_Y_REAR, LIV_Y_FRONT, FLOOR_Z, LIV_CEIL)))
	_cross_wall(result, LIV_X, LIV_Y_FRONT, LIV_Y_FRONT + t, LIV_CEIL, hw, door_top)
	# rear wall around the hatch (the hatch itself is a separate piece)
	_cross_wall(result, LIV_X, LIV_Y_REAR - t, LIV_Y_REAR, LIV_CEIL, DOOR_WIDTH * 0.5, FLOOR_Z + DOOR_HEIGHT)
	return result


## Where the driver seat sits (crawler-local), and its collision size. Driver on the left.
static func driver_seat_box(_hull: Vector3 = Vector3.ZERO) -> AABB:
	return _box(-1.35, -0.45, CAB_Y_FRONT - 1.95, CAB_Y_FRONT - 1.15, FLOOR_Z, FLOOR_Z + 0.5)


## Hitch between tractor and living module (model y forward 0.35, 0.8 m up):
## the joint the rear section bends about (crawler-local).
static func hitch_point() -> Vector3:
	return _m(0.0, 0.35, 0.8)


## Where the module's rear track run ends on the ground, model y.
const REAR_GROUND_Y: float = -10.0


## Rear-end ground point of the living module at rest (crawler-local).
static func rear_ground_point() -> Vector3:
	return _m(0.0, REAR_GROUND_Y, 0.0)


## True for crawler-local points that belong to the living module (behind the hitch).
static func in_rear_section(local_point: Vector3) -> bool:
	return local_point.z > hitch_point().z


## Outer bounds of the two sections (crawler-local): tractor with blade, then
## the living module. For snow shields and similar volumes around the model.
static func exterior_boxes() -> Array[AABB]:
	return [
		_box(-2.6, 2.6, -0.9, 8.1, 0.0, 5.1),
		_box(-2.9, 2.9, -10.8, -0.9, 0.0, 5.4),
	]


## Navigator seat, right of the driver (crawler-local). From here the
## navigator aims the roof searchlight (SearchlightControl).
static func navigator_seat_box(_hull: Vector3 = Vector3.ZERO) -> AABB:
	return _box(0.45, 1.35, CAB_Y_FRONT - 1.95, CAB_Y_FRONT - 1.15, FLOOR_Z, FLOOR_Z + 0.5)


## Main searchlight on its yoke at the front right corner of the cab roof
## (crawler-local); the model's lamp sits exactly here.
static func searchlight_mount(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(1.75, 6.45, 4.8)


## The closed hatch panel in the rear wall (crawler-local).
static func hatch_box(_hull: Vector3 = Vector3.ZERO) -> AABB:
	return _box(-DOOR_WIDTH * 0.5, DOOR_WIDTH * 0.5, LIV_Y_REAR - WALL, LIV_Y_REAR, FLOOR_Z, FLOOR_Z + DOOR_HEIGHT)


## Where a player stands after climbing in through the hatch (crawler-local).
static func hatch_inside_point(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(0.0, LIV_Y_REAR + 1.0, FLOOR_Z + 0.05)


## Where a player lands after stepping out of the hatch: at the foot of the rear steps.
static func hatch_outside_point(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(0.0, LIV_Y_REAR - 1.9, 0.4)


## Spawn point `slot` (0..3): a 2 x 2 group in the aisle between the bunks and
## the cargo bays, a couple of metres from the stove, clear of the hatch.
static func spawn_point(_hull: Vector3, slot: int) -> Vector3:
	var s: int = slot % 4
	return _m(-0.75 + 0.8 * float(s % 2), LIV_Y_REAR + 2.6 + 0.9 * float(s / 2), FLOOR_Z + 0.05)


## The stove block, rear right corner of the living module (crawler-local).
static func stove_box(_hull: Vector3 = Vector3.ZERO) -> AABB:
	return _box(LIV_X - 1.0, LIV_X, LIV_Y_REAR, LIV_Y_REAR + 1.0, FLOOR_Z, FLOOR_Z + 1.1)


## Breaker switch `index` on the living module's left wall, near the gangway door (crawler-local).
static func breaker_switch_box(_hull: Vector3, index: int) -> AABB:
	var y: float = LIV_Y_FRONT - 1.0 - 0.45 * float(index)
	return _box(-LIV_X, -LIV_X + 0.12, y - 0.25, y, FLOOR_Z + 1.2, FLOOR_Z + 1.5)


## Lamp above breaker switch `index` (crawler-local centre).
static func breaker_lamp_point(hull: Vector3, index: int) -> Vector3:
	var box: AABB = breaker_switch_box(hull, index)
	return box.get_center() + Vector3(0.0, 0.35, 0.0)


## Red fuse lamp, after the switches (crawler-local centre).
static func fuse_lamp_point(hull: Vector3, line_count: int) -> Vector3:
	return breaker_switch_box(hull, line_count).get_center() + Vector3(0.0, 0.35, 0.0)


## Ignition key box on the dashboard, right of the driver (crawler-local).
static func ignition_box(_hull: Vector3 = Vector3.ZERO) -> AABB:
	var y: float = CAB_Y_FRONT - 0.2
	return _box(-0.3, -0.05, y - 0.25, y, FLOOR_Z + 0.9, FLOOR_Z + 1.05)


## Dashboard dial centres (crawler-local), on the dashboard top in front of the driver.
static func fuel_gauge_point(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(-0.65, CAB_Y_FRONT - 0.3, FLOOR_Z + 0.9 + 0.12)


static func thermometer_point(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(-1.15, CAB_Y_FRONT - 0.3, FLOOR_Z + 0.9 + 0.12)


## Tie-down slots on the living-module floor along the right wall, from the stove forward.
const CARGO_SLOT_COUNT: int = 4


static func cargo_slot_box(_hull: Vector3, index: int) -> AABB:
	var y1: float = LIV_Y_REAR + 1.1 + 1.4 * float(index)
	return _box(LIV_X - 1.3, LIV_X, y1, y1 + 1.2, FLOOR_Z, FLOOR_Z + 0.05)


## Fuel filler pipe on the rear wall, left of the hatch (crawler-local).
static func fuel_filler_box(_hull: Vector3 = Vector3.ZERO) -> AABB:
	var x: float = -DOOR_WIDTH * 0.5 - 0.35
	return _box(x - 0.2, x + 0.2, LIV_Y_REAR, LIV_Y_REAR + 0.25, FLOOR_Z + 0.8, FLOOR_Z + 1.2)


## Dashboard under the windshield (crawler-local), collision and prop footprint.
static func dashboard_box() -> AABB:
	return _box(-CAB_X, CAB_X, CAB_Y_FRONT - 0.6, CAB_Y_FRONT, FLOOR_Z, FLOOR_Z + 0.9)


## Two-tier bunks `index` (0, 1) along the living module's left wall, from the rear.
const BUNK_COUNT: int = 2


static func bunk_box(index: int) -> AABB:
	var y0: float = LIV_Y_REAR + 0.2 + 2.1 * float(index)
	return _box(-LIV_X, -LIV_X + 0.8, y0, y0 + 2.0, FLOOR_Z, FLOOR_Z + 1.95)


## Workbench on the left wall, forward of the bunks, under the breaker panel's rear end.
static func workbench_box() -> AABB:
	return _box(-LIV_X, -LIV_X + 0.65, LIV_Y_REAR + 4.5, LIV_Y_REAR + 6.1, FLOOR_Z, FLOOR_Z + 0.95)


## Navigator's chart table on the right wall, forward of the cargo bays.
static func map_table_box() -> AABB:
	return _box(LIV_X - 1.0, LIV_X, LIV_Y_FRONT - 2.05, LIV_Y_FRONT - 0.75, FLOOR_Z, FLOOR_Z + 0.8)


## Furniture the crew walks around (interior-proxy collision), crawler-local.
## Stove, seats, hatch and the controls have their own collision.
static func furniture_boxes() -> Array[AABB]:
	var out: Array[AABB] = [workbench_box(), map_table_box()]
	for i: int in BUNK_COUNT:
		out.append(bunk_box(i))
	return out


## Caged ceiling lamps (crawler-local, at the ceiling): module x3, corridor, cab.
static func ceiling_lamp_points() -> PackedVector3Array:
	return PackedVector3Array([
		_m(0.0, LIV_Y_REAR + 1.6, LIV_CEIL),
		_m(0.0, (LIV_Y_FRONT + LIV_Y_REAR) * 0.5, LIV_CEIL),
		_m(0.0, LIV_Y_FRONT - 1.6, LIV_CEIL),
		_m(0.0, (LIV_Y_FRONT + CAB_Y_REAR) * 0.5, CORRIDOR_CEIL),
		_m(0.0, (CAB_Y_FRONT + CAB_Y_REAR) * 0.5 - 0.4, CAB_CEIL),
	])


## Model point helper for other scripts placing props (x right, y forward, z up).
static func model_point(x: float, y: float, z: float) -> Vector3:
	return _m(x, y, z)


## Gameplay beacon on the cab roof (matches the amber lamp of the model), crawler-local.
static func beacon_point(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(-1.7, 4.45, 4.4)


## Warm interior lights (crawler-local): living module centre, cab.
static func cabin_light_points() -> PackedVector3Array:
	return PackedVector3Array([
		_m(0.0, (LIV_Y_FRONT + LIV_Y_REAR) * 0.5, LIV_CEIL - 0.3),
		_m(0.0, LIV_Y_REAR + 2.0, LIV_CEIL - 0.3),
		_m(0.0, (CAB_Y_FRONT + CAB_Y_REAR) * 0.5, CAB_CEIL - 0.25),
	])


## Hull integrity dial on the dashboard, left of the thermometer (crawler-local).
static func hull_gauge_point(_hull: Vector3 = Vector3.ZERO) -> Vector3:
	return _m(-1.6, CAB_Y_FRONT - 0.3, FLOOR_Z + 0.9 + 0.12)


# --- windows ------------------------------------------------------------------

## A window cut through an interior wall so the crew sees out through the
## model's own glass. Side walls only (x = +-wall). `round` portholes get a
## round liner; the rest are rectangles lined with a reveal.
class Opening:
	## Crawler-local box of the hole: through the interior wall, out to the model skin.
	var box: AABB
	## +1 right wall, -1 left wall.
	var side: float
	var round: bool
	## Porthole radius, m (round only).
	var radius: float
	## Crawler-local x of the wall's inner face (where trims go).
	var inner_x: float

	func _init(p_box: AABB, p_side: float, p_round: bool, p_radius: float, p_inner_x: float) -> void:
		box = p_box
		side = p_side
		round = p_round
		radius = p_radius
		inner_x = p_inner_x


## Model skin x of the cab (outer box) and of the living module.
const CAB_SKIN_X: float = 2.15
const LIV_SKIN_X: float = 2.3
## Cab side windows of the model (front window, door window): model y0, y1, z0, z1.
const CAB_SIDE_WINDOWS: Array = [[5.6, 6.7, 3.05, 3.9], [4.5, 5.25, 3.1, 3.8]]
## Living-module portholes of the model: centre model y, centre z 3.7, glass radius.
const PORTHOLE_Y: Array = [-9.316, -7.615, -5.914, -4.402]
const PORTHOLE_Z: float = 3.7
const PORTHOLE_RADIUS: float = 0.175


static func window_openings() -> Array[Opening]:
	var out: Array[Opening] = []
	for s: float in [-1.0, 1.0]:
		for w: Array in CAB_SIDE_WINDOWS:
			out.append(Opening.new(_box(s * (CAB_X - 0.01), s * CAB_SKIN_X, w[0], w[1], w[2], w[3]), s, false, 0.0, s * CAB_X))
		for y: float in PORTHOLE_Y:
			var r: float = PORTHOLE_RADIUS + 0.03
			out.append(Opening.new(_box(s * (LIV_X - 0.01), s * LIV_SKIN_X, y - r, y + r, PORTHOLE_Z - r, PORTHOLE_Z + r),
					s, true, PORTHOLE_RADIUS, s * LIV_X))
	return out


## Windshield opening in the cab's front wall (crawler-local), out to the model skin.
static func windshield_opening() -> AABB:
	return _box(-CAB_X, CAB_X, CAB_Y_FRONT, CAB_Y_FRONT + 0.2, WINDSHIELD_BOTTOM, WINDSHIELD_TOP)


## Frost sheet just behind the windshield glass (crawler-local, a thin box):
## WindshieldFrost draws the ice here, so the driver sees through it.
static func windshield_frost_box() -> AABB:
	return _box(-CAB_X, CAB_X, CAB_Y_FRONT + 0.14, CAB_Y_FRONT + 0.15, WINDSHIELD_BOTTOM, WINDSHIELD_TOP)


## Ground beside the cab's front corners (crawler-local): standing here on the
## track step, a crew member can reach up and scrape the windshield.
static func windshield_scrape_points() -> PackedVector3Array:
	return PackedVector3Array([_m(-3.3, CAB_Y_FRONT - 0.6, 0.0), _m(3.3, CAB_Y_FRONT - 0.6, 0.0)])


## `box` minus `hole`: up to six boxes covering the rest (empty sizes dropped).
static func subtract_box(box: AABB, hole: AABB) -> Array[AABB]:
	var out: Array[AABB] = []
	var cut: AABB = box.intersection(hole)
	if cut.size.x <= 0.0 or cut.size.y <= 0.0 or cut.size.z <= 0.0:
		out.append(box)
		return out
	var rest: AABB = box
	for axis: int in 3:
		var lo: float = rest.position[axis]
		var hi: float = rest.end[axis]
		if cut.position[axis] > lo + 0.001:
			var a: AABB = rest
			a.size[axis] = cut.position[axis] - lo
			out.append(a)
		if cut.end[axis] < hi - 0.001:
			var b: AABB = rest
			b.position[axis] = cut.end[axis]
			b.size[axis] = hi - cut.end[axis]
			out.append(b)
		rest.position[axis] = cut.position[axis]
		rest.size[axis] = cut.size[axis]
	return out
