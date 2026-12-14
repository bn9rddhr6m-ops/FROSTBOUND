class_name PolarStation
extends Node3D
## Polar station «Норд-7» at a region's entry: where a run starts.
##
## An arched vehicle garage the Mammoth stands in, a living house on piles
## joined to it by a short gallery, a diesel power house, a weather site, a
## guyed radio mast and the fuel store with its drums. Built in code from
## photo-scanned materials and scanned props (Poly Haven, CC0) by StationKit.
##
## Local frame: origin = the region's entry node on the ground, the road leaves
## towards -Z through the garage gate, the crawler starts at the origin.
## This is the scenery; spawning in the house and the gate levers come next.

## Arched garage: x across, z along the crawler.
const GARAGE_X: float = 8.0
const GARAGE_Z: Vector2 = Vector2(-14.0, 20.0)
const KNEE: float = 2.2
const ARCH_R: float = 8.0
const GATE_HALF: float = 4.5
const GATE_H: float = 7.2
const PIT: Rect2 = Rect2(-0.6, -9.0, 1.2, 18.0)
const PIT_DEPTH: float = 1.4
## Living house on piles east of the garage; floor top and wall height.
const HOUSE: Rect2 = Rect2(11.0, -3.0, 14.0, 11.0)
const HOUSE_FLOOR: float = 1.3
const HOUSE_WALL: float = 3.0
const WALL_T: float = 0.25
## Rooms inside the house (x ranges): mudroom, common room, bunk room.
const MUDROOM_X: Vector2 = Vector2(11.25, 13.4)
const COMMON_X: Vector2 = Vector2(13.4, 20.6)
## Where the crew will wake up (next step): the common room floor.
const SPAWN_ROOM: Rect2 = Rect2(14.0, -2.2, 6.0, 9.0)
## Gallery between the garage side door and the house.
const GALLERY_Z: Vector2 = Vector2(2.0, 4.4)
const POWER_HOUSE: Rect2 = Rect2(-24.0, 6.0, 8.0, 7.0)
const WEATHER_SITE: Rect2 = Rect2(-38.0, -44.0, 14.0, 14.0)
const MAST_POS: Vector3 = Vector3(-16.0, 0.0, 34.0)
const MAST_HEIGHT: float = 28.0
const TANKS_POS: Vector3 = Vector3(33.0, 0.0, -12.0)
const DRUMS_POS: Vector3 = Vector3(18.0, 0.0, -22.0)
const NAME: String = "НОРД-7"

const SODIUM: Color = Color(1.0, 0.64, 0.32)
const WARM: Color = Color(1.0, 0.74, 0.48)
const COLD_LED: Color = Color(0.85, 0.92, 1.0)

var kit: StationKit
var _world: RegionWorld
var _time: float = 0.0
var _stove_light: OmniLight3D
var _blinkers: Array[Node3D] = []


## Builds the station at `at` (ground point of the entry node) under parent.
static func build(parent: Node3D, at: Vector3, world: RegionWorld) -> PolarStation:
	var station := PolarStation.new()
	station.name = "PolarStation"
	station.position = at
	station._world = world
	parent.add_child(station)
	station._build()
	print("[station] %s built at %s lights=%d colliders=%d" % [NAME, at.snapped(Vector3.ONE * 0.1),
		station.find_children("*", "Light3D", true, false).size(), station.kit.body.get_child_count()])
	return station


func _process(delta: float) -> void:
	_time += delta
	if _stove_light != null:
		var f: float = 0.82 + 0.1 * sin(_time * 7.3) + 0.06 * sin(_time * 13.1 + 1.7) + 0.05 * sin(_time * 2.3)
		_stove_light.light_energy = 1.8 * f
	var on: bool = fmod(_time, 1.8) < 0.3
	for b: Node3D in _blinkers:
		b.visible = on


## Ground height under a local x/z (the pad is flat, the weather site and the
## mast anchors may sit on its shoulder).
func ground_at(x: float, z: float) -> float:
	if _world == null:
		return 0.0
	return _world.height_at(position + Vector3(x, 0.0, z)) - position.y


func _build() -> void:
	kit = StationKit.new(self, Crawler.WORLD_LAYER, ground_at)
	_build_garage()
	_build_garage_interior()
	_build_gallery()
	_build_house()
	_build_house_interior()
	_build_power_house()
	_build_weather_site()
	_build_mast()
	_build_fuel_store()
	_build_power_lines()
	_build_yard_lights()
	_build_signs()
	_build_snow()


# --- Garage -------------------------------------------------------------------

func _arch_h(x: float) -> float:
	return KNEE + sqrt(maxf(0.0, ARCH_R * ARCH_R - x * x))


func _build_garage() -> void:
	var z0: float = GARAGE_Z.x
	var z1: float = GARAGE_Z.y
	# Knee walls on a concrete plinth, then the corrugated arch.
	# The east wall has the doorway to the gallery.
	var door := Vector2(GALLERY_Z.x + 0.4, GALLERY_Z.y - 0.4)
	for side: float in [-1.0, 1.0]:
		var runs: Array = [Vector2(z0, z1)] if side < 0.0 else [Vector2(z0, door.x), Vector2(door.y, z1)]
		for run: Vector2 in runs:
			kit.span(Vector3(side * GARAGE_X - 0.15, -0.3, run.x), Vector3(side * GARAGE_X + 0.15, 0.35, run.y), kit.mat("concrete"), true)
			kit.span(Vector3(side * GARAGE_X - 0.06, 0.35, run.x), Vector3(side * GARAGE_X + 0.06, KNEE, run.y), kit.mat("corrugated"), true)
	kit.span(Vector3(GARAGE_X - 0.06, 2.1, door.x), Vector3(GARAGE_X + 0.06, KNEE, door.y), kit.mat("corrugated"))
	_arch_shell(z0, z1)
	# Ribs every 4 m: the arch frame seen from inside.
	var z: float = z0 + 0.3
	while z < z1:
		_arch_rib(z)
		z += 4.0
	_arch_rib(z1 - 0.3)
	# Gable walls of vertical corrugated strips under the arch.
	_gable(z0, true)
	_gable(z1, false)
	_build_gate()
	# Floor slab with the inspection pit.
	var c: Material = kit.mat("concrete")
	var px0: float = PIT.position.x
	var px1: float = PIT.end.x
	var pz0: float = PIT.position.y
	var pz1: float = PIT.end.y
	var top: float = 0.02
	kit.span(Vector3(-GARAGE_X, -0.4, z0), Vector3(px0, top, z1), c, true)
	kit.span(Vector3(px1, -0.4, z0), Vector3(GARAGE_X, top, z1), c, true)
	kit.span(Vector3(px0, -0.4, z0), Vector3(px1, top, pz0), c, true)
	kit.span(Vector3(px0, -0.4, pz1), Vector3(px1, top, z1), c, true)
	kit.span(Vector3(px0, -PIT_DEPTH - 0.2, pz0), Vector3(px1, -PIT_DEPTH, pz1), c, true)
	kit.span(Vector3(px0 - 0.15, -PIT_DEPTH, pz0), Vector3(px0, top, pz1), c, true)
	kit.span(Vector3(px1, -PIT_DEPTH, pz0), Vector3(px1 + 0.15, top, pz1), c, true)
	for i: int in 5:
		var y: float = -PIT_DEPTH + (i + 1) * PIT_DEPTH / 6.0
		kit.span(Vector3(px0, -PIT_DEPTH, pz1 - 0.3 * (i + 1)), Vector3(px1, y, pz1 - 0.3 * i), kit.mat("tread_plate"), true)
	# Pit edge: steel angle with hazard paint.
	for i: int in 24:
		var zz: float = pz0 + (pz1 - pz0) * (i + 0.5) / 24.0
		var m: Material = kit.mat("yellow") if i % 2 == 0 else kit.mat("black")
		kit.box(Vector3(0.1, 0.012, (pz1 - pz0) / 24.0), Vector3(px0 - 0.06, top + 0.006, zz), m)
		kit.box(Vector3(0.1, 0.012, (pz1 - pz0) / 24.0), Vector3(px1 + 0.06, top + 0.006, zz), m)
	kit.omni(Vector3(0.0, -PIT_DEPTH + 0.5, 0.0), WARM, 0.5, 5.0)
	# Bay lines and wear: oil under the engine, tracks from the gate.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.12, 0.01, z1 - z0 - 2.0), Vector3(side * 3.6, top + 0.004, (z0 + z1) * 0.5), kit.mat("yellow"))
		kit.stain(Vector3(side * 2.2, top, z0 + 5.0), Vector2(1.1, 10.0), 0.4)
	kit.stain(Vector3(0.0, top, -6.0), Vector2(2.6, 4.0), 0.55)
	kit.stain(Vector3(1.6, top, 8.0), Vector2(1.4, 2.2), 0.45)
	kit.stain(Vector3(-5.5, top, 13.5), Vector2(2.0, 2.0), 0.5)
	kit.stain(Vector3(5.8, top, 16.0), Vector2(1.6, 1.6), 0.4)
	# Apron in front of the gate.
	kit.span(Vector3(-GATE_HALF - 1.5, -0.4, z0 - 5.0), Vector3(GATE_HALF + 1.5, top - 0.01, z0), kit.mat("concrete"), true)


