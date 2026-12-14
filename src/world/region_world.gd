class_name RegionWorld
extends RefCounted
## Builds a region's world from its RegionData and baked RegionTerrain:
## collision, the rendered landscape, the outpost and the exit beacon. Slots
## are filled per run by LocationLayer. The bake is shared data, so every peer
## stands on exactly the same ground.
##
## Rendering: the landscape is split into square chunks; each chunk has three
## flat grids of different density (LOD) that the terrain shader lifts to the
## baked heights. Godot's visibility ranges pick the grid by distance, so the
## whole 12x8 km map stays cheap while the ground near the crawler is detailed.

## Chunk side, metres.
const CHUNK_M: float = 512.0
## Quads per chunk side for each LOD, and where each LOD ends (metres).
const LOD_QUADS: PackedInt32Array = [128, 32, 8]
const LOD_END: PackedFloat32Array = [800.0, 3000.0, 30000.0]
## Rings of coarse chunks around the map: distant land on the horizon.
const APRON_CHUNKS: int = 8
## Fade between LODs, metres.
const LOD_MARGIN: float = 60.0
## Heights for culling boxes, metres.
const MIN_HEIGHT: float = -20.0
const MAX_HEIGHT: float = 1300.0
const SHADER: Shader = preload("res://src/world/shaders/terrain.gdshader")
const SKY_SHADER: Shader = preload("res://src/world/shaders/night_sky.gdshader")
const ROAD_HALF_WIDTH: float = 9.0
## Collision tile side in cells (a power of two).
const COLLISION_TILE: int = 512

## Height samples, row-major (z rows, x columns).
var heights: PackedFloat32Array = PackedFloat32Array()
var region: RegionData
var terrain: RegionTerrain
## Samples along x and along z.
var width: int = 0
var depth: int = 0
var cell: float = 4.0
## World position of sample (0, 0).
var origin: Vector3 = Vector3.ZERO
## Seconds the last build() took, for the log.
var build_seconds: float = 0.0


func _init(p_region: RegionData) -> void:
	region = p_region
	terrain = region.terrain
	assert(terrain != null, "region %s has no baked terrain (tools/terrain/bake.sh)" % region.id)
	width = terrain.height.get_width()
	depth = terrain.height.get_height()
	cell = terrain.cell
	origin = region.center() - Vector3((width - 1) * cell, 0.0, (depth - 1) * cell) * 0.5
	heights = terrain.height.get_data().to_float32_array()


## Builds terrain, markers and lights under parent. Returns self for queries.
func build(parent: Node3D) -> RegionWorld:
	var started: int = Time.get_ticks_msec()
	build_environment(parent)
	_build_collision(parent)
	# Nothing to draw on a headless server or in tests.
	if DisplayServer.get_name() != "headless":
		_build_landscape(parent)
	_build_nodes(parent)
	build_seconds = (Time.get_ticks_msec() - started) / 1000.0
	return self


## Polar night under a low moon: long shadows across the snow, a dark sky
## with a faint glow on the horizon, cold blue ambient and thin ground haze.
static func build_environment(parent: Node3D) -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Moonlit snow lights its own shadows: a cold, fairly strong ambient.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.31, 0.46)
	env.ambient_light_energy = 0.55
	env.ambient_light_sky_contribution = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.17, 0.24)
	env.fog_density = 0.00035
	env.fog_sky_affect = 0.25
	env.fog_height = 40.0
	env.fog_height_density = 0.004
	# Only FogVolumes (the depot's hangar haze) fill it; the open air keeps
	# the cheap depth fog.
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 96.0
	# Contact shadows and bounced light: corners, props on floors and rooms
	# lit by lamps read as solid instead of floating.
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.ssao_light_affect = 0.15
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	parent.add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.72, 0.8, 1.0)
	moon.light_energy = 0.9
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 1500.0
	moon.directional_shadow_blend_splits = true
	moon.rotation_degrees = Vector3(-19.0, 210.0, 0.0)
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	parent.add_child(moon)


## Ground height at a world position (bilinear between samples).
func height_at(world: Vector3) -> float:
	var fx: float = clampf((world.x - origin.x) / cell, 0.0, width - 1.001)
	var fz: float = clampf((world.z - origin.z) / cell, 0.0, depth - 1.001)
	var ix: int = int(fx)
	var iz: int = int(fz)
	var tx: float = fx - ix
	var tz: float = fz - iz
	var i: int = iz * width + ix
	var a: float = lerpf(heights[i], heights[i + 1], tx)
	var b: float = lerpf(heights[i + width], heights[i + width + 1], tx)
	return lerpf(a, b, tz)


