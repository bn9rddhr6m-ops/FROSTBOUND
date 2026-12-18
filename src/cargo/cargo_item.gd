class_name CargoItem
extends RigidBody3D
## One physical piece of cargo: a fuel can, a crate, a contract box.
##
## Where it lives: outside in the world, or inside the cabin's interior proxy
## (`inside`), drawn in the world through Crawler.interior_to_world like the crew.
##
## Who moves it: the host simulates loose cargo and replicates snapshots that
## clients replay through a SnapshotBuffer. Carried cargo is not simulated at
## all: every peer places it at the carriers' hands as that peer sees them
## (CargoManager.hold_transform), so a carrier never sees lag in their own
## hands. Secured cargo is pinned to its tie-down slot.
##
## Inside the moving crawler, loose cargo feels the crawler's motion
## (Crawler.felt_acceleration_at) and slides; hard knocks cost integrity.

const LAYER: int = 1 << 4
## Velocity change in one step above which a knock damages the cargo, m/s.
const KNOCK_THRESHOLD: float = 3.0
const KNOCK_DAMAGE_PER_MPS: float = 6.0
## Loose snow and steel floors: low friction so hard braking moves crates.
const FRICTION: float = 0.3
const SEND_INTERVAL: float = 1.0 / 20.0

var data: CargoData
var net_id: int = 0
var crawler: Crawler
var manager: CargoManager

## Replicated from the host.
var inside: bool = false:
	set = _set_inside
var holders: PackedInt32Array = PackedInt32Array():
	set = _set_holders
## Tie-down slot index while secured in the cabin, -1 when loose.
var slot: int = -1:
	set = _set_slot
var integrity: float = 100.0
## Fuel left in a can, litres.
var litres: float = 0.0
var net_state: PackedFloat64Array = PackedFloat64Array():
	set = _set_net_state

var net_buffer: SnapshotBuffer = SnapshotBuffer.new()
var _visual: Node3D
var _sim_time: float = 0.0
var _send_timer: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
## Test stats (host): how far it slid while loose inside.
var stat_slide: float = 0.0
var stat_knocks: int = 0


## Called by CargoManager's spawn function, identically on every peer.
func setup(p_data: CargoData, p_id: int, p_manager: CargoManager, xf: Transform3D, p_inside: bool) -> void:
	data = p_data
	net_id = p_id
	manager = p_manager
	crawler = manager.crawler
	name = "C%d" % net_id
	transform = xf
	mass = data.mass_kg
	integrity = data.max_integrity
	litres = data.fuel_litres
	continuous_cd = data.size.length() < 0.6
	can_sleep = true
	var material := PhysicsMaterial.new()
	material.friction = FRICTION
	physics_material_override = material
	net_buffer.send_interval = SEND_INTERVAL

	var shape := BoxShape3D.new()
	shape.size = data.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	_build_visual()
	_build_synchronizer()
	inside = p_inside


func _ready() -> void:
	_apply_mode()


func is_carried() -> bool:
	return not holders.is_empty()


func is_secured() -> bool:
	return slot >= 0


## Lifted off the ground: enough hands for its weight.
func is_lifted() -> bool:
	return holders.size() >= data.carriers


func is_fuel() -> bool:
	return data.category == DataTypes.CargoCategory.FUEL


func describe() -> String:
	var text: String = data.display_name
	if is_fuel():
		text += " (%d л)" % roundi(litres)
	if integrity < data.max_integrity * 0.95:
		text += ", ціле на %d%%" % roundi(100.0 * integrity / data.max_integrity)
	return text