## The arch skin: an outer mesh facing out and an inner one facing in, so the
## lamps inside never light the outside. UVs make corrugations follow the curve.
func _arch_shell(z0: float, z1: float) -> void:
	var m: ORMMaterial3D = (kit.mat("roof") as ORMMaterial3D).duplicate()
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE
	var outer: ArrayMesh = _arch_mesh(z0, z1, ARCH_R, false)
	for mesh: ArrayMesh in [outer, _arch_mesh(z0, z1, ARCH_R - 0.03, true)]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = outer.create_trimesh_shape()
	kit.body.add_child(cs)


func _arch_mesh(z0: float, z1: float, r: float, inward: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 48
	var tile: float = 2.0
	for i: int in n + 1:
		var a: float = PI * float(i) / n
		var nrm := Vector3(cos(a), sin(a), 0.0) * (-1.0 if inward else 1.0)
		for z: float in [z0 - 0.25, z1 + 0.25]:
			st.set_normal(nrm)
			st.set_uv(Vector2(z / tile, a * ARCH_R / tile))
			st.add_vertex(Vector3(cos(a) * r, KNEE + sin(a) * r, z))
	for i: int in n:
		var a0: int = i * 2
		if inward:
			st.add_index(a0); st.add_index(a0 + 2); st.add_index(a0 + 1)
			st.add_index(a0 + 1); st.add_index(a0 + 2); st.add_index(a0 + 3)
		else:
			st.add_index(a0); st.add_index(a0 + 1); st.add_index(a0 + 2)
			st.add_index(a0 + 1); st.add_index(a0 + 3); st.add_index(a0 + 2)
	st.generate_tangents()
	return st.commit()


func _arch_rib(z: float) -> void:
	var r: float = ARCH_R - 0.18
	var n: int = 16
	var prev := Vector3(r, KNEE, z)
	for i: int in range(1, n + 1):
		var a: float = PI * float(i) / n
		var p := Vector3(cos(a) * r, KNEE + sin(a) * r, z)
		kit.beam(prev, p, 0.2, 0.3, kit.mat("painted_metal"))
		prev = p
	for side: float in [-1.0, 1.0]:
		kit.span(Vector3(side * (GARAGE_X - 0.1) - 0.12, 0.35, z - 0.15), Vector3(side * (GARAGE_X - 0.1) + 0.12, KNEE, z + 0.15), kit.mat("painted_metal"))


func _gable(z: float, front: bool) -> void:
	var step: float = 0.25
	var x: float = -ARCH_R
	var out: float = -1.0 if front else 1.0
	while x < ARCH_R - 0.001:
		var cx: float = x + step * 0.5
		var h: float = _arch_h(absf(cx) + step * 0.5) + 0.05
		var bottom: float = 0.0
		if front and absf(cx) < GATE_HALF:
			bottom = GATE_H
		if not front and absf(cx - 4.0) < 0.6:
			bottom = 2.15  # personnel door
		if h > bottom:
			kit.span(Vector3(x, bottom, z - 0.04), Vector3(x + step, h, z + 0.04), kit.mat("corrugated"), true)
		x += step
	# Lintel and posts round the gate; a door in the back wall.
	if front:
		kit.span(Vector3(-GATE_HALF - 0.25, 0.0, z - 0.2), Vector3(-GATE_HALF, GATE_H + 0.3, z + 0.2), kit.mat("painted_metal"), true)
		kit.span(Vector3(GATE_HALF, 0.0, z - 0.2), Vector3(GATE_HALF + 0.25, GATE_H + 0.3, z + 0.2), kit.mat("painted_metal"), true)
		kit.span(Vector3(-GATE_HALF - 0.25, GATE_H, z - 0.2), Vector3(GATE_HALF + 0.25, GATE_H + 0.35, z + 0.2), kit.mat("painted_metal"))
		for side: float in [-1.0, 1.0]:
			for i: int in 8:
				var m: Material = kit.mat("yellow") if i % 2 == 0 else kit.mat("black")
				kit.box(Vector3(0.27, 0.4, 0.02), Vector3(side * (GATE_HALF + 0.125), 0.2 + i * 0.4, z + out * 0.21), m)
	else:
		kit.span(Vector3(3.4, 0.0, z - 0.03), Vector3(4.6, 2.1, z + 0.03), kit.mat("painted_metal"), true)
		kit.box(Vector3(0.04, 0.2, 0.06), Vector3(4.4, 1.05, z + 0.06), kit.mat("steel"))


## Two hinged gate leaves swung open against the apron, snow at their feet.
func _build_gate() -> void:
	var z: float = GARAGE_Z.x
	var w: float = GATE_HALF
	var h: float = GATE_H - 0.1
	for side: float in [-1.0, 1.0]:
		var x: float = side * (GATE_HALF + 0.1)
		# Leaf lies along -Z from the hinge, open ~95 degrees.
		var z_end: float = z - w
		kit.span(Vector3(x - 0.06, 0.05, z_end), Vector3(x + 0.06, h, z), kit.mat("corrugated"), true)
		for y: float in [0.1, h * 0.5, h - 0.1]:
			kit.span(Vector3(x - 0.1, y - 0.08, z_end), Vector3(x + 0.1, y + 0.08, z), kit.mat("painted_metal"))
		kit.span(Vector3(x - 0.1, 0.05, z_end - 0.08), Vector3(x + 0.1, h, z_end + 0.08), kit.mat("painted_metal"))
		kit.span(Vector3(x - 0.1, 0.05, z - 0.08), Vector3(x + 0.1, h, z + 0.08), kit.mat("painted_metal"))
		kit.beam(Vector3(x, 0.2, z_end + 0.1), Vector3(x, h - 0.2, z - 0.1), 0.18, 0.1, kit.mat("painted_metal"))
		for hy: float in [0.8, h - 0.8]:
			kit.cylinder(0.07, 0.3, Vector3(x, hy, z + 0.05), kit.mat("dark_steel"))
		kit.drift(Vector3(x + side * 0.12, 0.0, z_end - 0.3), Vector3.BACK, Vector3(side, 0.0, 0.0), w + 0.3, 0.6, 1.6, true, 40 + int(side))
	kit.stencil("ВЕЗДЕХІДНИЙ БОКС", Vector3(0.0, GATE_H + 1.0, z - 0.1), 180.0, 110, Color(0.9, 0.88, 0.8))
	kit.stencil("1", Vector3(-6.0, 4.5, z - 0.1), 180.0, 520, Color(0.85, 0.65, 0.1))


func _build_garage_interior() -> void:
	# Gantry crane over the workshop end, chains hanging.
	# Its origin is at rail height; rails on posts along both walls.
	kit.prop("overhead_crane", Vector3(0.0, 6.0, 15.8), 0.0, false)
	for side: float in [-1.0, 1.0]:
		kit.span(Vector3(side * 6.2 - 0.15, 5.95, 8.5), Vector3(side * 6.2 + 0.15, 6.25, 19.6), kit.mat("painted_metal"))
		for pz: float in [9.0, 14.0, 19.2]:
			kit.span(Vector3(side * 6.2 - 0.12, 0.02, pz - 0.12), Vector3(side * 6.2 + 0.12, 5.95, pz + 0.12), kit.mat("painted_metal"), true)
	# Workshop along the back wall and the sides.
	kit.prop("steel_frame_shelves_01", Vector3(-4.6, 0.02, 19.4), 180.0, true, 0.1)
	kit.prop("steel_frame_shelves_01", Vector3(-3.4, 0.02, 19.4), 180.0, true, 0.1)
	kit.prop("worn_metal_rack", Vector3(1.0, 0.02, 19.55), 180.0, true)
	kit.prop("old_military_compressor", Vector3(-6.7, 0.02, 15.0), 90.0, true)
	kit.prop("portable_welding_cart", Vector3(-6.5, 0.02, 11.8), 70.0, true)
	kit.prop("tool_cart", Vector3(5.6, 0.02, 11.5), -80.0, true)
	kit.prop("metal_tool_chest", Vector3(7.2, 0.02, 14.2), -90.0, true)
	# Workbench: steel frame, plank top, vice, a jerrycan and a can of bolts.
	var b0 := Vector3(6.9, 0.0, 15.4)
	kit.span(b0 + Vector3(0.0, 0.85, 0.0), b0 + Vector3(0.9, 0.92, 3.2), kit.mat("planks"), true)
	for bz: float in [0.1, 3.1]:
		for bx: float in [0.1, 0.8]:
			kit.box(Vector3(0.06, 0.85, 0.06), b0 + Vector3(bx, 0.425, bz), kit.mat("painted_metal"), true)
	kit.span(b0 + Vector3(0.05, 0.2, 0.05), b0 + Vector3(0.85, 0.24, 3.15), kit.mat("planks"))
	kit.prop("bench_vice_01", b0 + Vector3(0.45, 0.92, 0.6), -90.0)
	kit.prop("metal_jerrycan", b0 + Vector3(0.4, 0.24, 2.4), 10.0)
	kit.prop("propane_tank", b0 + Vector3(0.45, 0.0, -0.4), 30.0, true)
	# Drums, cans, tyres, crates by the walls.
	kit.prop("Barrel_01", Vector3(-7.1, 0.02, -9.0), 0.0, true)
	kit.prop("Barrel_01", Vector3(-7.1, 0.02, -8.35), 40.0, true)
	kit.prop("Barrel_02", Vector3(-6.5, 0.02, -8.7), 80.0, true)
	for i: int in 5:
		kit.prop("metal_jerrycan", Vector3(7.4, 0.02, -7.0 + i * 0.22), -90.0 + i * 4.0)
	for i: int in 3:
		kit.prop("old_tyre", Vector3(-7.45, 0.02 + 0.0, 3.0 + i * 0.7), 90.0 + i * 7.0)
	kit.prop("wooden_military_crate", Vector3(7.0, 0.02, 2.5), 90.0, true)
	kit.prop("wooden_military_crate", Vector3(7.0, 0.02, 4.0), 92.0, true)
	kit.prop("wooden_military_crate", Vector3(7.0, 0.48, 3.2), 87.0, true)
	# Heating register along the west knee wall, cable run on the east one.
	for y: float in [0.5, 0.65]:
		kit.cylinder(0.05, GARAGE_Z.y - GARAGE_Z.x - 2.0, Vector3(-GARAGE_X + 0.3, y, 3.0), kit.mat("painted_metal"), Vector3.BACK)
	kit.cylinder(0.03, GARAGE_Z.y - GARAGE_Z.x - 2.0, Vector3(GARAGE_X - 0.2, 1.9, 3.0), kit.mat("cable"), Vector3.BACK)
	# Sodium lamps hung from the arch.
	for z: float in [-9.0, -1.0, 7.0]:
		for x: float in [-3.5, 3.5]:
			var top: float = _arch_h(absf(x)) - 0.25
			kit.prop("hanging_industrial_lamp", Vector3(x, top, z), 0.0)
			var l: OmniLight3D = kit.omni(Vector3(x, top - 1.5, z), SODIUM, 3.2, 14.0, z == -1.0)
			l.light_size = 0.2
	kit.omni(Vector3(0.0, 6.0, 15.5), SODIUM, 2.5, 12.0, true)
	for z: float in [-12.0, 0.0, 12.0]:
		kit.prop("industrial_wall_lamp", Vector3(GARAGE_X - 0.15, 1.9, z), -90.0)
		kit.omni(Vector3(GARAGE_X - 0.5, 1.8, z), WARM, 0.6, 5.0)
	# Haze: lamps draw soft cones through exhaust.
	var fog := FogVolume.new()
	fog.size = Vector3(GARAGE_X * 2.0, KNEE + ARCH_R, GARAGE_Z.y - GARAGE_Z.x)
	fog.position = Vector3(0.0, (KNEE + ARCH_R) * 0.5, (GARAGE_Z.x + GARAGE_Z.y) * 0.5)
	var fm := FogMaterial.new()
	fm.density = 0.02
	fm.albedo = Color(0.95, 0.88, 0.8)
	fm.height_falloff = 0.08
	fog.material = fm
	add_child(fog)
	kit.room_volume(Vector3(0.0, (KNEE + ARCH_R) * 0.5, (GARAGE_Z.x + GARAGE_Z.y) * 0.5), Vector3(GARAGE_X * 2.0, KNEE + ARCH_R, GARAGE_Z.y - GARAGE_Z.x), Color(0.42, 0.34, 0.26), 0.3)
	kit.stencil("НЕ КУРИТИ", Vector3(-GARAGE_X + 0.08, 1.6, 8.0), 90.0, 90, Color(0.75, 0.1, 0.06))
	kit.stencil("ОГЛЯДОВА ЯМА", Vector3(GARAGE_X - 0.08, 1.5, 0.0), -90.0, 80, Color(0.85, 0.65, 0.1))


# --- Gallery and house --------------------------------------------------------

## Enclosed passage from the garage side door up six steps to the house.
func _build_gallery() -> void:
	var x0: float = GARAGE_X
	var x1: float = HOUSE.position.x
	var z0: float = GALLERY_Z.x
	var z1: float = GALLERY_Z.y
	var roof: float = HOUSE_FLOOR + 2.4
	kit.span(Vector3(x0, -0.2, z0), Vector3(x1, 0.02, z1), kit.mat("tread_plate"), true)
	var steps: int = 6
	for i: int in steps:
		var y: float = HOUSE_FLOOR * float(i + 1) / steps
		kit.span(Vector3(x1 - 0.4 * (steps - i), 0.0, z0 + 0.1), Vector3(x1, y, z1 - 0.1), kit.mat("tread_plate"), true)
	for z: float in [z0, z1]:
		kit.span(Vector3(x0, 0.0, z - 0.08), Vector3(x1, roof, z + 0.08), kit.mat("red_panel"), true)
	kit.span(Vector3(x0 - 0.1, roof, z0 - 0.2), Vector3(x1, roof + 0.15, z1 + 0.2), kit.mat("roof"), true)
	kit.snow_cap(Vector3((x0 + x1) * 0.5, roof + 0.18, (z0 + z1) * 0.5), Vector2(x1 - x0, z1 - z0 + 0.3), 0.18)
	# Door frame into the garage (the arch knee wall has a cut-out).
	kit.span(Vector3(x0 - 0.1, 0.0, z0 + 0.3), Vector3(x0 + 0.1, 2.15, z0 + 0.4), kit.mat("painted_metal"))
	kit.span(Vector3(x0 - 0.1, 0.0, z1 - 0.4), Vector3(x0 + 0.1, 2.15, z1 - 0.3), kit.mat("painted_metal"))
	kit.prop("industrial_wall_lamp", Vector3((x0 + x1) * 0.5, roof - 0.45, z1 - 0.12), 180.0)
	kit.omni(Vector3((x0 + x1) * 0.5, roof - 0.5, (z0 + z1) * 0.5), WARM, 0.8, 4.0)
	kit.room_volume(Vector3((x0 + x1) * 0.5, roof * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, roof, z1 - z0), Color(0.35, 0.3, 0.26), 0.25)


func _build_house() -> void:
	var x0: float = HOUSE.position.x
	var x1: float = HOUSE.end.x
	var z0: float = HOUSE.position.y
	var z1: float = HOUSE.end.y
	var f: float = HOUSE_FLOOR
	var top: float = f + HOUSE_WALL
	# Steel piles with cross bracing: snow blows through under the house.
	var px: float = x0 + 0.4
	while px <= x1 - 0.3:
		for pz: float in [z0 + 0.4, (z0 + z1) * 0.5, z1 - 0.4]:
			kit.cylinder(0.11, f + 0.6, Vector3(px, (f - 0.6) * 0.5, pz), kit.mat("painted_metal"), Vector3.UP, true)
			kit.cylinder(0.2, 0.06, Vector3(px, f - 0.28, pz), kit.mat("painted_metal"))
		px += 2.25
	kit.span(Vector3(x0, f - 0.35, z0), Vector3(x1, f - 0.15, z0 + 0.2), kit.mat("painted_metal"))
	kit.span(Vector3(x0, f - 0.35, z1 - 0.2), Vector3(x1, f - 0.15, z1), kit.mat("painted_metal"))
	# Floor deck.
	kit.span(Vector3(x0, f - 0.15, z0), Vector3(x1, f, z1), kit.mat("planks"), true)
	# Outer walls: red ribbed sandwich panels, openings for windows and doors.
	var wins_south: Array[Vector2] = [Vector2(15.2, 16.6), Vector2(18.0, 19.4), Vector2(22.2, 23.6)]
	var wins_north: Array[Vector2] = [Vector2(16.0, 17.4), Vector2(22.2, 23.6)]
	_wall_z(z0, x0, x1, wins_south, [Vector2(11.7, 12.7)], -1.0)
	_wall_z(z1, x0, x1, wins_north, [], 1.0)
	_wall_x(x0, z0, z1, [GALLERY_Z + Vector2(0.4, -0.4)], -1.0)
	_wall_x(x1, z0, z1, [], 1.0)
	# Gable roof: ridge along x, eaves overhanging; corrugated sheets, snow on top.
	var ridge: float = top + 1.1
	var zc: float = (z0 + z1) * 0.5
	var half: float = (z1 - z0) * 0.5 + 0.5
	var slope_len: float = sqrt(half * half + 1.1 * 1.1)
	var ang: float = rad_to_deg(atan2(1.1, half))
	for side: float in [-1.0, 1.0]:
		var c := Vector3((x0 + x1) * 0.5, top + 0.55 + 0.1, zc + side * half * 0.5)
		kit.box(Vector3(x1 - x0 + 1.0, 0.12, slope_len), c, kit.mat("roof"), true, Vector3(side * ang, 0.0, 0.0))
		var s: MeshInstance3D = kit.snow_cap(c + Vector3(0.0, 0.16, 0.0), Vector2(x1 - x0 + 0.8, slope_len - 0.2), 0.16)
		s.rotation_degrees.x = side * ang
	# Gable triangles in panels.
	for gx: float in [x0, x1]:
		var n: int = 10
		for i: int in n:
			var zz0: float = z0 + (z1 - z0) * float(i) / n
			var zz1: float = z0 + (z1 - z0) * float(i + 1) / n
			var mid: float = (zz0 + zz1) * 0.5
			var h: float = 1.1 * (1.0 - absf(mid - zc) / ((z1 - z0) * 0.5))
			kit.span(Vector3(gx - WALL_T * 0.5, top, zz0), Vector3(gx + WALL_T * 0.5, top + h, zz1), kit.mat("red_panel"))
	# Ceiling inside.
	kit.span(Vector3(x0 + WALL_T, top - 0.05, z0 + WALL_T), Vector3(x1 - WALL_T, top, z1 - WALL_T), kit.mat("plaster"))
	# Porch: tread-plate landing and steps down to the yard at the mudroom door.
	var dx: float = 12.2
	kit.span(Vector3(dx - 1.0, f - 0.1, z0 - 1.6), Vector3(dx + 1.0, f, z0), kit.mat("grate"), true)
	for i: int in 5:
		var y: float = f - 0.1 - (i + 1) * (f - 0.1) / 6.0
		kit.span(Vector3(dx - 0.8, y - 0.06, z0 - 1.6 - 0.3 * (i + 1)), Vector3(dx + 0.8, y, z0 - 1.6 - 0.3 * i), kit.mat("grate"), true)
	for side: float in [-1.0, 1.0]:
		kit.rod(Vector3(dx + side * 0.95, f, z0 - 1.6), Vector3(dx + side * 0.95, f + 1.0, z0 - 1.6), 0.025, kit.mat("painted_metal"))
		kit.rod(Vector3(dx + side * 0.95, f + 1.0, z0 - 1.6), Vector3(dx + side * 0.85, 1.0, z0 - 3.1), 0.025, kit.mat("painted_metal"))
	kit.prop("industrial_wall_lamp", Vector3(dx + 0.9, f + 2.3, z0 - 0.13), 180.0)
	kit.spot(Vector3(dx + 0.9, f + 2.2, z0 - 0.4), Vector3(dx, 0.0, z0 - 3.5), WARM, 2.0, 9.0, 55.0)
	# Stove chimney through the roof, a radiator box and an aerial on the gable.
	kit.cylinder(0.11, 2.2, Vector3(19.6, top + 0.9, -1.4), kit.mat("dark_steel"))
	kit.cylinder(0.18, 0.25, Vector3(19.6, top + 2.05, -1.4), kit.mat("dark_steel"), Vector3.UP, false, 0.12)
	kit.rod(Vector3(x1 - 0.5, ridge, zc), Vector3(x1 - 0.5, ridge + 3.0, zc), 0.025, kit.mat("steel"))


## A wall along x at z with window and door openings (x ranges).
func _wall_z(z: float, x0: float, x1: float, windows: Array[Vector2], doors: Array[Vector2], out: float) -> void:
	var f: float = HOUSE_FLOOR
	var top: float = f + HOUSE_WALL
	var sill: float = f + 0.9
	var head: float = f + 2.1
	var cuts: Array = []
	for w: Vector2 in windows:
		cuts.append([w, sill, head])
	for d: Vector2 in doors:
		cuts.append([d, f, f + 2.1])
	cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	var x: float = x0
	for c: Array in cuts:
		var r: Vector2 = c[0]
		kit.span(Vector3(x, f, z - WALL_T * 0.5), Vector3(r.x, top, z + WALL_T * 0.5), kit.mat("red_panel"), true)
		kit.span(Vector3(r.x, f, z - WALL_T * 0.5), Vector3(r.y, c[1], z + WALL_T * 0.5), kit.mat("red_panel"), true)
		kit.span(Vector3(r.x, c[2], z - WALL_T * 0.5), Vector3(r.y, top, z + WALL_T * 0.5), kit.mat("red_panel"), true)
		if c[1] > f:
			_window(Vector3((r.x + r.y) * 0.5, (sill + head) * 0.5, z), Vector2(r.y - r.x, head - sill), 0.0, out)
		else:
			_door(Vector3((r.x + r.y) * 0.5, f, z), r.y - r.x, 0.0, out)
		x = r.y
	kit.span(Vector3(x, f, z - WALL_T * 0.5), Vector3(x1, top, z + WALL_T * 0.5), kit.mat("red_panel"), true)
	# Inner face: painted walls, green below, cream above.
	var inner: float = z - out * (WALL_T * 0.5 + 0.01)
	kit.span(Vector3(x0 + WALL_T, f, inner - 0.005), Vector3(x1 - WALL_T, f + 1.2, inner + 0.005), kit.mat("wall_paint"))


func _wall_x(x: float, z0: float, z1: float, doors: Array[Vector2], out: float) -> void:
	var f: float = HOUSE_FLOOR
	var top: float = f + HOUSE_WALL
	var z: float = z0
	for d: Vector2 in doors:
		kit.span(Vector3(x - WALL_T * 0.5, f, z), Vector3(x + WALL_T * 0.5, top, d.x), kit.mat("red_panel"), true)
		kit.span(Vector3(x - WALL_T * 0.5, f + 2.1, d.x), Vector3(x + WALL_T * 0.5, top, d.y), kit.mat("red_panel"), true)
		z = d.y
	kit.span(Vector3(x - WALL_T * 0.5, f, z), Vector3(x + WALL_T * 0.5, top, z1), kit.mat("red_panel"), true)


## Window: white frame, cross bar, frosted pane glowing with the room light.
func _window(c: Vector3, size: Vector2, yaw: float, out: float) -> void:
	var t: float = 0.07
	var d: float = WALL_T + 0.04
	var frame: Material = kit.mat("white_trim")
	kit.box(Vector3(size.x + 0.1, t, d), c + Vector3(0, size.y * 0.5, 0), frame)
	kit.box(Vector3(size.x + 0.1, t, d + 0.12), c - Vector3(0, size.y * 0.5, 0), frame)
	kit.box(Vector3(t, size.y, d), c + Vector3(size.x * 0.5, 0, 0), frame)
	kit.box(Vector3(t, size.y, d), c - Vector3(size.x * 0.5, 0, 0), frame)
	kit.box(Vector3(t * 0.6, size.y, d * 0.6), c, frame)
	kit.box(Vector3(size.x, t * 0.6, d * 0.6), c + Vector3(0, size.y * 0.2, 0), frame)
	kit.box(Vector3(size.x, size.y, 0.02), c, kit.emissive("window_glow", Color(1.0, 0.62, 0.32), 0.55))
	# Frost creeping on the outer pane and snow on the sill.
	kit.box(Vector3(size.x - 0.04, size.y - 0.04, 0.01), c + Vector3(0, 0, out * 0.04), kit.mat("frost_glass"))
	kit.snow_cap(c - Vector3(0, size.y * 0.5 - 0.06, -out * 0.08), Vector2(size.x, 0.18), 0.05)


func _door(base: Vector3, width: float, yaw: float, out: float) -> void:
	var frame: Material = kit.mat("white_trim")
	kit.box(Vector3(width + 0.12, 0.08, WALL_T + 0.04), base + Vector3(0, 2.14, 0), frame)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(0.06, 2.1, WALL_T + 0.04), base + Vector3(s * width * 0.5, 1.05, 0), frame)
	# Insulated steel door standing ajar inwards.
	var leaf := kit.box(Vector3(width - 0.1, 2.0, 0.06), Vector3.ZERO, kit.mat("painted_metal"))
	var hinge := base + Vector3(-width * 0.5 + 0.05, 1.02, -out * 0.1)
	leaf.position = hinge + Vector3(cos(deg_to_rad(70.0)) * (width - 0.1) * 0.5, 0.0, -out * sin(deg_to_rad(70.0)) * (width - 0.1) * 0.5)
	leaf.rotation_degrees = Vector3(0.0, out * 70.0, 0.0)


