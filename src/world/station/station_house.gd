class_name StationHouse
extends RefCounted
## The living house of the polar station: a 16 x 11 m block on steel piles
## with red sandwich-panel walls and a corrugated roof, and a full floor plan
## a crew can walk through:
##
##   north  | radio room | bunk room 1 | bunk room 2 | washroom |
##   mudroom|<------------------ corridor ------------------>| back door
##   south  | common room (stove, map) | kitchen | pantry    |
##
## The gallery from the garage enters the mudroom at the corridor's line.
## Interior walls are plaster over a painted dado; every doorway is 0.9 m.

## Shell, rooms, doors and windows modelled in Blender (tools/blender/station).
const MODEL: String = "res://assets/station/nord7_house.glb"
const MASKS: String = "res://assets/station/nord7_house_masks.png"
const RECT: Rect2 = Rect2(11.0, -3.0, 16.0, 11.0)
const FLOOR: float = 1.3
const WALL: float = 3.0
const T_OUT: float = 0.25
const T_IN: float = 0.12
const DADO: float = 1.2
const DOOR_W: float = 0.9
const DOOR_H: float = 2.05
const SILL: float = 0.9
const HEAD: float = 2.1
## Partition lines.
const MUDROOM_X: float = 13.4
const CORRIDOR_Z: Vector2 = Vector2(2.0, 3.6)
const SOUTH_X: Array[float] = [19.4, 23.4]
const NORTH_X: Array[float] = [16.8, 20.6, 24.0]
## The crew wakes up here (next step): the common room.
const COMMON: Rect2 = Rect2(13.4, -2.875, 6.0, 4.875)

const WARM: Color = Color(1.0, 0.74, 0.48)
const TUBE: Color = Color(0.9, 0.96, 1.0)

var kit: StationKit
var station: PolarStation
var stove_light: OmniLight3D
## Inner faces of the outer walls.
var xi0: float = RECT.position.x + T_OUT * 0.5
var xi1: float = RECT.end.x - T_OUT * 0.5
var zi0: float = RECT.position.y + T_OUT * 0.5
var zi1: float = RECT.end.y - T_OUT * 0.5


func _init(p_kit: StationKit, p_station: PolarStation) -> void:
	kit = p_kit
	station = p_station


func build() -> void:
	if ResourceLoader.exists(MODEL):
		kit.model(MODEL, MASKS)
	else:
		_build_shell()
		_build_floors_and_ceiling()
		_build_partitions()
	_build_mudroom()
	_build_corridor()
	_build_common_room()
	_build_kitchen()
	_build_pantry()
	_build_radio_room()
	_build_bunk_rooms()
	_build_washroom()
	var f: float = FLOOR
	kit.room_volume(Vector3(RECT.get_center().x, f + WALL * 0.5, RECT.get_center().y), Vector3(RECT.size.x, WALL, RECT.size.y), Color(0.5, 0.4, 0.3), 0.3)


# --- Shell --------------------------------------------------------------------

func _build_shell() -> void:
	var x0: float = RECT.position.x
	var x1: float = RECT.end.x
	var z0: float = RECT.position.y
	var z1: float = RECT.end.y
	var f: float = FLOOR
	var top: float = f + WALL
	# Steel piles with a ring beam: snow blows through under the house.
	var px: float = x0 + 0.4
	while px <= x1 - 0.3:
		for pz: float in [z0 + 0.4, (z0 + z1) * 0.5, z1 - 0.4]:
			kit.cylinder(0.11, f + 0.6, Vector3(px, (f - 0.6) * 0.5, pz), kit.mat("painted_metal"), Vector3.UP, true)
			kit.cylinder(0.2, 0.06, Vector3(px, f - 0.28, pz), kit.mat("painted_metal"))
		px += 2.2
	for z: float in [z0, z1 - 0.2]:
		kit.span(Vector3(x0, f - 0.35, z), Vector3(x1, f - 0.15, z + 0.2), kit.mat("painted_metal"))
	kit.span(Vector3(x0, f - 0.15, z0), Vector3(x1, f - 0.02, z1), kit.mat("planks"), true)
	# Outer walls with their openings (x or z ranges along the wall).
	var south_w: Array = [Vector2(15.0, 16.4), Vector2(17.4, 18.8), Vector2(20.8, 22.2), Vector2(24.6, 25.4)]
	var north_w: Array = [Vector2(14.4, 15.8), Vector2(18.0, 19.4), Vector2(21.6, 23.0), Vector2(25.0, 25.8)]
	_outer_wall_z(z0, -1.0, south_w, [Vector2(11.7, 12.7)])
	_outer_wall_z(z1, 1.0, north_w, [])
	_outer_wall_x(x0, -1.0, [Vector2(CORRIDOR_Z.x + 0.35, CORRIDOR_Z.y + 0.45)])
	_outer_wall_x(x1, 1.0, [Vector2(2.35, 3.25)])
	# Gable roof, ridge along x, eaves overhanging; snow lies on it.
	var zc: float = (z0 + z1) * 0.5
	var rise: float = 1.2
	var half: float = (z1 - z0) * 0.5 + 0.5
	var slope_len: float = sqrt(half * half + rise * rise)
	var ang: float = rad_to_deg(atan2(rise, half))
	for side: float in [-1.0, 1.0]:
		var c := Vector3((x0 + x1) * 0.5, top + rise * 0.5 + 0.1, zc + side * half * 0.5)
		kit.box(Vector3(x1 - x0 + 1.0, 0.12, slope_len), c, kit.mat("roof"), true, Vector3(side * ang, 0.0, 0.0))
		var s: MeshInstance3D = kit.snow_cap(c + Vector3(0.0, 0.16, 0.0), Vector2(x1 - x0 + 0.8, slope_len - 0.2), 0.16)
		s.rotation_degrees.x = side * ang
		# Fascia board and icicles along the eave.
		var eave := Vector3((x0 + x1) * 0.5, top + 0.05, zc + side * half)
		kit.box(Vector3(x1 - x0 + 1.0, 0.25, 0.05), eave, kit.mat("white_trim"))
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + int(side)
		var ix: float = x0 - 0.3
		while ix < x1 + 0.3:
			var l: float = rng.randf_range(0.08, 0.45)
			kit.cylinder(0.025, l, eave + Vector3(ix - (x0 + x1) * 0.5, -0.12 - l * 0.5, 0.0), kit.mat("ice"), Vector3.UP, false, 0.002, 6)
			ix += rng.randf_range(0.25, 0.9)
	for gx: float in [x0, x1]:
		var n: int = 12
		for i: int in n:
			var zz0: float = z0 + (z1 - z0) * float(i) / n
			var zz1: float = z0 + (z1 - z0) * float(i + 1) / n
			var h: float = rise * (1.0 - absf((zz0 + zz1) * 0.5 - zc) / ((z1 - z0) * 0.5))
			kit.span(Vector3(gx - T_OUT * 0.5, top, zz0), Vector3(gx + T_OUT * 0.5, top + h, zz1), kit.mat("red_panel"))
	# Porches: south door of the mudroom and the back door at the corridor end.
	_porch(Vector3(12.2, 0.0, z0), Vector3.FORWARD)
	_porch(Vector3(x1, 0.0, 2.8), Vector3.RIGHT)
	# Chimney over the common room stove, an aerial on the ridge.
	var stove := _stove_pos()
	kit.cylinder(0.11, rise + 1.6, Vector3(stove.x, top + (rise + 1.6) * 0.5, stove.z), kit.mat("dark_steel"))
	kit.cylinder(0.18, 0.25, Vector3(stove.x, top + rise + 1.65, stove.z), kit.mat("dark_steel"), Vector3.UP, false, 0.12)
	kit.rod(Vector3(x1 - 0.5, top + rise, zc), Vector3(x1 - 0.5, top + rise + 3.0, zc), 0.025, kit.mat("steel"))


