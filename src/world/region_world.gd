class_name RegionWorld
extends RefCounted
## Builds the grey draft of a region map from its RegionData: terrain with
## flattened roads and pads, the outpost and the exit beacon. Slots are
## filled per run by LocationLayer. Deterministic, so every peer builds the
## same world.
##
## This is a greybox to drive and test on. The real terrain is sculpted by
## hand later (see the map design doc); the data layout stays the same.

## Distance between height samples, metres. 12x8 km at 8 m = ~1.5 M samples.
const CELL: float = 8.0
## Render chunk side, in cells. One MeshInstance3D per chunk so that far
## chunks are culled.
const CHUNK: int = 64
## Chunks farther than this are not drawn (night + snow hide them anyway).
const VIEW_RANGE: float = 3000.0
## Fixed noise seed: the greybox relief is part of the hand-made map, not the run.
const NOISE_SEED: int = 7031
## Rolling tundra amplitude, metres.
const HILL_HEIGHT: float = 9.0
## Inland rise to the west of the coast, metres.
const INLAND_RISE: float = 22.0
## Roads: flat across their width, blended back to terrain by the shoulder.
const ROAD_HALF_WIDTH: float = 9.0
const ROAD_SHOULDER: float = 30.0
## Flat pads around every node, metres.
const PAD_RADIUS: float = 45.0
const PAD_SHOULDER: float = 40.0
## Coastal Shelf: frozen bay east of the main road, region-local centre and radii.
const BAY_CENTER: Vector2 = Vector2(2500.0, 0.0)
const BAY_RADII: Vector2 = Vector2(1300.0, 4300.0)

## Height samples, row-major (z rows, x columns), filled by build().
var heights: PackedFloat32Array = PackedFloat32Array()
## Ground colour per sample: snow, packed road, bay ice. Greybox readability only.
var colors: PackedColorArray = PackedColorArray()
var region: RegionData
## Samples along x and along z.
var width: int = 0
var depth: int = 0
var cell: float = CELL
var origin: Vector3 = Vector3.ZERO
## Seconds the last build() took, for the log.
var build_seconds: float = 0.0

var _noise: FastNoiseLite
var _relief: FastNoiseLite
var _natural_heights: PackedFloat32Array = PackedFloat32Array()


func _init(p_region: RegionData) -> void:
	region = p_region
	width = int(round(region.size_m.x / CELL)) + 1
	depth = int(round(region.size_m.y / CELL)) + 1
	origin = region.center() - Vector3(region.size_m.x, 0.0, region.size_m.y) * 0.5
	_noise = FastNoiseLite.new()
	_noise.seed = NOISE_SEED
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0018
	_noise.fractal_octaves = 4
	_relief = FastNoiseLite.new()
	_relief.seed = NOISE_SEED + 1
	_relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_relief.frequency = 0.0004
	_relief.fractal_octaves = 2


## Builds terrain, markers and lights under parent. Returns self for queries.
func build(parent: Node3D) -> RegionWorld:
	var started: int = Time.get_ticks_msec()
	TestRange.build_environment(parent)
	_fill_heights()
	_build_terrain(parent)
	_build_nodes(parent)
	build_seconds = (Time.get_ticks_msec() - started) / 1000.0
	return self


## Ground height at a world position (bilinear between samples).
func height_at(world: Vector3) -> float:
	return _sample(heights, world.x, world.z)


func _sample(data: PackedFloat32Array, x: float, z: float) -> float:
	var fx: float = clampf((x - origin.x) / cell, 0.0, width - 1.001)
	var fz: float = clampf((z - origin.z) / cell, 0.0, depth - 1.001)
	var ix: int = int(fx)
	var iz: int = int(fz)
	var tx: float = fx - ix
	var tz: float = fz - iz
	var i: int = iz * width + ix
	var a: float = lerpf(data[i], data[i + 1], tx)
	var b: float = lerpf(data[i + width], data[i + width + 1], tx)
	return lerpf(a, b, tz)


