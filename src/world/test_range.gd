class_name TestRange
extends RefCounted
## Builds the prototype test map: a flat snowfield with ramps and ice blocks,
## polar-night lighting and fog. Deterministic (fixed seed), so every peer
## builds the same world. Replaced by real sector generation later.

const SEED: int = 4242
const SIZE: float = 600.0
const OBSTACLE_COUNT: int = 45
const CLEAR_RADIUS: float = 30.0
## Evac beacon straight ahead of the start (the crawler faces -Z).
const EVAC_POSITION: Vector3 = Vector3(0.0, 0.0, -160.0)
## Three full fuel cans behind the start (offsets from the crawler, its rear is +Z).
const FUEL_CACHE: Array[Vector3] = [Vector3(2.5, 0.0, 14.0), Vector3(3.3, 0.0, 14.0), Vector3(2.9, 0.0, 15.0)]
## Obstacles keep this far from the straight start-to-beacon lane, m.
const LANE_HALF_WIDTH: float = 12.0
## Tests (--bot-ram): a block of ice across the lane, 40 m ahead of the start.
static var ram_wall: bool = false


static func build(parent: Node3D) -> void:
	build_environment(parent)
	_build_ground(parent)
	_build_obstacles(parent)
	_build_evac_beacon(parent)
	if ram_wall:
		var wall := _box(parent, Vector3(16.0, 3.0, 2.0), _material(Color(0.55, 0.7, 0.8), 0.25))
		wall.name = "RamWall"
		wall.position = Vector3(0.0, 1.5, -40.0)


## Polar-night sky, ambient, fog and moonlight. Shared with the region maps.
static func build_environment(parent: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.035, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.5)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.52, 0.6)
	env.fog_density = 0.012
	env.glow_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	parent.add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.65, 0.75, 1.0)
	moon.light_energy = 0.3
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-35.0, 30.0, 0.0)
	parent.add_child(moon)


static func _build_ground(parent: Node3D) -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = Crawler.WORLD_LAYER
	ground.collision_mask = 0
	parent.add_child(ground)
	var shape := BoxShape3D.new()
	shape.size = Vector3(SIZE, 2.0, SIZE)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = -1.0
	ground.add_child(collision)
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	plane.material = _material(Color(0.82, 0.87, 0.92), 0.95)
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	ground.add_child(mesh)


static func _build_obstacles(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var ice := _material(Color(0.55, 0.7, 0.8), 0.25)
	var snow := _material(Color(0.78, 0.83, 0.88), 0.9)
	# A few long ramps to test suspension.
	for i: int in 6:
		var angle: float = TAU * float(i) / 6.0
		var pos := Vector3(cos(angle), 0.0, sin(angle)) * 60.0
		var ramp := _box(parent, Vector3(8.0, 1.0, 16.0), snow)
		ramp.position = pos + Vector3(0.0, 0.6, 0.0)
		ramp.rotation = Vector3(deg_to_rad(9.0), -angle + PI * 0.5, 0.0)
	# Scattered ice blocks.
	var placed: int = 0
	while placed < OBSTACLE_COUNT:
		var pos := Vector3(rng.randf_range(-SIZE * 0.4, SIZE * 0.4), 0.0, rng.randf_range(-SIZE * 0.4, SIZE * 0.4))
		if pos.length() < CLEAR_RADIUS:
			continue
		if absf(pos.x) < LANE_HALF_WIDTH and pos.z < 0.0 and pos.z > EVAC_POSITION.z - 30.0:
			continue
		var size := Vector3(rng.randf_range(1.0, 5.0), rng.randf_range(0.4, 3.5), rng.randf_range(1.0, 5.0))
		var block := _box(parent, size, ice)
		block.position = pos + Vector3(0.0, size.y * 0.4, 0.0)
		block.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		placed += 1


## A tall mast with a green light: the finish line of the prototype match.
static func _build_evac_beacon(parent: Node3D) -> void:
	var mast := _box(parent, Vector3(0.4, 12.0, 0.4), _material(Color(0.25, 0.25, 0.27), 0.6))
	mast.name = "EvacBeacon"
	mast.position = EVAC_POSITION + Vector3(8.0, 6.0, 0.0)
	var light := OmniLight3D.new()
	light.light_color = Color(0.3, 1.0, 0.45)
	light.light_energy = 8.0
	light.omni_range = 60.0
	light.position = Vector3(0.0, 6.5, 0.0)
	mast.add_child(light)


static func _box(parent: Node3D, size: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Crawler.WORLD_LAYER
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)
	parent.add_child(body)
	return body


static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
