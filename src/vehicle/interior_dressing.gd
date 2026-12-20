class_name InteriorDressing
extends RefCounted
## Small detail of the KV-4 interior that makes it read as a lived-in
## machine instead of a painted box: frame ribs, pipes and cable runs, the
## window and porthole linings, a floor runner, a shelf with supplies,
## safety kit on the walls, the cab's overhead console and grab rails.
##
## Everything is built from primitives in the Blender model's frame (x right,
## y forward, z up, see CrawlerLayout) and merged into one mesh per section and
## material, so hundreds of parts cost a handful of draw calls. Visual only:
## the crew's collision is CrawlerLayout's boxes.


var _interior: CrawlerInterior
## "front|key" / "rear|key" -> SurfaceTool collecting parts.
var _batches: Dictionary = {}
## How many parts were added (tests).
var parts: int = 0


func _init(p_interior: CrawlerInterior) -> void:
	_interior = p_interior


func build() -> void:
	_windows()
	_module_frame()
	_module_pipes()
	_module_floor()
	_module_shelf()
	_module_walls_kit()
	_corridor()
	_cab()
	_commit()


# --- windows ------------------------------------------------------------------

## Linings through the wall gap, so the crew looks through a proper window
## and not into the hollow between the interior wall and the model's skin.
func _windows() -> void:
	for o: CrawlerLayout.Opening in CrawlerLayout.window_openings():
		var b: AABB = o.box
		var depth: float = b.size.x
		var cx: float = b.get_center().x
		var inner_x: float = o.inner_x
		if o.round:
			var centre := Vector3(cx, b.get_center().y, b.get_center().z)
			var tube := CylinderMesh.new()
			tube.top_radius = o.radius
			tube.bottom_radius = o.radius
			tube.height = depth
			tube.cap_top = false
			tube.cap_bottom = false
			tube.radial_segments = 32
			_add(tube, Transform3D(Basis(Vector3.BACK, PI * 0.5), centre), "liner")
			var face := Vector3(inner_x - o.side * 0.005, centre.y, centre.z)
			_add(_ring_plate(b.size.z * 0.5 + 0.01, o.radius, 32, Vector3(-o.side, 0.0, 0.0)), Transform3D(Basis.IDENTITY, face), "panel_2s")
			var ring := TorusMesh.new()
			ring.inner_radius = o.radius - 0.005
			ring.outer_radius = o.radius + 0.045
			ring.rings = 32
			ring.ring_segments = 8
			_add(ring, Transform3D(Basis(Vector3.BACK, PI * 0.5), face - Vector3(o.side * 0.01, 0.0, 0.0)), "brass")
			for k: int in 8:
				var a: float = TAU * float(k) / 8.0 + PI / 8.0
				var bolt := CylinderMesh.new()
				bolt.top_radius = 0.011
				bolt.bottom_radius = 0.013
				bolt.height = 0.02
				bolt.radial_segments = 8
				var p := face + Vector3(-o.side * 0.01, sin(a) * (o.radius + 0.07), cos(a) * (o.radius + 0.07))
				_add(bolt, Transform3D(Basis(Vector3.BACK, PI * 0.5), p), "steel")
		else:
			# Reveal: four plates lining the hole, then a rubber-sealed steel frame inside.
			var t: float = 0.02
			var y0: float = b.position.y
			var y1: float = b.end.y
			var z0: float = b.position.z
			var z1: float = b.end.z
			_add_box(AABB(Vector3(b.position.x, y0, z0), Vector3(depth, t, b.size.z)), "liner")
			_add_box(AABB(Vector3(b.position.x, y1 - t, z0), Vector3(depth, t, b.size.z)), "liner")
			_add_box(AABB(Vector3(b.position.x, y0, z0), Vector3(depth, b.size.y, t)), "liner")
			_add_box(AABB(Vector3(b.position.x, y0, z1 - t), Vector3(depth, b.size.y, t)), "liner")
			var w: float = 0.06
			var fx: float = inner_x - o.side * 0.03
			var fx0: float = minf(fx, inner_x)
			for box: AABB in [
					AABB(Vector3(fx0, y0 - w, z0 - w), Vector3(0.03, w, b.size.z + 2.0 * w)),
					AABB(Vector3(fx0, y1, z0 - w), Vector3(0.03, w, b.size.z + 2.0 * w)),
					AABB(Vector3(fx0, y0, z0 - w), Vector3(0.03, b.size.y, w)),
					AABB(Vector3(fx0, y0, z1), Vector3(0.03, b.size.y, w))]:
				_add_box(box, "paint")
			for z: float in [z0, z1]:
				_add_box(AABB(Vector3(fx0 - 0.005, y0, z - 0.008), Vector3(0.04, b.size.y, 0.016)), "rubber")
	# Windshield: lining from the front wall out to the model's glass, a centre pillar.
	var ws: AABB = CrawlerLayout.windshield_opening()
	var t2: float = 0.03
	_add_box(AABB(ws.position, Vector3(ws.size.x, t2, ws.size.z)), "liner")
	_add_box(AABB(Vector3(ws.position.x, ws.end.y - t2, ws.position.z), Vector3(ws.size.x, t2, ws.size.z)), "liner")
	_add_box(AABB(Vector3(-0.1, ws.position.y, ws.position.z), Vector3(0.2, ws.size.y, ws.size.z)), "paint")
	for x: float in [ws.position.x, ws.end.x - t2]:
		_add_box(AABB(Vector3(x, ws.position.y, ws.position.z), Vector3(t2, ws.size.y, ws.size.z)), "liner")
	# inner frame bars along the top and bottom edge, rubber seal
	_add_box(AABB(Vector3(ws.position.x, ws.position.y - 0.06, ws.end.z - 0.03), Vector3(ws.size.x, 0.06, 0.05)), "paint")
	_add_box(AABB(Vector3(ws.position.x, ws.end.y, ws.end.z - 0.03), Vector3(ws.size.x, 0.05, 0.05)), "paint")
	_add_box(AABB(Vector3(ws.position.x, ws.position.y - 0.005, ws.end.z - 0.035), Vector3(ws.size.x, 0.015, 0.02)), "rubber")