## Natural ground before roads and pads: rolling tundra that rises inland to
## the west and, on the Shelf, drops to a flat frozen bay in the east (the
## shortcuts run over it).
func _natural(x: float, z: float) -> float:
	var h: float = (_noise.get_noise_2d(x, z) * 0.5 + 0.5) * HILL_HEIGHT
	h += (_relief.get_noise_2d(x, z) * 0.5 + 0.5) * INLAND_RISE * smoothstep(1500.0, -3000.0, x)
	if region.region == DataTypes.Region.COASTAL_SHELF:
		# Elliptic bay with a ragged, noise-warped shoreline.
		var e: float = Vector2((x - BAY_CENTER.x) / BAY_RADII.x, (z - BAY_CENTER.y) / BAY_RADII.y).length()
		e += _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.12
		h = lerpf(h, -1.5, smoothstep(1.0, 0.9, e))
	return h


func _fill_heights() -> void:
	var count: int = width * depth
	_natural_heights.resize(count)
	for iz: int in depth:
		var z: float = origin.z + iz * cell
		for ix: int in width:
			_natural_heights[iz * width + ix] = _natural(origin.x + ix * cell, z)
	heights = _natural_heights.duplicate()

	# Nearest road per sample, stamped segment by segment inside its bounds.
	var reach: float = ROAD_HALF_WIDTH + ROAD_SHOULDER
	var road_dist := PackedFloat32Array()
	road_dist.resize(count)
	road_dist.fill(INF)
	var road_height := PackedFloat32Array()
	road_height.resize(count)
	var road_kind := PackedByteArray()
	road_kind.resize(count)
	for road: RegionRoad in region.roads:
		var points: PackedVector3Array = road.polyline(region)
		for pi: int in points.size() - 1:
			var a := Vector2(points[pi].x, points[pi].z)
			var b := Vector2(points[pi + 1].x, points[pi + 1].z)
			var ab: Vector2 = b - a
			var x0: int = maxi(int(floor((minf(a.x, b.x) - reach - origin.x) / cell)), 0)
			var x1: int = mini(int(ceil((maxf(a.x, b.x) + reach - origin.x) / cell)), width - 1)
			var z0: int = maxi(int(floor((minf(a.y, b.y) - reach - origin.z) / cell)), 0)
			var z1: int = mini(int(ceil((maxf(a.y, b.y) + reach - origin.z) / cell)), depth - 1)
			for iz: int in range(z0, z1 + 1):
				var z: float = origin.z + iz * cell
				for ix: int in range(x0, x1 + 1):
					var p := Vector2(origin.x + ix * cell, z)
					var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
					var closest: Vector2 = a + ab * t
					var d: float = p.distance_to(closest)
					var i: int = iz * width + ix
					if d < reach and d < road_dist[i]:
						road_dist[i] = d
						# Flat across, following the ground along the road.
						road_height[i] = _sample(_natural_heights, closest.x, closest.y)
						road_kind[i] = road.kind

	var pads: Array[Vector3] = []
	for node: StringName in region.node_ids():
		var p: Vector3 = region.node_position(node)
		p.y = _sample(_natural_heights, p.x, p.z)
		pads.append(p)

	colors.resize(count)
	var snow := Color(0.86, 0.9, 0.95)
	var ice := Color(0.55, 0.68, 0.8)
	var road_tint: Array[Color] = [Color(0.6, 0.58, 0.55), Color(0.68, 0.7, 0.74), Color(0.72, 0.62, 0.55)]
	for i: int in count:
		var h: float = heights[i]
		var color: Color = snow.lerp(ice, clampf(-h / 1.5, 0.0, 1.0))
		var d: float = road_dist[i]
		if d < reach:
			h = lerpf(road_height[i], h, smoothstep(ROAD_HALF_WIDTH, reach, d))
			color = road_tint[road_kind[i]].lerp(color, smoothstep(ROAD_HALF_WIDTH * 0.5, ROAD_HALF_WIDTH * 1.5, d))
		heights[i] = h
		colors[i] = color
	var pad_reach: float = PAD_RADIUS + PAD_SHOULDER
	for pad: Vector3 in pads:
		var x0: int = maxi(int(floor((pad.x - pad_reach - origin.x) / cell)), 0)
		var x1: int = mini(int(ceil((pad.x + pad_reach - origin.x) / cell)), width - 1)
		var z0: int = maxi(int(floor((pad.z - pad_reach - origin.z) / cell)), 0)
		var z1: int = mini(int(ceil((pad.z + pad_reach - origin.z) / cell)), depth - 1)
		for iz: int in range(z0, z1 + 1):
			for ix: int in range(x0, x1 + 1):
				var d: float = Vector2(origin.x + ix * cell - pad.x, origin.z + iz * cell - pad.z).length()
				if d < pad_reach:
					var i: int = iz * width + ix
					heights[i] = lerpf(pad.y, heights[i], smoothstep(PAD_RADIUS, pad_reach, d))