## Collision as square tiles: Jolt builds a real height field only for
## square power-of-two(+1) maps, anything else turns into a slow triangle mesh.
func _build_collision(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.collision_layer = Crawler.WORLD_LAYER
	body.collision_mask = 0
	parent.add_child(body)
	var n: int = COLLISION_TILE + 1
	var tiles_x: int = ceili(float(width - 1) / COLLISION_TILE)
	var tiles_z: int = ceili(float(depth - 1) / COLLISION_TILE)
	for tz: int in tiles_z:
		for tx: int in tiles_x:
			var data := PackedFloat32Array()
			data.resize(n * n)
			for z: int in n:
				var row: int = mini(tz * COLLISION_TILE + z, depth - 1) * width
				for x: int in n:
					data[z * n + x] = heights[row + mini(tx * COLLISION_TILE + x, width - 1)]
			var shape := HeightMapShape3D.new()
			shape.map_width = n
			shape.map_depth = n
			shape.map_data = data
			var collision := CollisionShape3D.new()
			collision.shape = shape
			# HeightMapShape3D is centred on its node and spaced 1 unit per sample.
			collision.position = origin + Vector3((tx * COLLISION_TILE + COLLISION_TILE * 0.5) * cell, 0.0,
				(tz * COLLISION_TILE + COLLISION_TILE * 0.5) * cell)
			collision.scale = Vector3(cell, 1.0, cell)
			body.add_child(collision)


func _build_landscape(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Landscape"
	parent.add_child(root)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"height_map", ImageTexture.create_from_image(terrain.height))
	var mask: Image = terrain.mask.duplicate()
	mask.generate_mipmaps()
	material.set_shader_parameter(&"mask_map", ImageTexture.create_from_image(mask))
	material.set_shader_parameter(&"terrain_origin", Vector2(origin.x, origin.z))
	material.set_shader_parameter(&"terrain_samples", Vector2(width, depth))
	material.set_shader_parameter(&"cell", cell)
	material.set_shader_parameter(&"grain_normal", _noise_normal(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.02, 3, 6.0, 101))
	material.set_shader_parameter(&"drift_normal", _noise_normal(FastNoiseLite.TYPE_PERLIN, 0.012, 4, 9.0, 202))
	material.set_shader_parameter(&"rock_normal", _noise_normal(FastNoiseLite.TYPE_CELLULAR, 0.01, 4, 12.0, 303))
	var variation := NoiseTexture2D.new()
	variation.width = 512
	variation.height = 512
	variation.seamless = true
	variation.generate_mipmaps = true
	variation.noise = _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.008, 5, 404)
	material.set_shader_parameter(&"variation", variation)

	var meshes: Array[ArrayMesh] = []
	for quads: int in LOD_QUADS:
		meshes.append(_grid_mesh(quads))
	var size: Vector2 = Vector2((width - 1) * cell, (depth - 1) * cell)
	var chunks_x: int = ceili(size.x / CHUNK_M)
	var chunks_z: int = ceili(size.y / CHUNK_M)
	var aabb := AABB(Vector3(-CHUNK_M * 0.5, MIN_HEIGHT, -CHUNK_M * 0.5), Vector3(CHUNK_M, MAX_HEIGHT - MIN_HEIGHT, CHUNK_M))
	for cz: int in range(-APRON_CHUNKS, chunks_z + APRON_CHUNKS):
		for cx: int in range(-APRON_CHUNKS, chunks_x + APRON_CHUNKS):
			var center := Vector3(origin.x + (cx + 0.5) * CHUNK_M, 0.0, origin.z + (cz + 0.5) * CHUNK_M)
			# Outside the map only the coarsest grid: nobody drives there.
			var apron: bool = cx < 0 or cz < 0 or cx >= chunks_x or cz >= chunks_z
			for lod: int in meshes.size():
				if apron and lod < meshes.size() - 1:
					continue
				var instance := MeshInstance3D.new()
				instance.mesh = meshes[lod]
				instance.material_override = material
				instance.position = center
				instance.custom_aabb = aabb
				var first: bool = lod == 0 or apron
				instance.visibility_range_begin = 0.0 if first else LOD_END[lod - 1]
				instance.visibility_range_begin_margin = 0.0 if first else LOD_MARGIN
				instance.visibility_range_end = LOD_END[lod]
				instance.visibility_range_end_margin = LOD_MARGIN
				instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				# Far chunks are too coarse to self-shadow correctly.
				if lod > 0:
					instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(instance)


## A flat CHUNK_M square grid of quads x quads, plus a skirt ring (COLOR.r = 1)
## that the shader drops below the edge so neighbouring LODs leave no gaps.
static func _grid_mesh(quads: int) -> ArrayMesh:
	var n: int = quads + 1
	var step: float = CHUNK_M / quads
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for z: int in n:
		for x: int in n:
			verts.append(Vector3(-CHUNK_M * 0.5 + x * step, 0.0, -CHUNK_M * 0.5 + z * step))
			colors.append(Color(0, 0, 0))
			normals.append(Vector3.UP)
	for z: int in quads:
		for x: int in quads:
			var i: int = z * n + x
			indices.append_array([i, i + 1, i + n, i + 1, i + n + 1, i + n])
	# Skirt: a copy of the border vertices, joined to the border by a strip.
	var border: PackedInt32Array = []
	for x: int in n:
		border.append(x)
	for z: int in range(1, n):
		border.append(z * n + quads)
	for x: int in range(quads - 1, -1, -1):
		border.append(quads * n + x)
	for z: int in range(quads - 1, 0, -1):
		border.append(z * n)
	var base: int = verts.size()
	for i: int in border:
		verts.append(verts[i])
		colors.append(Color(1, 0, 0))
		normals.append(Vector3.UP)
	for k: int in border.size():
		var a: int = border[k]
		var b: int = border[(k + 1) % border.size()]
		var sa: int = base + k
		var sb: int = base + (k + 1) % border.size()
		indices.append_array([a, sa, b, b, sa, sb])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _noise(kind: FastNoiseLite.NoiseType, frequency: float, octaves: int, seed_value: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = kind
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.seed = seed_value
	return noise


static func _noise_normal(kind: FastNoiseLite.NoiseType, frequency: float, octaves: int, strength: float, seed_value: int) -> NoiseTexture2D:
	var texture := NoiseTexture2D.new()
	texture.width = 1024
	texture.height = 1024
	texture.seamless = true
	texture.as_normal_map = true
	texture.bump_strength = strength
	texture.generate_mipmaps = true
	texture.noise = _noise(kind, frequency, octaves, seed_value)
	return texture


## The fixed nodes. Slots are filled per run by LocationLayer.
func _build_nodes(parent: Node3D) -> void:
	var entry: Vector3 = region.entry_position
	PolarStation.build(parent, Vector3(entry.x, height_at(entry), entry.z), self)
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