## Outer wall along x at z: red panels outside, plaster and dado inside.
## `out` is the outward side (-1 south, +1 north).
func _outer_wall_z(z: float, out: float, windows: Array, doors: Array) -> void:
	var cuts: Array = []
	for w: Vector2 in windows:
		cuts.append([w, FLOOR + SILL, FLOOR + HEAD])
	for d: Vector2 in doors:
		cuts.append([d, FLOOR, FLOOR + DOOR_H])
	cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	var x: float = RECT.position.x
	var top: float = FLOOR + WALL
	for c: Array in cuts:
		var r: Vector2 = c[0]
		_slab_z(z, out, x, r.x, FLOOR, top)
		_slab_z(z, out, r.x, r.y, FLOOR, c[1])
		_slab_z(z, out, r.x, r.y, c[2], top)
		if c[1] > FLOOR:
			_window(Vector3((r.x + r.y) * 0.5, (c[1] + c[2]) * 0.5, z), Vector2(r.y - r.x, c[2] - c[1]), Vector3(0, 0, out))
		else:
			_door_frame(Vector3((r.x + r.y) * 0.5, FLOOR, z), r.y - r.x, Vector3(0, 0, out))
		x = r.y
	_slab_z(z, out, x, RECT.end.x, FLOOR, top)


func _outer_wall_x(x: float, out: float, doors: Array) -> void:
	var top: float = FLOOR + WALL
	var z: float = RECT.position.y
	for d: Vector2 in doors:
		_slab_x(x, out, z, d.x, FLOOR, top)
		_slab_x(x, out, d.x, d.y, FLOOR + DOOR_H, top)
		_door_frame(Vector3(x, FLOOR, (d.x + d.y) * 0.5), d.y - d.x, Vector3(out, 0, 0))
		z = d.y
	_slab_x(x, out, z, RECT.end.y, FLOOR, top)


## One piece of outer wall between x0..x1, y0..y1, lined inside.
func _slab_z(z: float, out: float, x0: float, x1: float, y0: float, y1: float) -> void:
	if x1 - x0 < 0.01 or y1 - y0 < 0.01:
		return
	kit.span(Vector3(x0, y0, z - T_OUT * 0.5), Vector3(x1, y1, z + T_OUT * 0.5), kit.mat("red_panel"), true)
	var zi: float = z - out * (T_OUT * 0.5 + 0.01)
	_lining(Vector3(maxf(x0, xi0), y0, zi), Vector3(minf(x1, xi1), y1, zi), Vector3(0, 0, -out))


func _slab_x(x: float, out: float, z0: float, z1: float, y0: float, y1: float) -> void:
	if z1 - z0 < 0.01 or y1 - y0 < 0.01:
		return
	kit.span(Vector3(x - T_OUT * 0.5, y0, z0), Vector3(x + T_OUT * 0.5, y1, z1), kit.mat("red_panel"), true)
	var xi: float = x - out * (T_OUT * 0.5 + 0.01)
	_lining(Vector3(xi, y0, maxf(z0, zi0)), Vector3(xi, y1, minf(z1, zi1)), Vector3(-out, 0, 0))