## Flat square plate with a round hole, facing along X (for porthole trims).
static func _ring_plate(half: float, radius: float, segments: int, normal: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in segments:
		var a0: float = TAU * float(k) / float(segments)
		var a1: float = TAU * float(k + 1) / float(segments)
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		var s0: Vector2 = c0 / maxf(absf(c0.x), absf(c0.y)) * half
		var s1: Vector2 = c1 / maxf(absf(c1.x), absf(c1.y)) * half
		var quad: Array[Vector2] = [c0 * radius, c1 * radius, s1, s0]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(normal)
			st.set_uv(quad[i] / (2.0 * half) + Vector2(0.5, 0.5))
			st.add_vertex(Vector3(0.0, quad[i].y, quad[i].x))
	st.generate_tangents()
	return st.commit()


# --- living module ----------------------------------------------------------

## Wall stations of the frame ribs, model y: in the gaps between furniture.
const RIB_Y: Array[float] = [-1.8, -3.98, -5.45, -7.9, -9.6]


func _module_frame() -> void:
	var x: float = CrawlerLayout.LIV_X
	var floor_z: float = CrawlerLayout.FLOOR_Z
	var ceil_z: float = CrawlerLayout.LIV_CEIL
	for y: float in RIB_Y:
		# Ceiling beam across the module, wall ribs down both sides (not behind the stove).
		_box_m("paint", Vector3(-x, y - 0.05, ceil_z - 0.09), Vector3(x, y + 0.05, ceil_z))
		_box_m("steel", Vector3(-x, y - 0.07, ceil_z - 0.1), Vector3(x, y + 0.07, ceil_z - 0.09))
		for s: float in [-1.0, 1.0]:
			if _hits_furniture(Vector3(s * x - s * 0.08, y - 0.07, floor_z), Vector3(s * x, y + 0.07, ceil_z - 0.1)):
				continue
			_box_m("paint", Vector3(s * x - s * 0.07, y - 0.05, floor_z), Vector3(s * x, y + 0.05, ceil_z))
			_box_m("steel", Vector3(s * x - s * 0.08, y - 0.07, floor_z), Vector3(s * x - s * 0.07, y + 0.07, ceil_z - 0.1))
			# gusset where the rib meets the beam
			_box_m("paint", Vector3(s * x - s * 0.25, y - 0.01, ceil_z - 0.27), Vector3(s * x - s * 0.07, y + 0.01, ceil_z - 0.09))
	# Riveted strip along the ceiling's edges and a kick plate along the floor.
	for s: float in [-1.0, 1.0]:
		_box_m("steel", Vector3(s * x - s * 0.04, CrawlerLayout.LIV_Y_REAR, ceil_z - 0.06), Vector3(s * x, CrawlerLayout.LIV_Y_FRONT, ceil_z))
		_box_m("steel", Vector3(s * x - s * 0.02, CrawlerLayout.LIV_Y_REAR, floor_z), Vector3(s * x, CrawlerLayout.LIV_Y_FRONT, floor_z + 0.15))
		var y: float = CrawlerLayout.LIV_Y_REAR + 0.1
		while y < CrawlerLayout.LIV_Y_FRONT:
			_cyl_m("steel", Vector3(s * x - s * 0.04, y, ceil_z - 0.03), 0.009, 0.01, "x", 6)
			y += 0.22


func _module_pipes() -> void:
	var y0: float = CrawlerLayout.LIV_Y_REAR + 0.3
	var y1: float = CrawlerLayout.LIV_Y_FRONT - 0.15
	var top: float = CrawlerLayout.LIV_CEIL
	# Two service pipes (water, fuel return) along the ceiling, on hangers at each beam.
	for spec: Array in [[1.55, 0.045, "paint_red"], [1.35, 0.035, "steel"], [-1.5, 0.05, "copper"]]:
		var x: float = spec[0]
		var r: float = spec[1]
		var z: float = top - 0.2
		_pipe_m(spec[2], Vector3(x, y0, z), Vector3(x, y1, z), r)
		for y: float in RIB_Y:
			_box_m("steel", Vector3(x - 0.015, y - 0.015, z), Vector3(x + 0.015, y + 0.015, top - 0.09))
			var clamp := TorusMesh.new()
			clamp.inner_radius = r
			clamp.outer_radius = r + 0.012
			clamp.rings = 16
			clamp.ring_segments = 6
			_add(clamp, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), CrawlerLayout.model_point(x, y, z)), "steel")
		# flanged joints
		var y: float = y0 + 1.1
		while y < y1 - 0.3:
			_cyl_m("steel", Vector3(x, y, z), r + 0.02, 0.04, "y", 16)
			y += 2.2
	# Cable tray along the left wall under the ceiling, with a cable bundle.
	var tx: float = -CrawlerLayout.LIV_X + 0.02
	var tz: float = top - 0.42
	_box_m("steel", Vector3(tx, y0, tz), Vector3(tx + 0.22, y1, tz + 0.01))
	_box_m("steel", Vector3(tx + 0.21, y0, tz), Vector3(tx + 0.22, y1, tz + 0.06))
	for k: int in 3:
		_pipe_m("rubber", Vector3(tx + 0.05 + 0.055 * k, y0, tz + 0.03), Vector3(tx + 0.05 + 0.055 * k, y1, tz + 0.03), 0.022)
	# Heating loop from the stove along the right wall, near the floor, with a finned radiator.
	var hx: float = CrawlerLayout.LIV_X - 0.1
	for z: float in [CrawlerLayout.FLOOR_Z + 0.22, CrawlerLayout.FLOOR_Z + 0.32]:
		_pipe_m("copper", Vector3(hx, CrawlerLayout.LIV_Y_REAR + 1.05, z), Vector3(hx, CrawlerLayout.LIV_Y_FRONT - 2.2, z), 0.025)
		for y: float in [CrawlerLayout.LIV_Y_REAR + 2.0, CrawlerLayout.LIV_Y_REAR + 4.5, CrawlerLayout.LIV_Y_REAR + 6.5]:
			_box_m("steel", Vector3(hx, y - 0.02, z - 0.03), Vector3(CrawlerLayout.LIV_X, y + 0.02, z + 0.03))
	_pipe_m("copper", Vector3(hx, CrawlerLayout.LIV_Y_REAR + 1.05, CrawlerLayout.FLOOR_Z + 0.22), Vector3(hx, CrawlerLayout.LIV_Y_REAR + 1.05, CrawlerLayout.FLOOR_Z + 0.32), 0.025)
	var fin_y: float = CrawlerLayout.LIV_Y_FRONT - 4.6
	for k: int in 24:
		_box_m("copper", Vector3(hx - 0.06, fin_y + k * 0.04, CrawlerLayout.FLOOR_Z + 0.18), Vector3(hx + 0.06, fin_y + k * 0.04 + 0.006, CrawlerLayout.FLOOR_Z + 0.36))
	# Electrical conduit down the left wall to the breaker panel.
	_pipe_m("steel", Vector3(-CrawlerLayout.LIV_X + 0.05, CrawlerLayout.LIV_Y_FRONT - 1.3, tz), Vector3(-CrawlerLayout.LIV_X + 0.05, CrawlerLayout.LIV_Y_FRONT - 1.3, CrawlerLayout.FLOOR_Z + 1.55), 0.025)
	_box_m("blackened", Vector3(-CrawlerLayout.LIV_X, CrawlerLayout.LIV_Y_FRONT - 2.7, CrawlerLayout.FLOOR_Z + 1.1), Vector3(-CrawlerLayout.LIV_X + 0.02, CrawlerLayout.LIV_Y_FRONT - 0.75, CrawlerLayout.FLOOR_Z + 1.65))


