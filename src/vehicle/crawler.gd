class_name Crawler
extends RigidBody3D
## The KV-4 "Mammoth" tracked crawler.
##
## Networking: the host simulates the physics; clients receive timestamped
## snapshots (pose, velocities, felt acceleration) through a
## MultiplayerSynchronizer and play them back through a SnapshotBuffer,
## slightly in the past, so uneven packets never show as jitter.
##
## Interior: players never stand on this moving body. They walk inside a static
## copy of the interior (the "interior proxy", see `interior_space`), and their
## avatars are drawn at `interior_to_world(...)`. This removes jitter, floor
## clipping and being flung out on turns, at the cost of players not feeling
## inertia physically. `felt_acceleration_at()` gives them back the forces a
## crew member would feel (braking, turns, slopes, bumps), see Player.

## Host: a crew member passed through the rear hatch (VehicleSystems lets heat out).
signal hatch_used

const WORLD_LAYER: int = 1 << 0
const INTERIOR_LAYER: int = 1 << 1
const VEHICLE_LAYER: int = 1 << 3
## Drive input from the driver expires after this long without updates.
const INPUT_TIMEOUT_MSEC: int = 400
const NET_SEND_INTERVAL: float = 1.0 / 30.0
## Low-pass time constant for measured acceleration, s. Raycast suspension is
## noisy tick to tick; this keeps only what a body would actually feel.
const ACCEL_FILTER_TAU: float = 0.08
## Extra float index of felt acceleration inside a snapshot.
const EXTRA_FELT: int = 0
## Extra float index of the hitch angles (yaw, pitch, 0) inside a snapshot.
const EXTRA_JOINT: int = 3


## Testing only: old behaviour (chase the newest packet) for A/B comparison.
static var naive_smoothing: bool = false

var config: CrawlerConfig
## Static node holding interior collision. Its global transform never changes.
var interior_space: Node3D
var driver_seat: Seat
var hatch: Hatch
var signals: CrawlerSignals
## Hitch between tractor and living module; the host steers it, clients replay it.
var articulation: Articulation = Articulation.new()
## Model, interior shell and all purely visual animation (tracks, wheels, smoke, lights).
var visuals: CrawlerVisuals
## Host only: while true the tracks ignore drive input (briefing, result screen).
var controls_locked: bool = false
## Host only, set by VehicleSystems: no engine, no drive; extra track force (traction line).
var engine_running: bool = true
var drive_multiplier: float = 1.0
## Fuel, generator, heat. Attached by whoever builds the match (see main.gd); may be null.
var systems: VehicleSystems
## Physical cargo of the match (CargoManager sets this); may be null.
var cargo: CargoManager
## Roof searchlight turret and the navigator seat (SearchlightControl).
var searchlight: SearchlightControl
## Host only: how many times the horn sounded (tests).
var stat_horns: int = 0

## Replicated from the host.
var driver_peer_id: int = 0
var net_state: PackedFloat64Array = PackedFloat64Array():
	set = _set_net_state
## Client-side playback of host snapshots.
var net_buffer: SnapshotBuffer = SnapshotBuffer.new()

var throttle: float = 0.0
var steer: float = 0.0
var _last_input_msec: int = 0
var _ray_origins: PackedVector3Array = PackedVector3Array()
var _grounded_contacts: int = 0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
## Host simulation clock, advanced per physics tick. Stamps snapshots.
var _sim_time: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
## Filtered centre-of-mass acceleration (world) on the host.
var _accel: Vector3 = Vector3.ZERO
## Current state as seen on this peer (simulated on host, replayed on clients).
var _velocity: Vector3 = Vector3.ZERO
var _angular_velocity: Vector3 = Vector3.ZERO
## Specific force at the centre of mass in crawler-local frame (gravity minus
## acceleration). At rest on flat ground: (0, -g, 0).
var _felt: Vector3 = Vector3.ZERO
var _rear_collision: CollisionShape3D
var _rear_collision_rest: Transform3D


## Builds collision, visuals, interior proxy and sync. Call once, after both this
## node and `p_interior` are in the tree. Must run identically on every peer.
func build(p_config: CrawlerConfig, p_interior: Node3D) -> void:
	config = p_config
	interior_space = p_interior
	mass = config.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = config.center_of_mass
	collision_layer = VEHICLE_LAYER
	collision_mask = WORLD_LAYER
	can_sleep = false
	net_buffer.send_interval = NET_SEND_INTERVAL
	_felt = Vector3(0.0, -_gravity, 0.0)

	_build_chassis_collision()
	_build_visuals()
	signals = CrawlerSignals.new()
	signals.name = "Signals"
	add_child(signals)
	signals.build(config.hull_size)
	_build_interior_proxy()
	_build_ray_origins()
	_build_synchronizer()
	_apply_network_role()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


