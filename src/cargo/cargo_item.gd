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
	var mesh := BoxMesh.new()
	mesh.size = data.size
	var material := StandardMaterial3D.new()
	material.albedo_color = _category_color(data.category)
	material.roughness = 0.7
	material.metallic = 0.3
	mesh.material = material
	var body := MeshInstance3D.new()
	body.mesh = mesh
	_visual.add_child(body)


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