## Thin inner finish on a wall face from a to b (a flat rectangle facing
## `facing`): painted dado below DADO, plaster above. The washroom gets tiles.
func _lining(a: Vector3, b: Vector3, facing: Vector3) -> void:
	var d: Vector3 = facing.abs() * 0.01
	var dado_top: float = FLOOR + DADO
	var wet: bool = _in_washroom((a + b) * 0.5 + facing * 0.1)
	var low_mat: Material = kit.mat("tiles") if wet else kit.mat("wall_paint")
	var split: float = FLOOR + 1.8 if wet else dado_top
	if a.y < split:
		kit.span(Vector3(a.x, a.y, a.z) - d, Vector3(b.x, minf(b.y, split), b.z) + d, low_mat)
	if b.y > split:
		kit.span(Vector3(a.x, maxf(a.y, split), a.z) - d, Vector3(b.x, b.y, b.z) + d, kit.mat("plaster"))
	if not wet and a.y < dado_top and b.y > dado_top:
		# Picture rail on the dado line.
		kit.span(Vector3(a.x, dado_top - 0.02, a.z) - d * 2.0 + facing * 0.01, Vector3(b.x, dado_top + 0.02, b.z) + d * 2.0 + facing * 0.01, kit.mat("dark_paint"))
	if a.y <= FLOOR + 0.01:
		kit.span(Vector3(a.x, FLOOR, a.z) - d + facing * 0.01, Vector3(b.x, FLOOR + 0.08, b.z) + d + facing * 0.01, kit.mat("dark_paint"))


func _in_washroom(p: Vector3) -> bool:
	return p.x > NORTH_X[2] and p.z > CORRIDOR_Z.y


## Window: white frame and cross bars; outer pane frosted and lit from the
## room, inner pane dark night glass with frost in the corners.
func _window(c: Vector3, size: Vector2, out: Vector3) -> void:
	var along: Vector3 = Vector3(1, 0, 0) if out.x == 0.0 else Vector3(0, 0, 1)
	var thick: Vector3 = out.abs() * (T_OUT + 0.04) + along * 0.07 + Vector3(0, 0.07, 0)
	var frame: Material = kit.mat("white_trim")
	kit.box(along * (size.x + 0.1) + out.abs() * (T_OUT + 0.04) + Vector3(0, 0.07, 0), c + Vector3(0, size.y * 0.5, 0), frame)
	kit.box(along * (size.x + 0.1) + out.abs() * (T_OUT + 0.16) + Vector3(0, 0.07, 0), c - Vector3(0, size.y * 0.5, 0), frame)
	for s: float in [-0.5, 0.0, 0.5]:
		kit.box(thick * Vector3(1, 0, 1) + Vector3(0, size.y, 0) - along * (0.03 if s == 0.0 else 0.0), c + along * size.x * s, frame)
	kit.box(along * size.x + out.abs() * 0.05 + Vector3(0, 0.05, 0), c + Vector3(0, size.y * 0.2, 0), frame)
	kit.box(along * size.x + out.abs() * 0.01 + Vector3(0, size.y, 0), c + out * 0.06, kit.emissive("window_glow", Color(1.0, 0.62, 0.32), 0.5))
	kit.box(along * size.x + out.abs() * 0.01 + Vector3(0, size.y, 0), c - out * 0.04, kit.mat("night_glass"))
	kit.snow_cap(c - Vector3(0, size.y * 0.5 - 0.05, 0) + out * 0.12, Vector2(size.x, 0.16), 0.05, 0.0 if out.x == 0.0 else 90.0)


func _door_frame(base: Vector3, width: float, out: Vector3) -> void:
	var along: Vector3 = Vector3(1, 0, 0) if out.x == 0.0 else Vector3(0, 0, 1)
	var depth: Vector3 = out.abs() * (T_OUT + 0.04)
	var frame: Material = kit.mat("white_trim")
	kit.box(along * (width + 0.14) + depth + Vector3(0, 0.08, 0), base + Vector3(0, DOOR_H + 0.04, 0), frame)
	for s: float in [-0.5, 0.5]:
		kit.box(along * 0.07 + depth + Vector3(0, DOOR_H, 0), base + along * (width * s) + Vector3(0, DOOR_H * 0.5, 0), frame)
	# Insulated steel door standing open inwards against the wall.
	_leaf(base - out * 0.05, width, out, kit.mat("painted_metal"), 0.07, 80.0)


## A door leaf hinged at the left post of an opening, swung `angle` degrees
## to the side opposite `push` (the side it opens away from).
func _leaf(base: Vector3, width: float, push: Vector3, material: Material, thick: float, angle: float) -> void:
	var along: Vector3 = Vector3(1, 0, 0) if push.x == 0.0 else Vector3(0, 0, 1)
	var hinge: Vector3 = base - along * (width * 0.5 - 0.03)
	var w: float = width - 0.06
	var a: float = deg_to_rad(angle)
	var dir: Vector3 = (along * cos(a) - push * sin(a)).normalized()
	var leaf := kit.box(Vector3(w, DOOR_H - 0.04, thick), hinge + dir * w * 0.5 + Vector3(0, (DOOR_H - 0.04) * 0.5, 0), material)
	leaf.basis = Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	var knob: Vector3 = hinge + dir * (w - 0.08) + Vector3(0, 1.0, 0)
	kit.cylinder(0.03, thick + 0.1, knob, kit.mat("steel"), Vector3.BACK if push.x == 0.0 else Vector3.RIGHT)