func _module_floor() -> void:
	# Rubber runner down the aisle, with a steel nosing at each end.
	var y0: float = CrawlerLayout.LIV_Y_REAR + 0.4
	var y1: float = CrawlerLayout.LIV_Y_FRONT - 0.2
	_box_m("runner", Vector3(-0.55, y0, CrawlerLayout.FLOOR_Z), Vector3(0.55, y1, CrawlerLayout.FLOOR_Z + 0.012))
	for y: float in [y0, y1 - 0.03]:
		_box_m("steel", Vector3(-0.57, y, CrawlerLayout.FLOOR_Z), Vector3(0.57, y + 0.03, CrawlerLayout.FLOOR_Z + 0.016))
	# Drain grating by the hatch, where the snow off boots melts.
	var gy: float = CrawlerLayout.LIV_Y_REAR + 0.05
	_box_m("blackened", Vector3(-0.6, gy, CrawlerLayout.FLOOR_Z), Vector3(0.6, gy + 0.33, CrawlerLayout.FLOOR_Z + 0.008))
	for k: int in 10:
		_box_m("steel", Vector3(-0.58 + k * 0.125, gy + 0.02, CrawlerLayout.FLOOR_Z), Vector3(-0.56 + k * 0.125, gy + 0.31, CrawlerLayout.FLOOR_Z + 0.02))


