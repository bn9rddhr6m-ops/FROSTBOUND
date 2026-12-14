class_name RegionWorld
extends RefCounted
## Builds the grey draft of a region map from its RegionData: terrain with
## flattened roads and pads, a placeholder block on every slot, the outpost
## and the exit beacon. Deterministic, so every peer builds the same world.
##
## This is a greybox to drive and test on. The real terrain is sculpted by
## hand later (see the map design doc); the data layout stays the same.

## Height samples per side. 513 over 3 km = one sample every ~5.9 m.
const RESOLUTION: int = 513
## Fixed noise seed: the greybox relief is part of the hand-made map, not the run.
const NOISE_SEED: int = 7031
## Rolling tundra amplitude, metres.
const HILL_HEIGHT: float = 9.0
## Roads: flat within the half width, blended back to terrain by the shoulder.
const ROAD_HALF_WIDTH: float = 9.0
const ROAD_SHOULDER: float = 30.0
## Flat pads around every node, metres.
const PAD_RADIUS: float = 45.0
const PAD_SHOULDER: float = 40.0

## Height samples, row-major (z rows, x columns), filled by build().
var heights: PackedFloat32Array = PackedFloat32Array()
## Ground colour per sample: snow, packed road, bay ice. Greybox readability only.
var colors: PackedColorArray = PackedColorArray()
var region: RegionData
var cell: float = 1.0
var origin: Vector3 = Vector3.ZERO

var _noise: FastNoiseLite


func _init(p_region: RegionData) -> void:
	region = p_region
	cell = region.size_m / float(RESOLUTION - 1)
	origin = region.center() - Vector3(region.size_m, 0.0, region.size_m) * 0.5
	_noise = FastNoiseLite.new()
	_noise.seed = NOISE_SEED
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0018
	_noise.fractal_octaves = 4


## Builds terrain, markers and lights under parent. Returns self for queries.
func build(parent: Node3D) -> RegionWorld:
	TestRange.build_environment(parent)
	_fill_heights()
	_build_terrain(parent)
	_build_nodes(parent)
	return self


## Ground height at a world position (bilinear between samples).
func height_at(world: Vector3) -> float:
	var fx: float = clampf((world.x - origin.x) / cell, 0.0, RESOLUTION - 1.001)
	var fz: float = clampf((world.z - origin.z) / cell, 0.0, RESOLUTION - 1.001)
	var ix: int = int(fx)
	var iz: int = int(fz)
	var tx: float = fx - ix
	var tz: float = fz - iz
	var a: float = lerpf(heights[iz * RESOLUTION + ix], heights[iz * RESOLUTION + ix + 1], tx)
	var b: float = lerpf(heights[(iz + 1) * RESOLUTION + ix], heights[(iz + 1) * RESOLUTION + ix + 1], tx)
	return lerpf(a, b, tz)


## Natural ground before roads and pads: rolling tundra dropping to a flat
## frozen bay east of the main road (the Shelf's shortcut runs over it).
func _natural(x: float, z: float) -> float:
	var h: float = (_noise.get_noise_2d(x, z) * 0.5 + 0.5) * HILL_HEIGHT
	if region.region == DataTypes.Region.COASTAL_SHELF:
		# Elliptic bay with a ragged, noise-warped shoreline.
		var e: float = Vector2((x - 720.0) / 540.0, (z + 980.0) / 880.0).length()
		e += _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.18
		h = lerpf(h, -1.5, smoothstep(1.0, 0.85, e))
	return h