func _porch(door: Vector3, out: Vector3) -> void:
	var along: Vector3 = Vector3(1, 0, 0) if out.x == 0.0 else Vector3(0, 0, 1)
	var f: float = FLOOR
	kit.span(door + along * -1.0 + Vector3(0, f - 0.1, 0), door + along * 1.0 + out * 1.6 + Vector3(0, f, 0), kit.mat("grate"), true)
	for i: int in 5:
		var y: float = f - 0.1 - (i + 1) * (f - 0.1) / 6.0
		var a: Vector3 = door + out * (1.6 + 0.3 * i) - along * 0.8 + Vector3(0, y - 0.06, 0)
		var b: Vector3 = door + out * (1.6 + 0.3 * (i + 1)) + along * 0.8 + Vector3(0, y, 0)
		kit.span(a, b, kit.mat("grate"), true)
	for s: float in [-1.0, 1.0]:
		var p: Vector3 = door + along * s * 0.95 + out * 1.6
		kit.rod(p + Vector3(0, f, 0), p + Vector3(0, f + 1.0, 0), 0.025, kit.mat("painted_metal"))
		kit.rod(p + Vector3(0, f + 1.0, 0), p + out * 1.5 + Vector3(0, 1.0, 0), 0.025, kit.mat("painted_metal"))
	var lamp: Vector3 = door + along * 0.9 + out * 0.13 + Vector3(0, f + 2.3, 0)
	var yaw: float = rad_to_deg(atan2(out.x, out.z))
	kit.prop("industrial_wall_lamp", lamp, yaw, false, 1.0, true)
	kit.spot(lamp + out * 0.3, door + out * 3.5, WARM, 2.0, 9.0, 55.0)
	kit.drift(door + out * 3.6 - along * 2.5, along, out, 5.0, 0.35, 2.0, false, int(door.x + door.z))


# --- Floors, ceiling, partitions ----------------------------------------------

func _build_floors_and_ceiling() -> void:
	var f: float = FLOOR
	var top: float = f + WALL
	kit.span(Vector3(xi0, f - 0.02, zi0), Vector3(MUDROOM_X, f + 0.01, zi1), kit.mat("floor_boards"), true)
	kit.span(Vector3(MUDROOM_X, f - 0.02, CORRIDOR_Z.x), Vector3(xi1, f + 0.01, CORRIDOR_Z.y), kit.mat("linoleum_brown"), true)
	kit.span(Vector3(MUDROOM_X, f - 0.02, zi0), Vector3(xi1, f + 0.01, CORRIDOR_Z.x), kit.mat("linoleum"), true)
	kit.span(Vector3(MUDROOM_X, f - 0.02, CORRIDOR_Z.y), Vector3(NORTH_X[2], f + 0.01, zi1), kit.mat("floor_boards"), true)
	kit.span(Vector3(NORTH_X[2], f - 0.02, CORRIDOR_Z.y), Vector3(xi1, f + 0.01, zi1), kit.mat("tiles"), true)
	kit.span(Vector3(xi0, top - 0.04, zi0), Vector3(xi1, top, zi1), kit.mat("ceiling"))


func _build_partitions() -> void:
	# Mudroom | corridor.
	_iwall_x(MUDROOM_X, zi0, zi1, [(CORRIDOR_Z.x + CORRIDOR_Z.y) * 0.5])
	# Corridor walls with a door into every room.
	_iwall_z(CORRIDOR_Z.x, MUDROOM_X, xi1, [14.3, 20.0, 24.2])
	_iwall_z(CORRIDOR_Z.y, MUDROOM_X, xi1, [14.3, 17.4, 21.2, 24.6])
	# Cross walls: common | kitchen (with a door) | pantry; the north rooms.
	_iwall_x(SOUTH_X[0], zi0, CORRIDOR_Z.x, [-1.6])
	_iwall_x(SOUTH_X[1], zi0, CORRIDOR_Z.x, [])
	for x: float in NORTH_X:
		_iwall_x(x, CORRIDOR_Z.y, zi1, [])


## Interior wall across z at x from z0 to z1 with doorways centred at `doors`.
func _iwall_x(x: float, z0: float, z1: float, doors: Array) -> void:
	_iwall(Vector3(x, 0, z0), Vector3(x, 0, z1), doors)


func _iwall_z(z: float, x0: float, x1: float, doors: Array) -> void:
	_iwall(Vector3(x0, 0, z), Vector3(x1, 0, z), doors)


func _iwall(a: Vector3, b: Vector3, doors: Array) -> void:
	var along_x: bool = absf(b.x - a.x) > 0.01
	var lo: float = a.x if along_x else a.z
	var hi: float = b.x if along_x else b.z
	var top: float = FLOOR + WALL
	var pieces: Array = []
	var s: float = lo
	var sorted: Array = doors.duplicate()
	sorted.sort()
	for d: float in sorted:
		pieces.append([s, d - DOOR_W * 0.5, FLOOR, top])
		pieces.append([d - DOOR_W * 0.5, d + DOOR_W * 0.5, FLOOR + DOOR_H, top])
		_inner_door(a, along_x, d)
		s = d + DOOR_W * 0.5
	pieces.append([s, hi, FLOOR, top])
	for p: Array in pieces:
		if p[1] - p[0] < 0.01:
			continue
		var c0: Vector3
		var c1: Vector3
		if along_x:
			c0 = Vector3(p[0], p[2], a.z - T_IN * 0.5)
			c1 = Vector3(p[1], p[3], a.z + T_IN * 0.5)
			kit.span(c0, c1, kit.mat("plaster"), true)
			for side: float in [-1.0, 1.0]:
				var fz: float = a.z + side * (T_IN * 0.5 + 0.005)
				_lining(Vector3(p[0], p[2], fz), Vector3(p[1], p[3], fz), Vector3(0, 0, side))
		else:
			c0 = Vector3(a.x - T_IN * 0.5, p[2], p[0])
			c1 = Vector3(a.x + T_IN * 0.5, p[3], p[1])
			kit.span(c0, c1, kit.mat("plaster"), true)
			for side: float in [-1.0, 1.0]:
				var fx: float = a.x + side * (T_IN * 0.5 + 0.005)
				_lining(Vector3(fx, p[2], p[0]), Vector3(fx, p[3], p[1]), Vector3(side, 0, 0))