func _build_house_interior() -> void:
	var f: float = HOUSE_FLOOR
	var z0: float = HOUSE.position.y + WALL_T * 0.5
	var z1: float = HOUSE.end.y - WALL_T * 0.5
	# Floors: boards in the mudroom, linoleum in the rooms.
	kit.span(Vector3(MUDROOM_X.x, f, z0), Vector3(MUDROOM_X.y, f + 0.01, z1), kit.mat("floor_boards"))
	kit.span(Vector3(MUDROOM_X.y, f, z0), Vector3(HOUSE.end.x - WALL_T * 0.5, f + 0.01, z1), kit.mat("linoleum"))
	# Partitions with doorways.
	_partition(MUDROOM_X.y, z0, z1, 3.0)
	_partition(COMMON_X.y, z0, z1, 5.6)
	# Mudroom: boots, hooks with coats, a bench, the fire extinguisher.
	var mx: float = MUDROOM_X.x + 0.35
	kit.span(Vector3(mx - 0.2, f + 0.42, 4.6), Vector3(mx + 0.25, f + 0.47, 7.4), kit.mat("planks"), true)
	kit.prop("rubber_boots", Vector3(mx + 0.2, f + 0.01, 5.2), 90.0)
	kit.prop("rubber_boots", Vector3(mx + 0.25, f + 0.01, 6.3), 80.0)
	for i: int in 4:
		var hz: float = 4.8 + i * 0.6
		kit.box(Vector3(0.12, 0.03, 0.03), Vector3(mx - 0.15, f + 1.75, hz), kit.mat("steel"))
		kit.box(Vector3(0.18, 0.9, 0.45), Vector3(mx - 0.05, f + 1.3, hz), kit.mat("fabric"), false, Vector3(0, 0, 4.0 * (i % 2 * 2 - 1)))
	kit.prop("metal_jerrycan", Vector3(MUDROOM_X.y - 0.4, f + 0.01, -1.9), 0.0)
	kit.prop("wall_clock", Vector3(MUDROOM_X.y - 0.14, f + 2.3, 0.0), -90.0)
	kit.omni(Vector3((MUDROOM_X.x + MUDROOM_X.y) * 0.5, f + 2.6, 2.5), COLD_LED, 0.5, 5.0)
	# Common room: stove, map table, radio corner, shelves.
	var sx: float = 19.6
	var sz: float = -1.4
	kit.span(Vector3(sx - 0.7, f + 0.01, sz - 0.7), Vector3(sx + 0.7, f + 0.04, sz + 0.7), kit.mat("tread_plate"))
	kit.prop("barrel_stove", Vector3(sx, f + 0.04, sz), 20.0, true)
	kit.prop("pot_enamel_01", Vector3(sx + 0.05, f + 0.9, sz), 0.0)
	kit.cylinder(0.11, HOUSE_WALL - 0.85, Vector3(sx, f + 0.85 + (HOUSE_WALL - 0.85) * 0.5, sz), kit.mat("dark_steel"))
	_stove_light = kit.omni(Vector3(sx - 0.2, f + 0.45, sz + 0.45), Color(1.0, 0.5, 0.2), 1.8, 6.0, true)
	for i: int in 6:
		kit.cylinder(0.07, 0.6, Vector3(sx - 1.2, f + 0.08 + (i / 3) * 0.14, sz - 0.4 + (i % 3) * 0.15), kit.mat("planks"), Vector3.RIGHT)
	# Map table with this region's map.
	var tx: float = 16.4
	var tz: float = 2.4
	kit.span(Vector3(tx - 1.0, f + 0.76, tz - 0.6), Vector3(tx + 1.0, f + 0.8, tz + 0.6), kit.mat("planks"), true)
	for lx: float in [-0.9, 0.9]:
		for lz: float in [-0.5, 0.5]:
			kit.box(Vector3(0.06, 0.76, 0.06), Vector3(tx + lx, f + 0.38, tz + lz), kit.mat("planks"), true)
	var map := kit.box(Vector3(1.2, 0.004, 0.8), Vector3(tx - 0.2, f + 0.803, tz), _map_material())
	map.name = "RegionMap"
	kit.box(Vector3(0.3, 0.003, 0.21), Vector3(tx + 0.65, f + 0.803, tz - 0.2), kit.mat("paper"), false, Vector3(0, 14, 0))
	kit.prop("binoculars", Vector3(tx + 0.6, f + 0.8, tz + 0.3), 30.0)
	kit.prop("russian_food_cans_01", Vector3(tx + 0.75, f + 0.8, tz - 0.4), 0.0)
	for p: Array in [[Vector3(tx - 0.3, f + 0.01, tz - 0.95), 0.0], [Vector3(tx + 0.4, f + 0.01, tz + 0.95), 180.0], [Vector3(tx - 1.35, f + 0.01, tz + 0.1), 90.0]]:
		kit.prop("painted_wooden_chair_01", p[0], p[1], true)
	kit.omni(Vector3(tx, f + 2.5, tz), WARM, 1.4, 7.0, true)
	kit.cylinder(0.22, 0.12, Vector3(tx, f + 2.72, tz), kit.mat("green_metal"), Vector3.UP, false, 0.07).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.box(Vector3(0.1, 0.1, 0.1), Vector3(tx, f + 2.63, tz), kit.emissive("bulb", WARM, 8.0))
	# Radio corner on the north wall.
	var rz: float = z1 - 0.55
	kit.prop("metal_office_desk", Vector3(18.6, f + 0.01, rz), 180.0, true)
	kit.prop("vintage_radio_transceiver", Vector3(18.4, f + 0.8, rz + 0.05), 180.0)
	kit.prop("painted_wooden_chair_01", Vector3(18.6, f + 0.01, rz - 0.75), 10.0, true)
	kit.omni(Vector3(18.4, f + 1.3, rz - 0.2), Color(1.0, 0.78, 0.45), 0.45, 2.5)
	# Convoy board: crews of the line, half crossed out.
	kit.span(Vector3(14.2, f + 1.3, z1 - 0.04), Vector3(16.0, f + 2.4, z1 - 0.01), kit.mat("black"))
	var crews: Array[String] = ["КОНВОЙ 12 — Мороз", "КОНВОЙ 14 — Ткач", "КОНВОЙ 15 — Левченко", "КОНВОЙ 19 — Бондар", "КОНВОЙ 21 — ?"]
	kit.stencil("ВИХОДИ НА ТРАСУ", Vector3(15.1, f + 2.28, z1 - 0.045), 180.0, 30, Color(0.85, 0.82, 0.7))
	for i: int in crews.size():
		kit.stencil(crews[i], Vector3(15.1, f + 2.12 - i * 0.16, z1 - 0.045), 180.0, 26, Color(0.85, 0.82, 0.7))
	# Bunk room: two beds, a locker.
	kit.prop("old_bed_frame", Vector3(21.6, f + 0.01, 5.8), 0.0, true)
	kit.prop("old_bed_frame", Vector3(23.9, f + 0.01, 5.8), 0.0, true)
	for bx: float in [21.6, 23.9]:
		kit.span(Vector3(bx - 0.4, f + 0.5, 5.0), Vector3(bx + 0.4, f + 0.62, 6.75), kit.mat("blanket"))
	kit.prop("wooden_military_crate", Vector3(23.0, f + 0.01, -2.2), 0.0, true)
	kit.omni(Vector3(22.7, f + 2.5, 2.5), WARM, 0.9, 6.0)
	kit.room_volume(Vector3((HOUSE.position.x + HOUSE.end.x) * 0.5, f + HOUSE_WALL * 0.5, (HOUSE.position.y + HOUSE.end.y) * 0.5), Vector3(HOUSE.size.x, HOUSE_WALL, HOUSE.size.y), Color(0.5, 0.4, 0.3), 0.32)