func _build_terrain(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.collision_layer = Crawler.WORLD_LAYER
	body.collision_mask = 0
	parent.add_child(body)

	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = depth
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	# HeightMapShape3D is centred on its node and spaced 1 unit per sample.
	collision.position = region.center()
	collision.scale = Vector3(cell, 1.0, cell)
	body.add_child(collision)

	var ground := _material(Color.WHITE, 0.95)
	ground.vertex_color_use_as_albedo = true
	for cz: int in range(0, depth - 1, CHUNK):
		for cx: int in range(0, width - 1, CHUNK):
			var instance := MeshInstance3D.new()
			instance.name = "Chunk_%d_%d" % [cx / CHUNK, cz / CHUNK]
			instance.mesh = _chunk_mesh(cx, cz, mini(CHUNK, width - 1 - cx), mini(CHUNK, depth - 1 - cz), ground)
			instance.visibility_range_end = VIEW_RANGE
			body.add_child(instance)


func _chunk_mesh(cx: int, cz: int, cells_x: int, cells_z: int, material: Material) -> ArrayMesh:
	var w: int = cells_x + 1
	var n: int = w * (cells_z + 1)
	var verts := PackedVector3Array()
	verts.resize(n)
	var normals := PackedVector3Array()
	normals.resize(n)
	var chunk_colors := PackedColorArray()
	chunk_colors.resize(n)
	for lz: int in cells_z + 1:
		var iz: int = cz + lz
		for lx: int in w:
			var ix: int = cx + lx
			var i: int = iz * width + ix
			var k: int = lz * w + lx
			verts[k] = Vector3(origin.x + ix * cell, heights[i], origin.z + iz * cell)
			var l: float = heights[iz * width + maxi(ix - 1, 0)]
			var r: float = heights[iz * width + mini(ix + 1, width - 1)]
			var d: float = heights[maxi(iz - 1, 0) * width + ix]
			var u: float = heights[mini(iz + 1, depth - 1) * width + ix]
			normals[k] = Vector3(l - r, 2.0 * cell, d - u).normalized()
			chunk_colors[k] = colors[i]
	var indices := PackedInt32Array()
	indices.resize(cells_x * cells_z * 6)
	var k: int = 0
	for lz: int in cells_z:
		for lx: int in cells_x:
			var i: int = lz * w + lx
			indices[k] = i
			indices[k + 1] = i + 1
			indices[k + 2] = i + w
			indices[k + 3] = i + 1
			indices[k + 4] = i + w + 1
			indices[k + 5] = i + w
			k += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = chunk_colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


## The fixed nodes. Slots are filled per run by LocationLayer.
func _build_nodes(parent: Node3D) -> void:
	var grey := _material(Color(0.32, 0.33, 0.35), 0.7)
	_marker(parent, region.outpost_position, Vector3(20.0, 9.0, 14.0), _material(Color(0.55, 0.42, 0.25), 0.6), "outpost")
	var beacon := _marker(parent, region.exit_position, Vector3(0.4, 12.0, 0.4), grey, "exit")
	var light := OmniLight3D.new()
	light.light_color = Color(0.3, 1.0, 0.45)
	light.light_energy = 8.0
	light.omni_range = 60.0
	light.position = Vector3(0.0, 6.5, 0.0)
	beacon.add_child(light)


## A block beside the node (off the road), sitting on the pad.
func _marker(parent: Node3D, at: Vector3, size: Vector3, material: Material, label: String) -> StaticBody3D:
	var pos: Vector3 = at + Vector3(ROAD_HALF_WIDTH + size.x * 0.5 + 6.0, 0.0, 0.0)
	pos.y = height_at(pos) + size.y * 0.5
	var body := StaticBody3D.new()
	body.name = "Node_" + label.get_slice("\n", 0)
	body.collision_layer = Crawler.WORLD_LAYER
	body.collision_mask = 0
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	body.add_child(mesh)
	var text := Label3D.new()
	text.text = label
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	text.font_size = 96
	text.position = Vector3(0.0, size.y * 0.5 + 3.0, 0.0)
	body.add_child(text)
	parent.add_child(body)
	return body


static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