## Frame and a wooden door leaf standing open in an inner doorway at `d`.
func _inner_door(a: Vector3, along_x: bool, d: float) -> void:
	var base: Vector3 = Vector3(d, FLOOR, a.z) if along_x else Vector3(a.x, FLOOR, d)
	var along: Vector3 = Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var across: Vector3 = Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var depth: Vector3 = across * (T_IN + 0.04)
	var frame: Material = kit.mat("white_trim")
	kit.box(along * (DOOR_W + 0.14) + depth + Vector3(0, 0.08, 0), base + Vector3(0, DOOR_H + 0.04, 0), frame)
	for s: float in [-0.5, 0.5]:
		kit.box(along * 0.07 + depth + Vector3(0, DOOR_H, 0), base + along * (DOOR_W * s) + Vector3(0, DOOR_H * 0.5, 0), frame)
	# Doors open into the rooms, away from the corridor.
	var push: Vector3 = across
	if along_x and a.z >= CORRIDOR_Z.y - 0.01:
		push = -across
	_leaf(base, DOOR_W, push, kit.mat("door_paint"), 0.045, 85.0)


# --- Rooms ----------------------------------------------------------------------

func _ceiling_lamp(at: Vector2, energy: float, shadow: bool) -> void:
	var y: float = FLOOR + WALL
	var shade := kit.cylinder(0.22, 0.12, Vector3(at.x, y - 0.32, at.y), kit.mat("green_metal"), Vector3.UP, false, 0.07)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.rod(Vector3(at.x, y - 0.26, at.y), Vector3(at.x, y, at.y), 0.008, kit.mat("cable"))
	var bulb := kit.box(Vector3(0.08, 0.1, 0.08), Vector3(at.x, y - 0.4, at.y), kit.emissive("bulb", WARM, 8.0))
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l: OmniLight3D = kit.omni(Vector3(at.x, y - 0.5, at.y), WARM, energy, 7.0, shadow)
	l.light_size = 0.08


func _tube_lamp(at: Vector2, energy: float) -> void:
	var y: float = FLOOR + WALL - 0.04
	kit.prop("mounted_fluorescent_lights", Vector3(at.x, y, at.y), 0.0, false, 1.0, true).rotation_degrees = Vector3(180.0, 0.0, 0.0)
	kit.omni(Vector3(at.x, y - 0.3, at.y), TUBE, energy, 7.0)


func _stove_pos() -> Vector3:
	return Vector3(COMMON.position.x + 0.75, FLOOR, COMMON.position.y + 0.75)


func _build_mudroom() -> void:
	var f: float = FLOOR
	var mx: float = xi0 + 0.3
	# Bench, boots, coats on hooks, a box of mittens; the first heat after the cold.
	kit.span(Vector3(mx - 0.2, f + 0.42, 4.6), Vector3(mx + 0.25, f + 0.47, 7.5), kit.mat("planks"), true)
	for z: float in [4.8, 7.3]:
		kit.box(Vector3(0.05, 0.42, 0.4), Vector3(mx, f + 0.21, z), kit.mat("planks"))
	kit.prop("rubber_boots", Vector3(mx + 0.25, f + 0.01, 5.3), 90.0)
	kit.prop("rubber_boots", Vector3(mx + 0.3, f + 0.01, 6.5), 80.0)
	for i: int in 5:
		var hz: float = 4.8 + i * 0.55
		kit.box(Vector3(0.12, 0.03, 0.03), Vector3(xi0 + 0.06, f + 1.8, hz), kit.mat("steel"))
		kit.box(Vector3(0.2, 0.95, 0.48), Vector3(xi0 + 0.16, f + 1.32, hz), kit.mat("parka" if i % 2 == 0 else "fabric"), false, Vector3(0, 0, 4.0 * (i % 2 * 2 - 1)))
	kit.box(Vector3(0.08, 0.06, 3.0), Vector3(xi0 + 0.04, f + 1.82, 6.0), kit.mat("planks"))
	kit.prop("metal_jerrycan", Vector3(MUDROOM_X - 0.4, f + 0.01, -2.4), 0.0)
	kit.prop("wooden_bucket_01", Vector3(MUDROOM_X - 0.4, f + 0.01, -1.6), 0.0)
	kit.prop("plastic_crate_01", Vector3(xi0 + 0.3, f + 0.01, -2.3), 15.0)
	# Drying rack over a radiator by the corridor door.
	kit.span(Vector3(MUDROOM_X - 0.12, f + 0.15, 0.3), Vector3(MUDROOM_X - 0.06, f + 0.75, 1.6), kit.mat("painted_metal"))
	for i: int in 4:
		kit.rod(Vector3(MUDROOM_X - 0.5, f + 1.6 + i * 0.12, -0.6), Vector3(MUDROOM_X - 0.5, f + 1.6 + i * 0.12, 1.4), 0.008, kit.mat("steel"))
	kit.prop("wall_clock", Vector3(MUDROOM_X - 0.07, f + 2.35, -0.6), -90.0, false, 1.0, true)
	kit.omni(Vector3((xi0 + MUDROOM_X) * 0.5, f + 2.6, 2.5), TUBE, 0.6, 6.0)
	kit.prop("mounted_fluorescent_lights", Vector3((xi0 + MUDROOM_X) * 0.5, f + WALL - 0.04, 2.5), 90.0, false, 1.0, true).rotation_degrees = Vector3(180.0, 90.0, 0.0)
	kit.stencil("ЗАЧИНЯЙ ДВЕРІ — ТЕПЛО НЕ КУПИШ", Vector3(xi0 + 0.02, f + 2.45, 3.2), 90.0, 28, Color(0.15, 0.12, 0.1))