# --- Simulation -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_carried():
		global_transform = manager.hold_transform(self)
		return
	if is_secured():
		global_transform = manager.slot_transform(slot, data)
		return
	if not multiplayer.is_server():
		_apply_snapshot(net_buffer.sample(delta))
		return
	_sim_time += delta
	if inside and crawler != null:
		# The proxy floor never moves, so push the crate with what the crawler's motion would do.
		var felt: Vector3 = crawler.interior_space.global_basis \
				* crawler.felt_acceleration_at(crawler.interior_to_local(global_position))
		var push: Vector3 = felt - Vector3(0.0, -_gravity, 0.0)
		if push.length() > 0.3:
			sleeping = false
			apply_central_force(push * mass)
		stat_slide += Vector3(linear_velocity.x, 0.0, linear_velocity.z).length() * delta
	var knock: float = (linear_velocity - _prev_velocity).length()
	_prev_velocity = linear_velocity
	if knock > KNOCK_THRESHOLD:
		stat_knocks += 1
		integrity = maxf(integrity - (knock - KNOCK_THRESHOLD) * KNOCK_DAMAGE_PER_MPS, 0.0)
	_send_timer -= delta
	if _send_timer <= 0.0 and (not sleeping or net_state.is_empty()):
		_send_timer = SEND_INTERVAL
		publish()


## Host: send the current pose to clients.
func publish() -> void:
	net_state = SnapshotBuffer.pack(_sim_time, global_transform, linear_velocity, angular_velocity)


func _apply_snapshot(s: PackedFloat64Array) -> void:
	if not s.is_empty():
		global_transform = SnapshotBuffer.transform_of(s)


func _process(_delta: float) -> void:
	var xf: Transform3D = get_global_transform_interpolated()
	_visual.global_transform = crawler.interior_to_world(xf) if inside else xf


# --- State changes ----------------------------------------------------------

func _apply_mode() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = not multiplayer.is_server() or is_carried() or is_secured()
	collision_layer = 0 if is_carried() else LAYER
	collision_mask = LAYER | (Crawler.INTERIOR_LAYER if inside else Crawler.WORLD_LAYER | Crawler.VEHICLE_LAYER)
	_prev_velocity = Vector3.ZERO
	reset_physics_interpolation()


func _set_inside(value: bool) -> void:
	var changed: bool = value != inside
	inside = value
	if changed and is_inside_tree():
		net_buffer.clear()
		_apply_mode()


func _set_holders(value: PackedInt32Array) -> void:
	holders = value
	if is_inside_tree():
		# Released: start fresh from the drop point, not from where it was picked up.
		net_buffer.clear()
		_apply_mode()


func _set_slot(value: int) -> void:
	slot = value
	if is_inside_tree():
		net_buffer.clear()
		_apply_mode()


func _set_net_state(value: PackedFloat64Array) -> void:
	net_state = value
	if is_inside_tree() and not multiplayer.is_server():
		net_buffer.receive(value)


# --- Building ---------------------------------------------------------------

func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	_visual.top_level = true
	_visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_visual)
	var size: Vector3 = data.size
	if data.category == DataTypes.CargoCategory.FUEL:
		_build_jerrycan(size)
	else:
		_build_crate(size)


## Shared look per category: crates are planked wood stained in the category's
## colour; fuel cans are painted steel.
static var _materials: Dictionary = {}


static func _shared_material(key: String, tint: Color) -> StandardMaterial3D:
	var id: String = "%s_%s" % [key, tint.to_html()]
	if _materials.has(id):
		return _materials[id]
	var m := StandardMaterial3D.new()
	var dir: String = "res://assets/vehicles/kv4_mammoth/interior/"
	var tex: String = "wood" if key == "wood" else "dark_steel"
	m.albedo_texture = load(dir + tex + "_albedo.png") as Texture2D
	m.normal_enabled = true
	m.normal_texture = load(dir + tex + "_normal.png") as Texture2D
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / (0.6 if key == "wood" else 0.5)
	m.albedo_color = tint
	m.roughness = 0.8 if key == "wood" else 0.45
	m.metallic = 0.0 if key == "wood" else 0.5
	if key == "paint":
		m.albedo_texture = null
	_materials[id] = m
	return m