func _partition(x: float, z0: float, z1: float, door_z: float) -> void:
	var f: float = HOUSE_FLOOR
	var top: float = f + HOUSE_WALL
	kit.span(Vector3(x - 0.06, f, z0), Vector3(x + 0.06, top, door_z - 0.5), kit.mat("plaster"), true)
	kit.span(Vector3(x - 0.06, f, door_z + 0.5), Vector3(x + 0.06, top, z1), kit.mat("plaster"), true)
	kit.span(Vector3(x - 0.06, f + 2.1, door_z - 0.5), Vector3(x + 0.06, top, door_z + 0.5), kit.mat("plaster"))
	for side: float in [-1.0, 1.0]:
		kit.span(Vector3(x - 0.065, f, z0), Vector3(x + 0.065, f + 1.2, door_z - 0.5), kit.mat("wall_paint"))
		kit.span(Vector3(x - 0.065, f, door_z + 0.5), Vector3(x + 0.065, f + 1.2, z1), kit.mat("wall_paint"))


func _map_material() -> Material:
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	if _world == null or DisplayServer.get_name() == "headless":
		m.albedo_color = Color(0.83, 0.8, 0.7)
		return m
	var w: int = 160
	var d: int = 240
	var img := Image.create(w, d, false, Image.FORMAT_RGB8)
	var size_x: float = (_world.width - 1) * _world.cell
	var size_z: float = (_world.depth - 1) * _world.cell
	var mask: Image = _world.terrain.mask
	var paper := Color(0.86, 0.82, 0.7)
	for py: int in d:
		for px: int in w:
			# Map north = the exit (-Z) at the top of the sheet.
			var wx: float = _world.origin.x + (float(px) + 0.5) / w * size_x
			var wz: float = _world.origin.z + (1.0 - (float(py) + 0.5) / d) * size_z
			var h0: float = _world.height_at(Vector3(wx, 0, wz))
			var hx: float = _world.height_at(Vector3(wx + 40.0, 0, wz))
			var hz: float = _world.height_at(Vector3(wx, 0, wz - 40.0))
			var shade: float = clampf(0.75 + (h0 - hx) * 0.012 + (h0 - hz) * 0.008, 0.45, 1.05)
			var c: Color = paper * shade
			var mx: int = clampi(int((wx - _world.origin.x) / _world.cell), 0, mask.get_width() - 1)
			var mz: int = clampi(int((wz - _world.origin.z) / _world.cell), 0, mask.get_height() - 1)
			var mk: Color = mask.get_pixel(mx, mz)
			if mk.g > 0.5:
				c = c.lerp(Color(0.55, 0.65, 0.75), 0.5)
			if mk.r > 0.3:
				c = Color(0.25, 0.22, 0.2)
			img.set_pixel(px, py, c)
	img.generate_mipmaps()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_scale = Vector3(3.0, 2.0, 1.0)
	return m