func _build_corridor() -> void:
	var f: float = FLOOR
	var zc: float = (CORRIDOR_Z.x + CORRIDOR_Z.y) * 0.5
	for x: float in [16.0, 21.0, 25.5]:
		_tube_lamp(Vector2(x, zc), 0.7)
	# Electrical panel, fire extinguisher, a notice board, a heating pipe.
	kit.prop("power_box_01", Vector3(14.9, f + 1.55, CORRIDOR_Z.y - T_IN * 0.5 - 0.02), 180.0, false, 1.0, true)
	var ext := Vector3(19.0, f, CORRIDOR_Z.x + T_IN * 0.5 + 0.12)
	kit.cylinder(0.08, 0.5, ext + Vector3(0, 0.55, 0), kit.mat("red"))
	kit.cylinder(0.02, 0.12, ext + Vector3(0, 0.86, 0), kit.mat("black"))
	kit.span(Vector3(22.2, f + 1.3, CORRIDOR_Z.x + T_IN * 0.5 + 0.01), Vector3(23.2, f + 2.0, CORRIDOR_Z.x + T_IN * 0.5 + 0.03), kit.mat("cork"))
	for i: int in 4:
		kit.box(Vector3(0.2, 0.28, 0.005), Vector3(22.4 + i * 0.22, f + 1.65 + (i % 2) * 0.1, CORRIDOR_Z.x + T_IN * 0.5 + 0.035), kit.mat("paper"), false, Vector3(0, 0, (i * 7) % 9 - 4.0))
	kit.cylinder(0.035, xi1 - MUDROOM_X, Vector3((MUDROOM_X + xi1) * 0.5, f + 0.2, CORRIDOR_Z.y - T_IN * 0.5 - 0.06), kit.mat("painted_metal"), Vector3.RIGHT)


func _build_common_room() -> void:
	var f: float = FLOOR
	var r: Rect2 = COMMON
	# Barrel stove on a steel sheet in the corner, firewood, a kettle.
	var s: Vector3 = _stove_pos()
	kit.span(s + Vector3(-0.7, 0.0, -0.6), s + Vector3(0.7, 0.03, 0.7), kit.mat("tread_plate"))
	kit.prop("barrel_stove", s + Vector3(0, 0.03, 0), 20.0, true)
	kit.prop("pot_enamel_01", s + Vector3(0.05, 0.9, 0.0), 0.0)
	kit.cylinder(0.11, WALL - 0.88, s + Vector3(0, 0.88 + (WALL - 0.88) * 0.5, 0), kit.mat("dark_steel"))
	stove_light = kit.omni(s + Vector3(0.25, 0.45, 0.45), Color(1.0, 0.5, 0.2), 1.8, 6.0, true)
	for i: int in 8:
		kit.cylinder(0.065, 0.55, s + Vector3(1.0 + (i % 4) * 0.14, 0.08 + (i / 4) * 0.13, -0.3), kit.mat("firewood"), Vector3.BACK)
	# Map table with this region's map, chairs, the chess set.
	var t := Vector3(16.6, f, -0.4)
	kit.span(t + Vector3(-1.0, 0.76, -0.6), t + Vector3(1.0, 0.8, 0.6), kit.mat("planks"), true)
	for lx: float in [-0.9, 0.9]:
		for lz: float in [-0.5, 0.5]:
			kit.box(Vector3(0.06, 0.76, 0.06), t + Vector3(lx, 0.38, lz), kit.mat("planks"), true)
	var map := kit.box(Vector3(1.2, 0.004, 0.8), t + Vector3(-0.2, 0.803, 0.0), station._map_material())
	map.name = "RegionMap"
	kit.box(Vector3(0.3, 0.003, 0.21), t + Vector3(0.65, 0.803, -0.2), kit.mat("paper"), false, Vector3(0, 14, 0))
	kit.prop("binoculars", t + Vector3(0.6, 0.8, 0.3), 30.0)
	kit.prop("vintage_oil_lamp", t + Vector3(0.75, 0.8, -0.35), 0.0)
	chair(t + Vector3(-0.3, 0.0, -0.95), 0.0)
	chair(t + Vector3(0.4, 0.0, 0.95), 180.0)
	chair(t + Vector3(-1.35, 0.0, 0.1), 90.0)
	chair(t + Vector3(1.35, 0.0, -0.1), -90.0)
	# A small side table by the window with the chess set mid-game.
	var c := Vector3(18.6, f, -2.2)
	kit.span(c + Vector3(-0.35, 0.68, -0.35), c + Vector3(0.35, 0.72, 0.35), kit.mat("planks"), true)
	kit.box(Vector3(0.08, 0.68, 0.08), c + Vector3(0, 0.34, 0), kit.mat("planks"))
	kit.prop("chess_set", c + Vector3(0, 0.72, 0), 12.0)
	kit.prop("wooden_stool_01", c + Vector3(0.0, 0.0, 0.6), 0.0, true)
	# Bookshelf on the corridor wall, convoy board beside it.
	kit.prop("wooden_bookshelf_worn", Vector3(17.9, f, CORRIDOR_Z.x - T_IN * 0.5 - 0.3), 180.0, true)
	var bz: float = CORRIDOR_Z.x - T_IN * 0.5 - 0.02
	kit.span(Vector3(15.2, f + 1.3, bz - 0.02), Vector3(16.9, f + 2.4, bz), kit.mat("blackboard"))
	var crews: Array[String] = ["КОНВОЙ 12 — Мороз", "КОНВОЙ 14 — Ткач", "КОНВОЙ 15 — Левченко", "КОНВОЙ 19 — Бондар", "КОНВОЙ 21 — ?"]
	kit.stencil("ВИХОДИ НА ТРАСУ", Vector3(16.05, f + 2.28, bz - 0.025), 180.0, 30, Color(0.85, 0.82, 0.7))
	for i: int in crews.size():
		kit.stencil(crews[i], Vector3(16.05, f + 2.12 - i * 0.16, bz - 0.025), 180.0, 26, Color(0.85, 0.82, 0.7))
	_ceiling_lamp(Vector2(t.x, t.z), 1.4, true)