## Shelf on the right wall over the cargo bays, under the portholes: tins,
## jars, a lantern, coiled rope and crates of spares.
func _module_shelf() -> void:
	var x1: float = CrawlerLayout.LIV_X
	var x0: float = x1 - 0.32
	var z: float = CrawlerLayout.FLOOR_Z + 1.33
	var y0: float = CrawlerLayout.LIV_Y_REAR + 1.3
	var y1: float = CrawlerLayout.LIV_Y_REAR + 5.9
	_box_m("wood", Vector3(x0, y0, z - 0.03), Vector3(x1, y1, z))
	_box_m("steel", Vector3(x0, y0, z), Vector3(x0 + 0.015, y1, z + 0.06))  # lip against falling off
	for y: float in [y0 + 0.2, (y0 + y1) * 0.5, y1 - 0.2]:
		_box_m("steel", Vector3(x1 - 0.3, y - 0.015, z - 0.25), Vector3(x1, y + 0.015, z - 0.03))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var y: float = y0 + 0.12
	while y < y1 - 0.15:
		var pick: int = rng.randi_range(0, 4)
		var cx: float = x0 + 0.16
		match pick:
			0:  # stack of tins
				for k: int in rng.randi_range(2, 3):
					_cyl_m("tin", Vector3(cx + rng.randf_range(-0.04, 0.04), y, z + 0.06 + 0.12 * k), 0.05, 0.11, "z", 16)
				y += 0.14
			1:  # crate of spares
				var w: float = rng.randf_range(0.28, 0.4)
				_box_m("wood", Vector3(x0 + 0.03, y, z), Vector3(x1 - 0.02, y + w, z + rng.randf_range(0.16, 0.24)))
				y += w + 0.04
			2:  # jars
				for k: int in 2:
					_cyl_m("jar", Vector3(cx, y + 0.06 + k * 0.11, z + 0.08), 0.045, 0.16, "z", 16)
					_cyl_m("red", Vector3(cx, y + 0.06 + k * 0.11, z + 0.17), 0.047, 0.02, "z", 16)
				y += 0.24
			3:  # coil of rope
				var coil := TorusMesh.new()
				coil.inner_radius = 0.06
				coil.outer_radius = 0.13
				coil.rings = 24
				coil.ring_segments = 10
				for k: int in 2:
					_add(coil, Transform3D(Basis.IDENTITY, CrawlerLayout.model_point(cx, y + 0.13, z + 0.035 + 0.06 * k)), "rope")
				y += 0.3
			4:  # storm lantern
				_cyl_m("blackened", Vector3(cx, y + 0.1, z + 0.02), 0.07, 0.04, "z", 16)
				_cyl_m("glass", Vector3(cx, y + 0.1, z + 0.12), 0.055, 0.16, "z", 16)
				_cyl_m("blackened", Vector3(cx, y + 0.1, z + 0.22), 0.05, 0.04, "z", 16)
				_pipe_m("steel", Vector3(cx, y + 0.04, z + 0.24), Vector3(cx, y + 0.16, z + 0.24), 0.005)
				y += 0.22