## Maps a transform from interior-proxy space into the world, at the crawler's
## current (render-interpolated) pose.
## Points in the living module follow the bent hitch.
func interior_to_world(interior_xf: Transform3D) -> Transform3D:
	var local: Transform3D = interior_space.global_transform.affine_inverse() * interior_xf
	if CrawlerLayout.in_rear_section(local.origin):
		local = rear_section_transform() * local
	return get_global_transform_interpolated() * local


## Adds a crawler-local visual (positioned at rest) so it bends with the
## living module when it sits behind the hitch. Use instead of add_child for
## anything drawn inside or on the crawler.
func attach_visual(node: Node3D, fallback_parent: Node) -> void:
	if visuals != null and visuals.rear_anchor != null and CrawlerLayout.in_rear_section(node.position):
		visuals.rear_anchor.add_child(node)
	else:
		fallback_parent.add_child(node)


## True when the furnished interior (props) is drawn; systems then skip their placeholder boxes.
func has_furnished_interior() -> bool:
	return visuals != null and visuals.furnishing != null and visuals.furnishing.has_props()


## Crawler-local transform of the living module: rest pose -> bent about the hitch.
func rear_section_transform() -> Transform3D:
	return articulation.rear_transform(CrawlerLayout.hitch_point())


## Crawler velocity on this peer (world frame). Valid on clients too.
func current_velocity() -> Vector3:
	return _velocity


## Crawler angular velocity on this peer (world frame). Valid on clients too.
func current_angular_velocity() -> Vector3:
	return _angular_velocity


## Physics-step pose of a crawler-local point in the world (for gameplay, not rendering).
## Points behind the hitch (hatch, rear wall) follow the bent living module.
func local_to_world(local_point: Vector3) -> Vector3:
	if CrawlerLayout.in_rear_section(local_point):
		return global_transform * (rear_section_transform() * local_point)
	return global_transform * local_point


## Interior-proxy global position of a crawler-local point.
func local_to_interior(local_point: Vector3) -> Vector3:
	return interior_space.global_transform * local_point


func speed_kmh() -> float:
	return _velocity.length() * 3.6


## What a body at `local_point` (crawler-local, metres) feels, in crawler-local
## frame, m/s^2: gravity, minus the hull's acceleration, plus centrifugal push
## from turning. At rest on flat ground this is (0, -g, 0); hard braking adds a
## forward component, a slope adds a downhill one.
func felt_acceleration_at(local_point: Vector3) -> Vector3:
	var omega: Vector3 = global_basis.inverse() * _angular_velocity
	var r: Vector3 = local_point - center_of_mass
	# Centripetal acceleration of that point is w x (w x r); the body feels its opposite.
	return _felt - omega.cross(omega.cross(r))


## Converts an interior-proxy position into crawler-local coordinates.
func interior_to_local(interior_point: Vector3) -> Vector3:
	return interior_space.global_transform.affine_inverse() * interior_point


func is_grounded() -> bool:
	return _grounded_contacts > 0


## Host only: put the crawler at `xf`, at rest, with nobody driving (new match).
func reset_to(xf: Transform3D) -> void:
	if not multiplayer.is_server():
		return
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	global_transform = xf
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_velocity = Vector3.ZERO
	_accel = Vector3.ZERO
	articulation.reset()
	_release_driver()
	reset_physics_interpolation()


# --- RPCs (host is authoritative) -------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request_driver_seat() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var player := interior_space.get_node_or_null(str(sender)) as Player
	if player != null and player.outside:
		return  # the seat is inside
	if driver_peer_id == 0:
		driver_peer_id = sender


@rpc("any_peer", "call_local", "reliable")
func request_leave_driver_seat() -> void:
	if not multiplayer.is_server():
		return
	if driver_peer_id == multiplayer.get_remote_sender_id():
		_release_driver()


## Only the driver can sound the horn; the host plays it on every peer.
@rpc("any_peer", "call_local", "reliable")
func request_horn() -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != driver_peer_id or signals.is_horn_playing():
		return
	stat_horns += 1
	_play_horn.rpc()


@rpc("authority", "call_local", "reliable")
func _play_horn() -> void:
	signals.sound_horn()


@rpc("any_peer", "call_local", "unreliable_ordered")
func submit_drive_input(p_throttle: float, p_steer: float) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != driver_peer_id:
		return
	throttle = clampf(p_throttle, -1.0, 1.0)
	steer = clampf(p_steer, -1.0, 1.0)
	_last_input_msec = Time.get_ticks_msec()