func chair(at: Vector3, yaw: float) -> void:
	kit.prop("painted_wooden_chair_01", at, yaw, true)


func _build_kitchen() -> void:
	var f: float = FLOOR
	var x0: float = SOUTH_X[0] + T_IN * 0.5
	var x1: float = SOUTH_X[1] - T_IN * 0.5
	# Cooker, cupboard and shelves on the east wall; a table with stools.
	kit.prop("electric_stove", Vector3(x1 - 0.35, f, 0.9), -90.0, true)
	kit.prop("vintage_electric_kettle", Vector3(x1 - 0.35, f + 0.86, 1.05), -60.0)
	kit.prop("painted_wooden_cabinet", Vector3(x1 - 0.32, f, -1.6), -90.0, true)
	kit.prop("metal_jug", Vector3(x1 - 0.3, f + 1.18, -1.9), 0.0)
	kit.prop("painted_wooden_shelves", Vector3(x1 - 0.2, f + 1.3, -0.25), -90.0)
	var t := Vector3((x0 + x1) * 0.5 - 0.3, f, -0.9)
	kit.span(t + Vector3(-0.6, 0.74, -0.45), t + Vector3(0.6, 0.78, 0.45), kit.mat("oilcloth"), true)
	for lx: float in [-0.55, 0.55]:
		for lz: float in [-0.4, 0.4]:
			kit.box(Vector3(0.05, 0.74, 0.05), t + Vector3(lx, 0.37, lz), kit.mat("painted_metal"))
	kit.prop("russian_food_cans_01", t + Vector3(0.2, 0.78, 0.1), 0.0)
	kit.prop("wooden_stool_01", t + Vector3(-0.3, 0.0, -0.7), 10.0, true)
	kit.prop("wooden_stool_01", t + Vector3(0.35, 0.0, 0.75), -20.0, true)
	# Sink with a water tank above it by the corridor wall.
	var sk := Vector3(x0 + 0.5, f, CORRIDOR_Z.x - T_IN * 0.5 - 0.35)
	kit.span(sk + Vector3(-0.45, 0.0, -0.3), sk + Vector3(0.45, 0.85, 0.3), kit.mat("painted_metal"), true)
	kit.span(sk + Vector3(-0.35, 0.86, -0.22), sk + Vector3(0.35, 0.88, 0.22), kit.mat("steel"))
	kit.cylinder(0.22, 0.6, sk + Vector3(0, 1.75, 0.08), kit.mat("painted_metal"))
	kit.rod(sk + Vector3(0, 1.45, 0.08), sk + Vector3(0, 1.05, -0.05), 0.012, kit.mat("steel"))
	_tube_lamp(Vector2((x0 + x1) * 0.5, -0.4), 0.9)


func _build_pantry() -> void:
	var f: float = FLOOR
	var x0: float = SOUTH_X[1] + T_IN * 0.5
	kit.prop("worn_metal_rack", Vector3(x0 + 0.35, f, -1.4), 90.0, true)
	kit.prop("steel_frame_shelves_01", Vector3(xi1 - 0.3, f, -1.2), -90.0, true, 0.1)
	for i: int in 3:
		kit.prop("cardboard_box_01", Vector3(x0 + 0.35, f + 0.62 + (i % 2) * 0.66, -1.9 + i * 0.5), 90.0 + i * 5.0)
	kit.prop("long_life_food", Vector3(x0 + 0.35, f + 1.33, -1.0), 90.0)
	kit.prop("medical_box", Vector3(xi1 - 0.3, f + 1.06, -1.6), -90.0)
	kit.prop("plastic_crate_01", Vector3(25.2, f, 1.2), 0.0, true)
	kit.prop("plastic_crate_01", Vector3(25.2, f + 0.27, 1.2), 8.0)
	kit.prop("wooden_military_crate", Vector3(25.4, f, -2.3), 0.0, true)
	kit.prop("propane_tank", Vector3(xi1 - 0.3, f, 1.4), 0.0, true)
	for i: int in 3:
		kit.box(Vector3(0.45, 0.18, 0.7), Vector3(24.3 + i * 0.05, f + 0.09 + i * 0.18, 1.3), kit.mat("sack"), false, Vector3(0, i * 9.0, 0))
	kit.omni(Vector3(25.1, f + 2.6, -0.4), WARM, 0.45, 4.5)
	kit.box(Vector3(0.08, 0.1, 0.08), Vector3(25.1, f + WALL - 0.2, -0.4), kit.emissive("bulb", WARM, 8.0))