func _module_walls_kit() -> void:
	var fy: float = CrawlerLayout.LIV_Y_FRONT
	# Fire extinguisher on a bracket, left of the gangway door.
	var ex := Vector3(-1.25, fy - 0.15, CrawlerLayout.FLOOR_Z + 0.35)
	_cyl_m("paint_red", ex + Vector3(0.0, 0.0, 0.25), 0.08, 0.5, "z", 20)
	_cyl_m("blackened", ex + Vector3(0.0, 0.0, 0.53), 0.03, 0.06, "z", 12)
	_box_m("blackened", ex + Vector3(-0.03, -0.02, 0.56), ex + Vector3(0.1, 0.02, 0.58))
	_pipe_m("rubber", ex + Vector3(0.03, 0.0, 0.54), ex + Vector3(0.1, -0.05, 0.15), 0.012)
	_box_m("steel", ex + Vector3(-0.09, 0.07, 0.1), ex + Vector3(0.09, 0.15, 0.13))
	_box_m("steel", ex + Vector3(-0.09, 0.07, 0.36), ex + Vector3(0.09, 0.15, 0.39))
	# First-aid cabinet, right of the door.
	_box_m("white", Vector3(1.0, fy - 0.12, CrawlerLayout.FLOOR_Z + 1.35), Vector3(1.5, fy, CrawlerLayout.FLOOR_Z + 1.75))
	_box_m("paint_red", Vector3(1.2, fy - 0.125, CrawlerLayout.FLOOR_Z + 1.5), Vector3(1.3, fy - 0.12, CrawlerLayout.FLOOR_Z + 1.6))
	_box_m("paint_red", Vector3(1.15, fy - 0.125, CrawlerLayout.FLOOR_Z + 1.525), Vector3(1.35, fy - 0.12, CrawlerLayout.FLOOR_Z + 1.575))
	# Ship's clock over the door.
	_cyl_m("brass", Vector3(0.0, fy - 0.03, CrawlerLayout.FLOOR_Z + 2.4), 0.13, 0.05, "y", 32)
	_cyl_m("paper", Vector3(0.0, fy - 0.056, CrawlerLayout.FLOOR_Z + 2.4), 0.11, 0.004, "y", 32)
	_box_m("blackened", Vector3(-0.004, fy - 0.06, CrawlerLayout.FLOOR_Z + 2.4), Vector3(0.004, fy - 0.058, CrawlerLayout.FLOOR_Z + 2.49))
	_box_m("blackened", Vector3(-0.004, fy - 0.06, CrawlerLayout.FLOOR_Z + 2.4), Vector3(0.06, fy - 0.058, CrawlerLayout.FLOOR_Z + 2.408))
	# Coat hooks by the hatch with two parkas and a fur hat, rear wall right of the hatch.
	var ry: float = CrawlerLayout.LIV_Y_REAR
	_box_m("wood", Vector3(0.75, ry, CrawlerLayout.FLOOR_Z + 1.62), Vector3(0.95, ry + 0.03, CrawlerLayout.FLOOR_Z + 1.72))
	for k: int in 2:
		var hx: float = 0.8 + 0.1 * k
		_pipe_m("brass", Vector3(hx, ry + 0.03, CrawlerLayout.FLOOR_Z + 1.67), Vector3(hx, ry + 0.09, CrawlerLayout.FLOOR_Z + 1.7), 0.008)
		_box_m("parka", Vector3(hx - 0.13, ry + 0.03, CrawlerLayout.FLOOR_Z + 0.75), Vector3(hx + 0.07, ry + 0.17, CrawlerLayout.FLOOR_Z + 1.66))
		_box_m("fur", Vector3(hx - 0.1, ry + 0.035, CrawlerLayout.FLOOR_Z + 1.4), Vector3(hx + 0.04, ry + 0.2, CrawlerLayout.FLOOR_Z + 1.66))
	# Snow shovel and an ice axe leaning by the hatch, left side.
	_pipe_m("wood", Vector3(-1.45, ry + 0.1, CrawlerLayout.FLOOR_Z + 0.3), Vector3(-1.42, ry + 0.04, CrawlerLayout.FLOOR_Z + 1.35), 0.018)
	_box_m("steel", Vector3(-1.6, ry + 0.08, CrawlerLayout.FLOOR_Z), Vector3(-1.3, ry + 0.12, CrawlerLayout.FLOOR_Z + 0.32))
	# Wall thermometer and a pressure gauge on the heating loop.
	_box_m("wood", Vector3(CrawlerLayout.LIV_X - 0.02, CrawlerLayout.LIV_Y_REAR + 1.6, CrawlerLayout.FLOOR_Z + 1.55), Vector3(CrawlerLayout.LIV_X, CrawlerLayout.LIV_Y_REAR + 1.68, CrawlerLayout.FLOOR_Z + 1.85))
	_cyl_m("paint_red", Vector3(CrawlerLayout.LIV_X - 0.025, CrawlerLayout.LIV_Y_REAR + 1.64, CrawlerLayout.FLOOR_Z + 1.62), 0.006, 0.18, "z", 8)
	_cyl_m("brass", Vector3(CrawlerLayout.LIV_X - 0.13, CrawlerLayout.LIV_Y_REAR + 1.2, CrawlerLayout.FLOOR_Z + 0.45), 0.05, 0.03, "x", 20)
	_cyl_m("paper", Vector3(CrawlerLayout.LIV_X - 0.146, CrawlerLayout.LIV_Y_REAR + 1.2, CrawlerLayout.FLOOR_Z + 0.45), 0.042, 0.004, "x", 20)