# --- Simulation -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		if controls_locked or not engine_running or Time.get_ticks_msec() - _last_input_msec > INPUT_TIMEOUT_MSEC:
			throttle = 0.0
			steer = 0.0
		_update_host_state(delta)
	elif naive_smoothing:
		if not net_state.is_empty():
			var target: Transform3D = SnapshotBuffer.transform_of(net_state)
			global_transform = global_transform.interpolate_with(target, clampf(delta * 18.0, 0.0, 1.0))
	else:
		_apply_snapshot(net_buffer.sample(delta))


func _update_host_state(delta: float) -> void:
	_sim_time += delta
	_velocity = linear_velocity
	_angular_velocity = angular_velocity
	var raw_accel: Vector3 = (_velocity - _prev_velocity) / delta
	_prev_velocity = _velocity
	_accel = _accel.lerp(raw_accel, 1.0 - exp(-delta / ACCEL_FILTER_TAU))
	_felt = global_basis.inverse() * (Vector3(0.0, -_gravity, 0.0) - _accel)
	_steer_hitch(delta)
	net_state = SnapshotBuffer.pack(_sim_time, global_transform, _velocity, _angular_velocity,
			PackedFloat64Array([_felt.x, _felt.y, _felt.z, articulation.yaw, articulation.pitch, 0.0]))


## Host: the hitch follows the driven curve; the module pitches onto the ground
## under its rear end. Then the rear collision box bends with it.
func _steer_hitch(delta: float) -> void:
	var inv: Basis = global_basis.inverse()
	var forward_speed: float = -(inv * _velocity).z
	var yaw_rate: float = (inv * _angular_velocity).y
	var pivot: Vector3 = CrawlerLayout.hitch_point()
	var rest_end: Vector3 = CrawlerLayout.rear_ground_point()
	# Ground under the rear end with the current yaw (pitch left out on purpose).
	var flat_end: Vector3 = (Transform3D(Basis(Vector3.UP, articulation.yaw), pivot) * Transform3D(Basis.IDENTITY, -pivot)) * rest_end
	var pitch_target: float = articulation.pitch
	if is_inside_tree():
		var from: Vector3 = global_transform * (flat_end + Vector3(0.0, 3.0, 0.0))
		var to: Vector3 = global_transform * (flat_end - Vector3(0.0, 3.0, 0.0))
		var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER, [get_rid()])
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var rise: float = (global_transform.affine_inverse() * (hit["position"] as Vector3)).y - rest_end.y
			pitch_target = Articulation.target_pitch(rise, rest_end.z - pivot.z)
	articulation.step(delta, Articulation.target_yaw(forward_speed, yaw_rate), pitch_target)
	if _rear_collision != null:
		# Yaw only: a pitched box would dig into the ground the suspension rays hold us above.
		var bend := Transform3D(Basis(Vector3.UP, articulation.yaw), pivot) * Transform3D(Basis.IDENTITY, -pivot)
		_rear_collision.transform = bend * _rear_collision_rest


func _apply_snapshot(s: PackedFloat64Array) -> void:
	if s.is_empty():
		return
	global_transform = SnapshotBuffer.transform_of(s)
	_velocity = SnapshotBuffer.velocity_of(s)
	_angular_velocity = SnapshotBuffer.angular_velocity_of(s)
	_felt = SnapshotBuffer.extra_vector_of(s, EXTRA_FELT)
	var joint: Vector3 = SnapshotBuffer.extra_vector_of(s, EXTRA_JOINT)
	articulation.yaw = joint.x
	articulation.pitch = joint.y