# --- Power house, weather site, mast --------------------------------------------

func _build_power_house() -> void:
	var r: Rect2 = POWER_HOUSE
	var h: float = 4.2
	kit.span(Vector3(r.position.x - 0.3, -0.3, r.position.y - 0.3), Vector3(r.end.x + 0.3, 0.3, r.end.y + 0.3), kit.mat("concrete"), true)
	kit.span(Vector3(r.position.x, 0.3, r.position.y), Vector3(r.end.x, h, r.end.y), kit.mat("green_metal"), true)
	kit.span(Vector3(r.position.x - 0.3, h, r.position.y - 0.3), Vector3(r.end.x + 0.3, h + 0.2, r.end.y + 0.3), kit.mat("painted_metal"), true)
	kit.snow_cap(Vector3(r.get_center().x, h + 0.25, r.get_center().y), Vector2(r.size.x + 0.4, r.size.y + 0.4), 0.3)
	# Louvres on both long sides, frosted from the warm air.
	for side: float in [r.position.y - 0.02, r.end.y + 0.02]:
		for i: int in 3:
			var lx: float = r.position.x + 1.2 + i * 2.6
			kit.span(Vector3(lx - 0.7, 1.4, side - 0.03), Vector3(lx + 0.7, 2.8, side + 0.03), kit.mat("dark_steel"))
			for k: int in 7:
				kit.box(Vector3(1.4, 0.05, 0.12), Vector3(lx, 1.5 + k * 0.19, side), kit.mat("painted_metal"), false, Vector3(35.0, 0, 0))
	# Two exhaust stacks with soot and smoke.
	for sx: float in [r.position.x + 2.0, r.position.x + 5.0]:
		var p := Vector3(sx, h, r.get_center().y + 1.5)
		kit.cylinder(0.22, 4.0, p + Vector3(0, 2.0, 0), kit.mat("dark_steel"), Vector3.UP, true)
		kit.cylinder(0.3, 0.15, p + Vector3(0, 4.0, 0), kit.mat("black"))
		_smoke(p + Vector3(0, 4.1, 0))
	# Door with a stencil and a lamp over it.
	var door := Vector3(r.end.x + 0.03, 0.3, r.get_center().y)
	kit.span(door + Vector3(-0.02, 0.0, -0.55), door + Vector3(0.05, 2.1, 0.55), kit.mat("painted_metal"))
	kit.stencil("ДЕС", door + Vector3(0.06, 2.6, 0.0), 90.0, 120, Color(0.9, 0.88, 0.8))
	kit.stencil("ОБЕРЕЖНО! НАПРУГА 400 В", door + Vector3(0.06, 1.5, -1.7), 90.0, 26, Color(0.85, 0.65, 0.1))
	kit.prop("industrial_wall_lamp", door + Vector3(0.15, 2.35, 0.9), 90.0)
	kit.omni(door + Vector3(0.6, 2.3, 0.9), WARM, 1.2, 8.0)
	kit.prop("Barrel_02", Vector3(r.end.x + 0.6, 0.02, r.position.y + 0.8), 0.0, true)
	kit.prop("Barrel_01", Vector3(r.end.x + 0.7, 0.02, r.position.y + 1.5), 0.0, true)