# --- corridor and cab ---------------------------------------------------------

func _corridor() -> void:
	var y0: float = CrawlerLayout.LIV_Y_FRONT + 0.2
	var y1: float = CrawlerLayout.CAB_Y_REAR - 0.2
	var hw: float = CrawlerLayout.PASSAGE_HALF_WIDTH
	for s: float in [-1.0, 1.0]:
		# Grab rail on stand-offs: the corridor sways on rough ground.
		var x: float = s * (hw - 0.06)
		_pipe_m("brass", Vector3(x, y0, CrawlerLayout.FLOOR_Z + 1.0), Vector3(x, y1, CrawlerLayout.FLOOR_Z + 1.0), 0.016)
		var y: float = y0 + 0.2
		while y < y1:
			_pipe_m("steel", Vector3(x, y, CrawlerLayout.FLOOR_Z + 1.0), Vector3(s * hw, y, CrawlerLayout.FLOOR_Z + 1.0), 0.01)
			y += 1.1
	# Ribs and a cable bundle under the ceiling, the runner continues.
	var y2: float = y0
	while y2 < y1:
		_box_m("paint", Vector3(-hw, y2 - 0.04, CrawlerLayout.CORRIDOR_CEIL - 0.07), Vector3(hw, y2 + 0.04, CrawlerLayout.CORRIDOR_CEIL))
		for s: float in [-1.0, 1.0]:
			_box_m("paint", Vector3(s * hw - s * 0.05, y2 - 0.04, CrawlerLayout.FLOOR_Z), Vector3(s * hw, y2 + 0.04, CrawlerLayout.CORRIDOR_CEIL))
		y2 += 1.3
	for k: int in 2:
		_pipe_m("rubber", Vector3(0.3 + 0.05 * k, y0, CrawlerLayout.CORRIDOR_CEIL - 0.1), Vector3(0.3 + 0.05 * k, y1, CrawlerLayout.CORRIDOR_CEIL - 0.1), 0.02)
	_box_m("runner", Vector3(-0.45, y0, CrawlerLayout.FLOOR_Z), Vector3(0.45, y1, CrawlerLayout.FLOOR_Z + 0.012))