func _set_net_state(value: PackedFloat64Array) -> void:
	net_state = value
	if is_inside_tree() and not multiplayer.is_server():
		net_buffer.receive(value)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if freeze:
		return
	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	var xf: Transform3D = state.transform
	var up: Vector3 = xf.basis.y
	var forward: Vector3 = -xf.basis.z
	var right: Vector3 = xf.basis.x
	var ray_length: float = config.suspension_rest_length + config.wheel_radius
	var drive_per_contact: float = config.max_drive_force * drive_multiplier / float(config.wheels_per_side)
	var forward_speed: float = state.linear_velocity.dot(forward)
	var coasting: bool = absf(throttle) < 0.05 and absf(steer) < 0.05
	var drag: float = config.brake_grip if coasting else config.rolling_resistance
	var exclude: Array[RID] = [get_rid()]
	_grounded_contacts = 0

	for local_origin: Vector3 in _ray_origins:
		var origin: Vector3 = xf * local_origin
		var query := PhysicsRayQueryParameters3D.create(origin, origin - up * ray_length, WORLD_LAYER, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		_grounded_contacts += 1
		var hit_position: Vector3 = hit["position"]
		var compression: float = ray_length - origin.distance_to(hit_position)
		var offset: Vector3 = origin - xf.origin
		var point_velocity: Vector3 = state.get_velocity_at_local_position(offset)

		# Suspension spring + damper.
		var load: float = compression * config.spring_stiffness - point_velocity.dot(up) * config.damping
		load = maxf(load, 0.0)
		state.apply_force(up * load, offset)

		# Tracks: differential (skid) steering. Left side is -X.
		var side: float = signf(local_origin.x)
		var track_input: float = clampf(throttle - steer * side, -1.0, 1.0)
		var limiter: float = 1.0
		if track_input * forward_speed > 0.0:
			limiter = clampf(1.0 - absf(forward_speed) / config.max_speed, 0.0, 1.0)
		var traction: Vector3 = forward * track_input * drive_per_contact * limiter
		traction -= right * point_velocity.dot(right) * config.lateral_grip
		traction -= forward * point_velocity.dot(forward) * drag
		var max_traction: float = load * config.friction_coefficient
		if traction.length() > max_traction:
			traction = traction.normalized() * max_traction
		state.apply_force(traction, hit_position - xf.origin)

	if _grounded_contacts > 0:
		var ground_ratio: float = float(_grounded_contacts) / float(_ray_origins.size())
		state.apply_torque(-up * steer * config.turn_assist_torque * ground_ratio)


# --- Building ---------------------------------------------------------------

## Two boxes split at the hitch: the tractor's and the living module's, which
## swings with the hitch yaw (see _steer_hitch).
func _build_chassis_collision() -> void:
	var half: Vector3 = config.hull_size * 0.5
	var hitch_z: float = clampf(CrawlerLayout.hitch_point().z, -half.z + 1.0, half.z - 1.0)
	var front := _box_collision(AABB(Vector3(-half.x, -half.y, -half.z), Vector3(config.hull_size.x, config.hull_size.y, hitch_z + half.z)))
	front.name = "Chassis"
	add_child(front)
	_rear_collision = _box_collision(AABB(Vector3(-half.x, -half.y, hitch_z), Vector3(config.hull_size.x, config.hull_size.y, half.z - hitch_z)))
	_rear_collision.name = "ChassisRear"
	add_child(_rear_collision)
	_rear_collision_rest = _rear_collision.transform


func _build_visuals() -> void:
	visuals = CrawlerVisuals.new()
	visuals.name = "Visuals"
	add_child(visuals)
	visuals.build(self)


func _build_interior_proxy() -> void:
	var walls := StaticBody3D.new()
	walls.name = "CrawlerInterior"
	walls.collision_layer = INTERIOR_LAYER
	walls.collision_mask = 0
	interior_space.add_child(walls)
	for piece: CrawlerLayout.Piece in CrawlerLayout.pieces(config.hull_size):
		walls.add_child(_box_collision(piece.box))

	for box: AABB in CrawlerLayout.furniture_boxes():
		walls.add_child(_box_collision(box))

	driver_seat = Seat.new()
	driver_seat.name = "DriverSeat"
	driver_seat.crawler = self
	driver_seat.collision_layer = INTERIOR_LAYER
	driver_seat.collision_mask = 0
	var seat_box: AABB = CrawlerLayout.driver_seat_box(config.hull_size)
	driver_seat.add_child(_box_collision(seat_box))
	interior_space.add_child(driver_seat)
	var seat_top: Vector3 = seat_box.get_center() + Vector3(0.0, seat_box.size.y * 0.5, 0.0)
	driver_seat.sit_position = interior_space.global_transform * seat_top

	hatch = Hatch.new()
	hatch.name = "Hatch"
	hatch.crawler = self
	hatch.collision_layer = INTERIOR_LAYER
	hatch.collision_mask = 0
	hatch.add_child(_box_collision(CrawlerLayout.hatch_box(config.hull_size)))
	interior_space.add_child(hatch)


func _build_ray_origins() -> void:
	var hz: float = config.hull_size.z * 0.5
	var y: float = -config.hull_size.y * 0.5 + config.ray_height
	var n: int = config.wheels_per_side
	for side: float in [-1.0, 1.0]:
		for i: int in n:
			var z: float = lerpf(-hz + 1.0, hz - 1.0, float(i) / float(n - 1))
			_ray_origins.append(Vector3(side * config.track_half_width, y, z))


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	var transform_path := NodePath(".:net_state")
	var driver_path := NodePath(".:driver_peer_id")
	replication.add_property(transform_path)
	replication.property_set_replication_mode(transform_path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	replication.add_property(driver_path)
	replication.property_set_replication_mode(driver_path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = NET_SEND_INTERVAL
	sync.delta_interval = NET_SEND_INTERVAL
	add_child(sync)


func _apply_network_role() -> void:
	if multiplayer.is_server():
		freeze = false
	else:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true


func _release_driver() -> void:
	driver_peer_id = 0
	throttle = 0.0
	steer = 0.0


func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server() and driver_peer_id == peer_id:
		_release_driver()


static func _box_collision(box: AABB) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = box.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = box.get_center()
	return collision