func _smoke(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 5.0
	p.position = at
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.3, 1.0, 0.0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0.6, 0.2, 0.0)
	pm.scale_min = 1.0
	pm.scale_max = 2.5
	var curve := CurveTexture.new()
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.3))
	c.add_point(Vector2(1.0, 1.0))
	curve.curve = c
	pm.scale_curve = curve
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.25, 0.25, 0.26, 0.18)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.draw_pass_1 = q
	add_child(p)


func _build_weather_site() -> void:
	var r: Rect2 = WEATHER_SITE
	var g: Callable = ground_at
	# Fence: posts and three wires.
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i: int in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n: int = int(a.distance_to(b) / 2.0)
		for k: int in n + 1:
			var p: Vector2 = a.lerp(b, float(k) / n)
			kit.box(Vector3(0.08, 1.3, 0.08), Vector3(p.x, g.call(p.x, p.y) + 0.55, p.y), kit.mat("planks"))
		for wy: float in [0.4, 0.75, 1.1]:
			kit.rod(Vector3(a.x, g.call(a.x, a.y) + wy, a.y), Vector3(b.x, g.call(b.x, b.y) + wy, b.y), 0.006, kit.mat("steel"))
	# Two louvred instrument screens on legs, door to the north.
	for c: Vector2 in [r.position + Vector2(4.0, 5.0), r.position + Vector2(8.0, 5.0)]:
		var y: float = g.call(c.x, c.y)
		for lx: float in [-0.3, 0.3]:
			for lz: float in [-0.3, 0.3]:
				kit.box(Vector3(0.06, 1.6, 0.06), Vector3(c.x + lx, y + 0.8, c.y + lz), kit.mat("white_trim"))
		kit.box(Vector3(0.7, 0.06, 0.7), Vector3(c.x, y + 1.6, c.y), kit.mat("white_trim"))
		kit.box(Vector3(0.82, 0.06, 0.82), Vector3(c.x, y + 2.48, c.y), kit.mat("white_trim"))
		for k: int in 9:
			var ly: float = y + 1.7 + k * 0.085
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(0.7, 0.07, 0.015), Vector3(c.x, ly, c.y + side * 0.33), kit.mat("white_trim"), false, Vector3(side * 40.0, 0, 0))
				kit.box(Vector3(0.015, 0.07, 0.7), Vector3(c.x + side * 0.33, ly, c.y), kit.mat("white_trim"), false, Vector3(0, 0, side * 40.0))
		kit.snow_cap(Vector3(c.x, y + 2.53, c.y), Vector2(0.75, 0.75), 0.06)
	# Wind mast: vane and cup anemometer.
	var m := r.position + Vector2(11.0, 10.5)
	var my: float = g.call(m.x, m.y)
	kit.cylinder(0.06, 10.0, Vector3(m.x, my + 5.0, m.y), kit.mat("steel"))
	for k: int in 3:
		var a: float = TAU * k / 3.0
		kit.rod(Vector3(m.x, my + 7.0, m.y), Vector3(m.x + cos(a) * 4.0, g.call(m.x + cos(a) * 4.0, m.y + sin(a) * 4.0), m.y + sin(a) * 4.0), 0.006, kit.mat("steel"))
	kit.box(Vector3(1.2, 0.3, 0.02), Vector3(m.x + 0.45, my + 10.1, m.y), kit.mat("white_trim"))
	kit.rod(Vector3(m.x - 0.7, my + 10.1, m.y), Vector3(m.x + 0.2, my + 10.1, m.y), 0.015, kit.mat("steel"))
	kit.cylinder(0.05, 0.2, Vector3(m.x - 0.7, my + 10.1, m.y), kit.mat("dark_steel"), Vector3.RIGHT)
	for k: int in 3:
		var a: float = TAU * k / 3.0 + 0.4
		var tip := Vector3(m.x + cos(a) * 0.3, my + 10.6, m.y + sin(a) * 0.3)
		kit.rod(Vector3(m.x, my + 10.6, m.y), tip, 0.008, kit.mat("steel"))
		kit.cylinder(0.05, 0.08, tip, kit.mat("dark_steel"), Vector3.BACK)
	# Rain gauge with its wind shield, a striped snow stake.
	var rg := r.position + Vector2(3.0, 10.5)
	var ry: float = g.call(rg.x, rg.y)
	kit.cylinder(0.1, 0.45, Vector3(rg.x, ry + 1.55, rg.y), kit.mat("steel"))
	kit.cylinder(0.03, 1.3, Vector3(rg.x, ry + 0.65, rg.y), kit.mat("planks"))
	kit.cylinder(0.32, 0.35, Vector3(rg.x, ry + 1.6, rg.y), kit.mat("dark_steel"), Vector3.UP, false, 0.4, 16).material_override = kit.mat("steel")
	var ss := r.position + Vector2(6.0, 11.5)
	var sy: float = g.call(ss.x, ss.y)
	for k: int in 10:
		kit.box(Vector3(0.06, 0.2, 0.06), Vector3(ss.x, sy + 0.1 + k * 0.2, ss.y), kit.mat("red") if k % 2 == 0 else kit.mat("white_trim"))
	kit.drift(Vector3(r.position.x - 0.3, 0.0, r.position.y), Vector3.BACK, Vector3.LEFT, r.size.y, 0.7, 2.4, true, 61)