func _cab() -> void:
	var ceil_z: float = CrawlerLayout.CAB_CEIL
	# Overhead console: radio set and switch row between the two seats.
	var cy0: float = CrawlerLayout.CAB_Y_FRONT - 1.3
	_box_m("paint", Vector3(-0.4, cy0, ceil_z - 0.2), Vector3(0.4, cy0 + 0.45, ceil_z))
	_box_m("blackened", Vector3(-0.36, cy0 - 0.005, ceil_z - 0.17), Vector3(0.1, cy0, ceil_z - 0.04))
	for k: int in 3:
		_cyl_m("steel", Vector3(-0.3 + 0.12 * k, cy0 - 0.02, ceil_z - 0.11), 0.022, 0.03, "y", 16)
	_box_m("bulb", Vector3(0.15, cy0 - 0.006, ceil_z - 0.08), Vector3(0.35, cy0, ceil_z - 0.05))
	for k: int in 5:
		_pipe_m("steel", Vector3(-0.3 + 0.14 * k, cy0 + 0.25, ceil_z - 0.2), Vector3(-0.3 + 0.14 * k, cy0 + 0.22, ceil_z - 0.26), 0.007)
	# Radio handset on a curly cord.
	_box_m("blackened", Vector3(0.25, cy0 - 0.06, ceil_z - 0.21), Vector3(0.31, cy0 - 0.01, ceil_z - 0.05))
	# Grab handles above the side windows and by the doorway; ribs across the ceiling.
	for s: float in [-1.0, 1.0]:
		var x: float = s * (CrawlerLayout.CAB_X - 0.06)
		_pipe_m("brass", Vector3(x, 4.6, ceil_z - 0.08), Vector3(x, 6.6, ceil_z - 0.08), 0.014)
		_pipe_m("brass", Vector3(s * 0.75, CrawlerLayout.CAB_Y_REAR + 0.05, CrawlerLayout.FLOOR_Z + 0.9), Vector3(s * 0.75, CrawlerLayout.CAB_Y_REAR + 0.05, CrawlerLayout.FLOOR_Z + 1.9), 0.016)
	for y: float in [4.7, 5.5, 6.3]:
		_box_m("paint", Vector3(-CrawlerLayout.CAB_X, y - 0.04, ceil_z - 0.06), Vector3(CrawlerLayout.CAB_X, y + 0.04, ceil_z))
	# Sun visors over the windshield, fire extinguisher behind the navigator.
	for s: float in [-1.0, 1.0]:
		_box_m("fabric", Vector3(s * 0.25, CrawlerLayout.CAB_Y_FRONT - 0.3, CrawlerLayout.WINDSHIELD_TOP - 0.06), Vector3(s * 0.95, CrawlerLayout.CAB_Y_FRONT - 0.05, CrawlerLayout.WINDSHIELD_TOP - 0.04))
	_cyl_m("paint_red", Vector3(1.6, CrawlerLayout.CAB_Y_REAR + 0.15, CrawlerLayout.FLOOR_Z + 0.35), 0.07, 0.45, "z", 20)
	_cyl_m("blackened", Vector3(1.6, CrawlerLayout.CAB_Y_REAR + 0.15, CrawlerLayout.FLOOR_Z + 0.61), 0.025, 0.06, "z", 12)
	# Floor mat and pedals in the driver's footwell.
	_box_m("runner", Vector3(-1.8, CrawlerLayout.CAB_Y_REAR + 0.2, CrawlerLayout.FLOOR_Z), Vector3(1.8, CrawlerLayout.CAB_Y_FRONT - 0.65, CrawlerLayout.FLOOR_Z + 0.012))
	for k: int in 2:
		var px: float = -1.1 + 0.3 * k
		_box_m("steel", Vector3(px - 0.06, CrawlerLayout.CAB_Y_FRONT - 0.75, CrawlerLayout.FLOOR_Z + 0.05), Vector3(px + 0.06, CrawlerLayout.CAB_Y_FRONT - 0.72, CrawlerLayout.FLOOR_Z + 0.25))
	# Map pocket and a thermos on the navigator's side.
	_cyl_m("steel", Vector3(1.75, CrawlerLayout.CAB_Y_FRONT - 0.75, CrawlerLayout.FLOOR_Z + 1.02), 0.04, 0.26, "z", 16)
	_cyl_m("paint_red", Vector3(1.75, CrawlerLayout.CAB_Y_FRONT - 0.75, CrawlerLayout.FLOOR_Z + 1.17), 0.042, 0.04, "z", 16)