func _build_radio_room() -> void:
	var f: float = FLOOR
	var x0: float = MUDROOM_X + T_IN * 0.5
	var x1: float = NORTH_X[0] - T_IN * 0.5
	var dz: float = zi1 - 0.5
	kit.prop("metal_office_desk", Vector3((x0 + x1) * 0.5, f, dz), 180.0, true)
	kit.prop("vintage_radio_transceiver", Vector3((x0 + x1) * 0.5 - 0.3, f + 0.79, dz + 0.05), 180.0)
	kit.prop("retro_multimeter", Vector3((x0 + x1) * 0.5 + 0.5, f + 0.79, dz + 0.1), 200.0)
	kit.prop("clipboard", Vector3((x0 + x1) * 0.5 + 0.2, f + 0.79, dz - 0.2), 170.0)
	chair(Vector3((x0 + x1) * 0.5 - 0.2, f, dz - 0.8), 10.0)
	kit.prop("drawer_cabinet", Vector3(x0 + 0.3, f, 5.0), 90.0, true)
	kit.prop("wall_clock", Vector3((x0 + x1) * 0.5, f + 2.4, zi1 - 0.03), 180.0, false, 1.0, true)
	# Headphones and a call log; the radio dial glows.
	kit.box(Vector3(0.3, 0.003, 0.4), Vector3((x0 + x1) * 0.5 + 0.55, f + 0.792, dz - 0.25), kit.mat("paper"), false, Vector3(0, -8, 0))
	kit.omni(Vector3((x0 + x1) * 0.5 - 0.3, f + 1.2, dz - 0.35), Color(1.0, 0.78, 0.45), 0.5, 2.5)
	_ceiling_lamp(Vector2((x0 + x1) * 0.5, 5.6), 0.9, false)
	# Door plaque on the corridor side.
	var pz: float = CORRIDOR_Z.y - T_IN * 0.5 - 0.015
	kit.span(Vector3(13.95, f + 2.17, pz - 0.01), Vector3(14.65, f + 2.33, pz), kit.mat("white_trim"))
	kit.stencil("РАДІОРУБКА", Vector3(14.3, f + 2.25, pz - 0.012), 180.0, 20, Color(0.1, 0.08, 0.06))


func _build_bunk_rooms() -> void:
	var f: float = FLOOR
	var rooms: Array = [Vector2(NORTH_X[0], NORTH_X[1]), Vector2(NORTH_X[1], NORTH_X[2])]
	for i: int in rooms.size():
		var r: Vector2 = rooms[i]
		var x0: float = r.x + T_IN * 0.5
		var x1: float = r.y - T_IN * 0.5
		for bx: float in [x0 + 0.5, x1 - 0.5]:
			kit.prop("old_bed_frame", Vector3(bx, f, zi1 - 1.05), 0.0, true)
			kit.span(Vector3(bx - 0.38, f + 0.5, zi1 - 1.9), Vector3(bx + 0.38, f + 0.62, zi1 - 0.2), kit.mat("blanket" if (i + int(bx)) % 2 == 0 else "blanket_grey"))
			kit.span(Vector3(bx - 0.3, f + 0.62, zi1 - 0.55), Vector3(bx + 0.3, f + 0.72, zi1 - 0.22), kit.mat("pillow"))
		kit.prop("painted_wooden_nightstand", Vector3((x0 + x1) * 0.5, f, zi1 - 0.35), 180.0, true)
		kit.prop("vintage_oil_lamp" if i == 0 else "metal_jug", Vector3((x0 + x1) * 0.5, f + 0.62, zi1 - 0.35), 0.0)
		kit.prop("drawer_cabinet" if i == 1 else "wooden_stool_01", Vector3(x1 - 0.3, f, CORRIDOR_Z.y + 1.0), -90.0, true)
		kit.prop("rubber_boots", Vector3(x0 + 0.5, f, CORRIDOR_Z.y + 1.4), 0.0)
		_ceiling_lamp(Vector2((x0 + x1) * 0.5, 5.4), 0.7, false)


func _build_washroom() -> void:
	var f: float = FLOOR
	var x0: float = NORTH_X[2] + T_IN * 0.5
	# Washbasin under a mirror, a boiler, a bucket and a towel on a rail.
	var b := Vector3((x0 + xi1) * 0.5, f, zi1 - 0.3)
	kit.span(b + Vector3(-0.3, 0.78, -0.22), b + Vector3(0.3, 0.86, 0.12), kit.mat("enamel"), true)
	kit.box(Vector3(0.06, 0.78, 0.06), b + Vector3(0, 0.39, -0.05), kit.mat("steel"))
	kit.box(Vector3(0.45, 0.55, 0.01), b + Vector3(0, 1.45, 0.14), kit.mat("mirror"))
	kit.rod(b + Vector3(-0.05, 0.86, 0.08), b + Vector3(-0.05, 1.0, 0.0), 0.01, kit.mat("steel"))
	kit.cylinder(0.25, 0.8, Vector3(xi1 - 0.3, f + 1.9, CORRIDOR_Z.y + 1.1), kit.mat("enamel"))
	kit.prop("wooden_bucket_01", Vector3(xi1 - 0.35, f, CORRIDOR_Z.y + 0.6), 0.0)
	kit.rod(Vector3(x0 + 0.08, f + 1.3, 5.0), Vector3(x0 + 0.08, f + 1.3, 6.0), 0.012, kit.mat("steel"))
	kit.box(Vector3(0.03, 0.6, 0.45), Vector3(x0 + 0.1, f + 1.0, 5.5), kit.mat("towel"))
	_ceiling_lamp(Vector2((x0 + xi1) * 0.5, 5.6), 0.6, false)