func _fill_heights() -> void:
	heights.resize(RESOLUTION * RESOLUTION)
	colors.resize(RESOLUTION * RESOLUTION)
	var snow := Color(0.86, 0.9, 0.95)
	var ice := Color(0.55, 0.68, 0.8)
	var road_tint: Array[Color] = [Color(0.6, 0.58, 0.55), Color(0.68, 0.7, 0.74), Color(0.72, 0.62, 0.55)]
	var pads: Array[Vector3] = []
	for node: StringName in region.node_ids():
		var p: Vector3 = region.node_position(node)
		p.y = _natural(p.x, p.z)
		pads.append(p)
	var segments: Array[PackedVector3Array] = []
	for road: RegionRoad in region.roads:
		var a: Vector3 = region.node_position(road.from)
		var b: Vector3 = region.node_position(road.to)
		a.y = _natural(a.x, a.z)
		b.y = _natural(b.x, b.z)
		segments.append(PackedVector3Array([a, b]))
	for iz: int in RESOLUTION:
		var z: float = origin.z + iz * cell
		for ix: int in RESOLUTION:
			var x: float = origin.x + ix * cell
			var h: float = _natural(x, z)
			var color: Color = snow.lerp(ice, clampf(-h / 1.5, 0.0, 1.0))
			for si: int in segments.size():
				var seg: PackedVector3Array = segments[si]
				var ab: Vector2 = Vector2(seg[1].x - seg[0].x, seg[1].z - seg[0].z)
				var t: float = clampf(Vector2(x - seg[0].x, z - seg[0].z).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var d: float = Vector2(x - seg[0].x - ab.x * t, z - seg[0].z - ab.y * t).length()
				if d < ROAD_HALF_WIDTH + ROAD_SHOULDER:
					var road_h: float = lerpf(seg[0].y, seg[1].y, t)
					h = lerpf(road_h, h, smoothstep(ROAD_HALF_WIDTH, ROAD_HALF_WIDTH + ROAD_SHOULDER, d))
					color = road_tint[region.roads[si].kind].lerp(color, smoothstep(ROAD_HALF_WIDTH * 0.5, ROAD_HALF_WIDTH * 1.5, d))
			for pad: Vector3 in pads:
				var d: float = Vector2(x - pad.x, z - pad.z).length()
				if d < PAD_RADIUS + PAD_SHOULDER:
					h = lerpf(pad.y, h, smoothstep(PAD_RADIUS, PAD_RADIUS + PAD_SHOULDER, d))
			heights[iz * RESOLUTION + ix] = h
			colors[iz * RESOLUTION + ix] = color


func _build_terrain(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.collision_layer = Crawler.WORLD_LAYER
	body.collision_mask = 0
	parent.add_child(body)

	var shape := HeightMapShape3D.new()
	shape.map_width = RESOLUTION
	shape.map_depth = RESOLUTION
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	# HeightMapShape3D is centred on its node and spaced 1 unit per sample.
	collision.position = region.center()
	collision.scale = Vector3(cell, 1.0, cell)
	body.add_child(collision)

	var verts := PackedVector3Array()
	verts.resize(RESOLUTION * RESOLUTION)
	for iz: int in RESOLUTION:
		for ix: int in RESOLUTION:
			verts[iz * RESOLUTION + ix] = Vector3(origin.x + ix * cell, heights[iz * RESOLUTION + ix], origin.z + iz * cell)
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for iz: int in RESOLUTION:
		for ix: int in RESOLUTION:
			var l: float = heights[iz * RESOLUTION + maxi(ix - 1, 0)]
			var r: float = heights[iz * RESOLUTION + mini(ix + 1, RESOLUTION - 1)]
			var d: float = heights[maxi(iz - 1, 0) * RESOLUTION + ix]
			var u: float = heights[mini(iz + 1, RESOLUTION - 1) * RESOLUTION + ix]
			normals[iz * RESOLUTION + ix] = Vector3(l - r, 2.0 * cell, d - u).normalized()
	var indices := PackedInt32Array()
	indices.resize((RESOLUTION - 1) * (RESOLUTION - 1) * 6)
	var k: int = 0
	for iz: int in RESOLUTION - 1:
		for ix: int in RESOLUTION - 1:
			var i: int = iz * RESOLUTION + ix
			indices[k] = i
			indices[k + 1] = i + 1
			indices[k + 2] = i + RESOLUTION
			indices[k + 3] = i + 1
			indices[k + 4] = i + RESOLUTION + 1
			indices[k + 5] = i + RESOLUTION
			k += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ground := _material(Color.WHITE, 0.95)
	ground.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, ground)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)


## Placeholder blocks with labels: where the location scenes will stand.
func _build_nodes(parent: Node3D) -> void:
	var grey := _material(Color(0.32, 0.33, 0.35), 0.7)
	for s: RegionSlot in region.slots:
		_marker(parent, s.position, Vector3(14.0, 7.0, 10.0), grey,
				"%s\n%s" % [s.id, DataTypes.PoiFamily.keys()[s.family]])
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