func _build_mast() -> void:
	var p: Vector3 = MAST_POS
	var base: float = ground_at(p.x, p.z)
	var w: float = 0.55
	var legs: Array[Vector2] = []
	for k: int in 3:
		var a: float = TAU * k / 3.0
		legs.append(Vector2(cos(a), sin(a)) * w)
	var m: Material = kit.mat("painted_metal")
	kit.span(Vector3(p.x - 1.0, base - 0.3, p.z - 1.0), Vector3(p.x + 1.0, base + 0.25, p.z + 1.0), kit.mat("concrete"), true)
	for k: int in 3:
		var a: Vector2 = legs[k]
		kit.rod(Vector3(p.x + a.x, base, p.z + a.y), Vector3(p.x + a.x, base + MAST_HEIGHT, p.z + a.y), 0.035, m)
	var sec: float = 1.4
	var y: float = 0.0
	while y < MAST_HEIGHT:
		for k: int in 3:
			var a: Vector2 = legs[k]
			var b: Vector2 = legs[(k + 1) % 3]
			kit.rod(Vector3(p.x + a.x, base + y, p.z + a.y), Vector3(p.x + b.x, base + y + sec, p.z + b.y), 0.012, m)
			kit.rod(Vector3(p.x + a.x, base + y + sec, p.z + a.y), Vector3(p.x + b.x, base + y + sec, p.z + b.y), 0.014, m)
		y += sec
	# Guy wires at three levels to three anchors.
	for k: int in 3:
		var a: float = TAU * k / 3.0 + PI / 6.0
		var anchor := Vector2(p.x + cos(a) * 17.0, p.z + sin(a) * 17.0)
		var ay: float = ground_at(anchor.x, anchor.y)
		kit.span(Vector3(anchor.x - 0.6, ay - 0.3, anchor.y - 0.6), Vector3(anchor.x + 0.6, ay + 0.35, anchor.y + 0.6), kit.mat("concrete"), true)
		for level: float in [0.35, 0.65, 0.95]:
			kit.rod(Vector3(p.x + cos(a) * w, base + MAST_HEIGHT * level, p.z + sin(a) * w), Vector3(anchor.x, ay + 0.35, anchor.y), 0.008, kit.mat("steel"))
	# Obstruction lights, a dipole and the long-wire aerial to the house.
	for level: float in [0.5, 1.0]:
		var lp := Vector3(p.x, base + MAST_HEIGHT * level + 0.3, p.z)
		var bulb := kit.box(Vector3(0.22, 0.25, 0.22), lp, kit.emissive("mast_red", Color(1.0, 0.08, 0.04), 30.0))
		var l: OmniLight3D = kit.omni(lp, Color(1.0, 0.1, 0.05), 5.0, 30.0, false, 2000.0)
		_blinkers.append(bulb)
		_blinkers.append(l)
	kit.rod(Vector3(p.x, base + MAST_HEIGHT, p.z), Vector3(p.x, base + MAST_HEIGHT + 4.0, p.z), 0.02, kit.mat("steel"))
	kit.rod(Vector3(p.x - 1.5, base + MAST_HEIGHT - 1.0, p.z), Vector3(p.x + 1.5, base + MAST_HEIGHT - 1.0, p.z), 0.01, kit.mat("steel"))
	kit.cable(Vector3(p.x, base + 18.0, p.z), Vector3(HOUSE.end.x - 0.5, HOUSE_FLOOR + HOUSE_WALL + 4.1, (HOUSE.position.y + HOUSE.end.y) * 0.5), 2.5, 0.006)


# --- Fuel store, power lines, lights, signs, snow ------------------------------

func _build_fuel_store() -> void:
	# Two horizontal tanks on saddles inside a low bund.
	for i: int in 2:
		var c: Vector3 = TANKS_POS + Vector3(i * 3.6, 0.0, 0.0)
		kit.cylinder(1.35, 7.0, c + Vector3(0, 2.0, 0), kit.mat("painted_metal"), Vector3.BACK, true)
		for e: float in [-3.5, 3.5]:
			kit.cylinder(1.35, 0.06, c + Vector3(0, 2.0, e), kit.mat("dark_steel"), Vector3.BACK)
		for sz: float in [-2.4, 2.4]:
			kit.span(c + Vector3(-1.0, 0.0, sz - 0.3), c + Vector3(1.0, 0.9, sz + 0.3), kit.mat("concrete"), true)
		kit.cylinder(0.25, 0.3, c + Vector3(0, 3.45, 1.0), kit.mat("dark_steel"))
		var s: MeshInstance3D = kit.snow_cap(c + Vector3(0, 3.3, 0), Vector2(2.0, 6.8), 0.14)
		s.rotation_degrees = Vector3(0.0, 90.0, 90.0)
		s.scale = Vector3(0.5, 1.0, 1.0)
		kit.stencil("ДП", c + Vector3(0, 2.2, -3.54), 180.0, 200, Color(0.92, 0.9, 0.82))
	var bund := Rect2(TANKS_POS.x - 2.2, TANKS_POS.z - 5.0, 8.0, 10.0)
	for e: Array in [[Vector3(bund.position.x, 0, bund.position.y), Vector3(bund.end.x, 0.6, bund.position.y + 0.3)], [Vector3(bund.position.x, 0, bund.end.y - 0.3), Vector3(bund.end.x, 0.6, bund.end.y)], [Vector3(bund.position.x, 0, bund.position.y), Vector3(bund.position.x + 0.3, 0.6, bund.end.y)], [Vector3(bund.end.x - 0.3, 0, bund.position.y), Vector3(bund.end.x, 0.6, bund.end.y)]]:
		kit.span(e[0], e[1], kit.mat("concrete"), true)
	# Fuel stand by the road with a hose to fill the Mammoth.
	var fs := Vector3(8.5, 0.0, -24.0)
	kit.span(fs + Vector3(-0.4, 0.0, -0.3), fs + Vector3(0.4, 1.7, 0.3), kit.mat("painted_metal"), true)
	kit.box(Vector3(0.5, 0.3, 0.02), fs + Vector3(0, 1.3, -0.31), kit.mat("black"))
	kit.cable(fs + Vector3(-0.4, 1.4, 0.0), fs + Vector3(-1.2, 0.2, -0.2), 0.3, 0.025)
	kit.rod(TANKS_POS + Vector3(-1.5, 0.4, -4.0), fs + Vector3(0.3, 0.3, 0.0), 0.05, kit.mat("painted_metal"))
	# Drum dump: rows lying on beams, some upright, all snowed over.
	var d0: Vector3 = DRUMS_POS
	for row: int in 3:
		kit.span(d0 + Vector3(-0.3, 0.0, row * 2.2 - 0.1), d0 + Vector3(8.0, 0.12, row * 2.2 + 0.1), kit.mat("planks"))
		for layer: int in 2:
			var count: int = 9 - layer
			for k: int in count:
				var drum: Node3D = kit.prop("Barrel_01" if (k + row) % 3 != 0 else "Barrel_02", d0 + Vector3(0.3 + k * 0.86 + layer * 0.43, 0.12 + 0.28 + layer * 0.5, row * 2.2 + 0.44), 0.0)
				drum.rotation_degrees = Vector3(90.0, (k * 37 + row * 11) % 20 - 10.0, 0.0)
		kit.snow_cap(d0 + Vector3(3.8, 1.25, row * 2.2), Vector2(7.6, 0.9), 0.12)
	var body := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(8.0, 1.2, 6.0)
	body.shape = shape
	body.position = d0 + Vector3(3.8, 0.6, 2.4)
	kit.body.add_child(body)
	for k: int in 5:
		kit.prop("Barrel_01", d0 + Vector3(9.0 + (k % 2) * 0.62, 0.0, k * 0.6), k * 33.0, true)