# --- builders -----------------------------------------------------------------

## True when a model-frame box would cut into the furniture or the stove.
static func _hits_furniture(a: Vector3, b: Vector3) -> bool:
	var pa: Vector3 = CrawlerLayout.model_point(minf(a.x, b.x), maxf(a.y, b.y), minf(a.z, b.z))
	var pb: Vector3 = CrawlerLayout.model_point(maxf(a.x, b.x), minf(a.y, b.y), maxf(a.z, b.z))
	var box := AABB(pa, pb - pa)
	var solid: Array[AABB] = CrawlerLayout.furniture_boxes()
	solid.append(CrawlerLayout.stove_box())
	for f: AABB in solid:
		if box.intersects(f):
			return true
	return false


## Box between two model-frame corners.
func _box_m(key: String, a: Vector3, b: Vector3) -> void:
	var pa: Vector3 = CrawlerLayout.model_point(minf(a.x, b.x), maxf(a.y, b.y), minf(a.z, b.z))
	var pb: Vector3 = CrawlerLayout.model_point(maxf(a.x, b.x), minf(a.y, b.y), maxf(a.z, b.z))
	_add_box(AABB(pa, pb - pa), key)


## Crawler-local box.
func _add_box(box: AABB, key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box.size
	_add(mesh, Transform3D(Basis.IDENTITY, box.get_center()), key)


## Cylinder at a model-frame centre along a model axis ("x", "y" forward, "z" up).
func _cyl_m(key: String, c: Vector3, radius: float, height: float, axis: String, segments: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var basis := Basis.IDENTITY
	if axis == "x":
		basis = Basis(Vector3.BACK, PI * 0.5)
	elif axis == "y":
		basis = Basis(Vector3.RIGHT, PI * 0.5)
	_add(mesh, Transform3D(basis, CrawlerLayout.model_point(c.x, c.y, c.z)), key)


## Round pipe between two model-frame points.
func _pipe_m(key: String, a: Vector3, b: Vector3, radius: float) -> void:
	var pa: Vector3 = CrawlerLayout.model_point(a.x, a.y, a.z)
	var pb: Vector3 = CrawlerLayout.model_point(b.x, b.y, b.z)
	var dir: Vector3 = pb - pa
	var length: float = dir.length()
	if length < 0.001:
		return
	var y: Vector3 = dir / length
	var x: Vector3 = y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	var z: Vector3 = x.cross(y)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	mesh.rings = 1
	_add(mesh, Transform3D(Basis(x, y, z), (pa + pb) * 0.5), key)


func _add(mesh: Mesh, xf: Transform3D, key: String) -> void:
	var section: String = "rear" if CrawlerLayout.in_rear_section(xf.origin) else "front"
	var id: String = section + "|" + key
	var st: SurfaceTool = _batches.get(id)
	if st == null:
		st = SurfaceTool.new()
		_batches[id] = st
	st.append_from(mesh, 0, xf)
	parts += 1


func _commit() -> void:
	for id: String in _batches:
		var st: SurfaceTool = _batches[id]
		var section: String = id.get_slice("|", 0)
		var key: String = id.get_slice("|", 1)
		var instance := MeshInstance3D.new()
		instance.name = "Dressing_%s_%s" % [section, key]
		instance.mesh = st.commit()
		instance.material_override = _interior.material_for(key)
		(_interior.rear if section == "rear" else _interior.front).add_child(instance)