func _part(mesh: PrimitiveMesh, material: Material, offset: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = Transform3D(basis, offset)
	_visual.add_child(part)


func _box_part(size: Vector3, material: Material, offset: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(mesh, material, offset)


func _build_crate(size: Vector3) -> void:
	var tint: Color = _category_color(data.category).lerp(Color.WHITE, 0.45)
	_box_part(size, _shared_material("wood", tint), Vector3.ZERO)
	# Steel corner posts and two bands, a little proud of the planks.
	var steel := _shared_material("steel", Color(0.45, 0.45, 0.45))
	var e: float = 0.035
	var h := size * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box_part(Vector3(e, size.y + 0.01, e), steel, Vector3(sx * (h.x - e * 0.5 + 0.005), 0.0, sz * (h.z - e * 0.5 + 0.005)))
	for sy: float in [-1.0, 1.0]:
		_box_part(Vector3(size.x + 0.012, 0.03, size.z + 0.012), steel, Vector3(0.0, sy * (h.y - 0.05), 0.0))
	# Rope handles on the ends.
	var rope := _shared_material("wood", Color(0.75, 0.65, 0.45))
	for sx: float in [-1.0, 1.0]:
		var loop := TorusMesh.new()
		loop.inner_radius = 0.035
		loop.outer_radius = 0.05
		loop.rings = 12
		loop.ring_segments = 6
		_part(loop, rope, Vector3(sx * (h.x + 0.01), h.y * 0.35, 0.0), Basis(Vector3.BACK, PI * 0.5))


func _build_jerrycan(size: Vector3) -> void:
	var paint := _shared_material("paint", _category_color(data.category))
	var h := size * 0.5
	_box_part(size - Vector3(0.0, 0.04, 0.0), paint, Vector3(0.0, -0.02, 0.0))
	# Pressed X ribs on both faces, the triple handle and the spout cap.
	for sz: float in [-1.0, 1.0]:
		for sign: float in [-1.0, 1.0]:
			var rib := BoxMesh.new()
			rib.size = Vector3(0.025, size.y * 1.05, 0.012)
			_part(rib, paint, Vector3(0.0, -0.03, sz * h.z), Basis(Vector3.BACK, sign * atan2(size.x, size.y)))
	var dark := _shared_material("steel", Color(0.25, 0.25, 0.25))
	for k: int in 3:
		_box_part(Vector3(0.02, 0.05, 0.03), dark, Vector3(-h.x * 0.5 + h.x * 0.5 * k, h.y - 0.025, 0.0))
	_box_part(Vector3(size.x * 0.75, 0.02, 0.03), dark, Vector3(0.0, h.y, 0.0))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.025
	cap.bottom_radius = 0.03
	cap.height = 0.06
	cap.radial_segments = 12
	_part(cap, dark, Vector3(h.x - 0.05, h.y - 0.01, 0.0), Basis(Vector3.BACK, -0.6))


static func _category_color(category: DataTypes.CargoCategory) -> Color:
	match category:
		DataTypes.CargoCategory.FUEL:
			return Color(0.7, 0.12, 0.08)
		DataTypes.CargoCategory.SCRAP:
			return Color(0.4, 0.38, 0.35)
		DataTypes.CargoCategory.SUPPLIES:
			return Color(0.25, 0.4, 0.25)
		DataTypes.CargoCategory.CONTRACT:
			return Color(0.75, 0.6, 0.2)
		DataTypes.CargoCategory.ANOMALY:
			return Color(0.3, 0.6, 0.9)
	return Color(0.6, 0.6, 0.6)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	var watched: Array[String] = [".:inside", ".:holders", ".:slot", ".:integrity", ".:litres", ".:net_state"]
	for property: String in watched:
		var path := NodePath(property)
		replication.add_property(path)
		replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.delta_interval = SEND_INTERVAL
	add_child(sync)