func _build_power_lines() -> void:
	# Wooden poles from the power house round the garage to the house.
	var poles: Array[Vector3] = [Vector3(-14.0, 0, 9.5), Vector3(-11.0, 0, 23.0), Vector3(2.0, 0, 26.0), Vector3(12.0, 0, 15.0)]
	var top: float = 7.5
	var prev: Vector3 = Vector3(POWER_HOUSE.end.x, 3.8, POWER_HOUSE.get_center().y)
	for p: Vector3 in poles:
		var y: float = ground_at(p.x, p.z)
		kit.cylinder(0.14, top + 1.0, Vector3(p.x, y + top * 0.5, p.z), kit.mat("planks"), Vector3.UP, true, 0.11)
		kit.box(Vector3(1.6, 0.1, 0.1), Vector3(p.x, y + top - 0.4, p.z), kit.mat("planks"))
		for ix: float in [-0.6, 0.6]:
			kit.cylinder(0.04, 0.12, Vector3(p.x + ix, y + top - 0.28, p.z), kit.mat("white_trim"))
			kit.cable(prev + Vector3(ix * 0.5, 0, 0), Vector3(p.x + ix, y + top - 0.22, p.z), 0.6)
		prev = Vector3(p.x, y + top - 0.22, p.z)
	kit.cable(prev, Vector3(HOUSE.position.x + 1.0, HOUSE_FLOOR + HOUSE_WALL - 0.2, HOUSE.end.y), 0.5)


func _build_yard_lights() -> void:
	# A light tower lights the apron and the road out of the gate.
	var t := Vector3(-11.0, 0.0, -21.0)
	kit.prop("flood_lights", t, 30.0, true)
	kit.spot(t + Vector3(0.5, 6.0, 0.0), Vector3(0.0, 0.0, -24.0), COLD_LED, 6.0, 60.0, 40.0, true)
	# Sodium lamp on a pole over the fuel stand and the drums.
	var p := Vector3(14.0, 0.0, -18.0)
	kit.cylinder(0.09, 7.0, p + Vector3(0, 3.5, 0), kit.mat("painted_metal"), Vector3.UP, true)
	kit.beam(p + Vector3(0, 6.9, 0), p + Vector3(-1.4, 6.9, -0.6), 0.08, 0.08, kit.mat("painted_metal"))
	kit.box(Vector3(0.5, 0.18, 0.3), p + Vector3(-1.4, 6.8, -0.6), kit.mat("dark_steel"))
	kit.box(Vector3(0.4, 0.04, 0.22), p + Vector3(-1.4, 6.7, -0.6), kit.emissive("sodium_bulb", SODIUM, 14.0))
	kit.spot(p + Vector3(-1.4, 6.6, -0.6), p + Vector3(-1.4, 0.0, -2.5), SODIUM, 6.0, 22.0, 60.0, true)
	# Lamp over the garage gate.
	kit.prop("industrial_wall_lamp", Vector3(0.0, GATE_H + 0.5, GARAGE_Z.x - 0.25), 180.0)
	kit.spot(Vector3(0.0, GATE_H + 0.3, GARAGE_Z.x - 0.6), Vector3(0.0, 0.0, GARAGE_Z.x - 8.0), SODIUM, 4.0, 18.0, 60.0)


func _build_signs() -> void:
	# Station sign by the road: name, line, distance.
	var s := Vector3(-7.5, 0.0, -32.0)
	for px: float in [-1.6, 1.6]:
		kit.box(Vector3(0.12, 3.2, 0.12), s + Vector3(px, 1.6, 0), kit.mat("painted_metal"), true)
	kit.span(s + Vector3(-1.9, 2.0, -0.04), s + Vector3(1.9, 3.1, 0.04), kit.mat("blue_planks"))
	kit.stencil("ПОЛЯРНА СТАНЦІЯ", s + Vector3(0, 2.85, -0.05), 180.0, 52, Color(0.92, 0.9, 0.84))
	kit.stencil("«%s»" % NAME, s + Vector3(0, 2.45, -0.05), 180.0, 110, Color(0.92, 0.9, 0.84))
	kit.stencil("ПІВНІЧНА МАГІСТРАЛЬ · КМ 0", s + Vector3(0, 2.12, -0.05), 180.0, 34, Color(0.92, 0.9, 0.84))
	kit.snow_cap(s + Vector3(0, 3.15, 0), Vector2(3.8, 0.2), 0.08)
	var r := Vector3(6.0, 0.0, -40.0)
	kit.cylinder(0.05, 2.6, r + Vector3(0, 1.3, 0), kit.mat("steel"), Vector3.UP, true)
	kit.span(r + Vector3(-0.9, 2.2, -0.03), r + Vector3(0.9, 2.7, 0.0), kit.mat("white_trim"))
	kit.stencil("ПОЛЮС-0   ∞ км", r + Vector3(0, 2.45, -0.035), 180.0, 56, Color(0.08, 0.08, 0.08))


func _build_snow() -> void:
	var z0: float = GARAGE_Z.x
	var z1: float = GARAGE_Z.y
	# Snow on the arch: thick on top, thinning down the curve.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 24
	var a0: float = deg_to_rad(38.0)
	var a1: float = deg_to_rad(142.0)
	for i: int in n + 1:
		var a: float = lerpf(a0, a1, float(i) / n)
		var t: float = sin(PI * float(i) / n)
		var r: float = ARCH_R + 0.04 + 0.32 * t
		for z: float in [z0 - 0.25, z1 + 0.25]:
			st.add_vertex(Vector3(cos(a) * r, KNEE + sin(a) * r, z))
	for i: int in n:
		var b: int = i * 2
		st.add_index(b); st.add_index(b + 2); st.add_index(b + 1)
		st.add_index(b + 1); st.add_index(b + 2); st.add_index(b + 3)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = kit.mat("snow")
	add_child(mi)
	# Drifts against the knee walls, the back of the garage and the house piles.
	var w: float = 0.1
	kit.drift(Vector3(-GARAGE_X - w, 0.0, z1 + 1.0), Vector3.FORWARD, Vector3.LEFT, z1 - z0 + 2.0, 1.8, 6.0, true, 1)
	kit.drift(Vector3(GARAGE_X + w, 0.0, z0 - 0.5), Vector3.BACK, Vector3.RIGHT, GALLERY_Z.x - z0 + 0.3, 1.0, 2.6, true, 2)
	kit.drift(Vector3(-GARAGE_X - 1.0, 0.0, z1 + w), Vector3.RIGHT, Vector3.BACK, GARAGE_X * 2.0 + 2.0, 1.4, 5.0, true, 3)
	kit.drift(Vector3(HOUSE.position.x - 0.5, 0.0, HOUSE.end.y + 0.2), Vector3.RIGHT, Vector3.BACK, HOUSE.size.x + 1.0, 0.9, 4.0, true, 4)
	kit.drift(Vector3(POWER_HOUSE.position.x - w, 0.0, POWER_HOUSE.end.y + 0.3), Vector3.FORWARD, Vector3.LEFT, POWER_HOUSE.size.y + 0.6, 1.2, 3.5, true, 5)
	kit.drift(Vector3(TANKS_POS.x + 6.0, 0.0, TANKS_POS.z - 5.0), Vector3.BACK, Vector3.RIGHT, 10.0, 0.8, 3.0, true, 6)
	# Ploughed banks along the way out, broken into heaps as a blade leaves them.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for side: float in [-1.0, 1.0]:
		var z: float = z0 - 6.0
		while z > z0 - 46.0:
			var length: float = rng.randf_range(4.0, 9.0)
			var x: float = side * rng.randf_range(8.5, 10.0)
			kit.drift(Vector3(x, 0.0, z), Vector3(side * rng.randf_range(-0.08, 0.08), 0.0, -1.0).normalized(), Vector3.RIGHT, length, rng.randf_range(0.6, 1.1), rng.randf_range(2.0, 3.2), false, rng.randi_range(1, 99))
			z -= length - rng.randf_range(0.5, 1.5)
