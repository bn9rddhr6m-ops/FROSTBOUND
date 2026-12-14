class_name Player
extends CharacterBody3D
## A crew member. The body moves inside the static interior proxy (see Crawler);
## the avatar (mesh + camera) is drawn in the world at the matching spot.
##
## Networking: each peer owns its own Player (client-authoritative movement,
## fine for co-op). It sends timestamped snapshots; other peers replay them
## through a SnapshotBuffer so remote crew move smoothly, not in 30 Hz steps.
##
## Inertia: the body never rides a moving floor, so the crawler's motion is
## brought back on purpose. `Crawler.felt_acceleration_at()` gives the force a
## real crew member would feel; above `floor_grip` it pushes the player
## (stagger), and the head sways on a spring with it. See CrewMotionConfig.

const PLAYER_LAYER: int = 1 << 2
const WALK_SPEED: float = 3.2
const SPRINT_SPEED: float = 5.2
const ACCELERATION: float = 30.0
const JUMP_VELOCITY: float = 4.0
const EYE_HEIGHT: float = 1.6
const CAPSULE_HEIGHT: float = 1.8
const CAPSULE_RADIUS: float = 0.35
const MOUSE_SENSITIVITY: float = 0.0025
const INTERACT_RANGE: float = 2.2
const SUIT_COLOR: Color = Color(0.95, 0.45, 0.1)
const NET_SEND_INTERVAL: float = 1.0 / 30.0
const MOTION: CrewMotionConfig = preload("res://resources/crew/default_crew_motion.tres")
## Felt-acceleration point above the feet (roughly the body's centre), m.
const BODY_CENTRE: float = 0.9

## Replicated: head pitch, so others can see where you look.
var pitch: float = 0.0
## Replicated: timestamped state for remote playback (see SnapshotBuffer).
var net_state: PackedFloat64Array = PackedFloat64Array():
	set = _set_net_state
var net_buffer: SnapshotBuffer = SnapshotBuffer.new()
## Set by test harness: when non-zero, overrides driving input (x = throttle, y = steer).
var autopilot: Vector2 = Vector2.ZERO

var crawler: Crawler
var _spawn_position: Vector3
var _avatar: Node3D
var _head: Node3D
var _camera: Camera3D
var _hint: Label
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _sim_time: float = 0.0
## Own walking velocity (horizontal); the stagger push is added on top.
var _walk_velocity: Vector3 = Vector3.ZERO
## Push from the crawler's motion, interior frame, m/s.
var _stagger: Vector3 = Vector3.ZERO
## Head sway spring state, in m/s^2 of felt acceleration (player yaw frame).
var _sway: Vector3 = Vector3.ZERO
var _sway_speed: Vector3 = Vector3.ZERO
var _rumble_phase: float = 0.0

## Test stats.
var stat_max_stagger: float = 0.0
var stat_stagger_distance: float = 0.0


## Called by the spawner before the node enters the tree, identically on all peers.
func setup(peer_id: int, p_crawler: Crawler, spawn_position: Vector3) -> void:
	name = str(peer_id)
	crawler = p_crawler
	_spawn_position = spawn_position
	position = spawn_position
	collision_layer = PLAYER_LAYER
	collision_mask = Crawler.INTERIOR_LAYER

	var shape := CapsuleShape3D.new()
	shape.height = CAPSULE_HEIGHT
	shape.radius = CAPSULE_RADIUS
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = CAPSULE_HEIGHT * 0.5
	add_child(collision)

	_build_avatar()
	_build_synchronizer()
	set_multiplayer_authority(peer_id)


func is_local() -> bool:
	return is_multiplayer_authority()


func is_driving() -> bool:
	return crawler.driver_peer_id == get_multiplayer_authority()


func _ready() -> void:
	if is_local():
		_camera.current = true
		_avatar.get_node("Body").visible = false
		_build_hud()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not is_local():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		rotation.y -= motion.relative.x * MOUSE_SENSITIVITY
		pitch = clampf(pitch - motion.relative.y * MOUSE_SENSITIVITY, -1.45, 1.45)
	elif event is InputEventMouseButton and event.is_pressed():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed(&"interact"):
		var seat: Seat = crawler.driver_seat if is_driving() else _look_target()
		if seat != null:
			seat.interact(get_multiplayer_authority())


func _physics_process(delta: float) -> void:
	if not is_local():
		_apply_remote_snapshot(net_buffer.sample(delta))
		return
	_sim_time += delta
	if is_driving():
		global_position = crawler.driver_seat.sit_position
		velocity = Vector3.ZERO
		_walk_velocity = Vector3.ZERO
		_stagger = Vector3.ZERO
		_send_drive_input()
		_publish_state()
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_VELOCITY

	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var direction := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var speed: float = SPRINT_SPEED if Input.is_action_pressed(&"sprint") else WALK_SPEED
	var target := direction * speed
	_walk_velocity.x = move_toward(_walk_velocity.x, target.x, ACCELERATION * delta)
	_walk_velocity.z = move_toward(_walk_velocity.z, target.z, ACCELERATION * delta)
	_update_stagger(delta)
	velocity.x = _walk_velocity.x + _stagger.x
	velocity.z = _walk_velocity.z + _stagger.z
	move_and_slide()
	_absorb_wall_hits()
	_publish_state()

	# Safety net: should never happen inside a closed hull.
	if position.y < _spawn_position.y - 20.0:
		position = _spawn_position
		velocity = Vector3.ZERO


func _process(delta: float) -> void:
	_avatar.global_transform = crawler.interior_to_world(get_global_transform_interpolated())
	if is_local():
		_update_head_sway(delta)
	else:
		_head.rotation.x = pitch
	if _hint != null:
		_update_hint()


# --- Inertia ----------------------------------------------------------------

## Felt acceleration at this player's body centre, interior frame.
func _felt_here() -> Vector3:
	var local_point: Vector3 = crawler.interior_to_local(global_position + Vector3.UP * BODY_CENTRE)
	return crawler.interior_space.global_basis * crawler.felt_acceleration_at(local_point)


func _update_stagger(delta: float) -> void:
	var felt: Vector3 = _felt_here()
	var push := Vector3(felt.x, 0.0, felt.z)
	var push_accel := Vector3.ZERO
	if is_on_floor():
		var excess: float = push.length() - MOTION.floor_grip
		if excess > 0.0:
			push_accel = push.normalized() * excess * MOTION.floor_push_scale
		# Footing: the push decays like friction (steady drift = push / recovery).
		_stagger -= _stagger * minf(MOTION.stagger_recovery * delta, 1.0)
	else:
		push_accel = push * MOTION.air_push_scale
	_stagger += push_accel * delta
	_stagger = _stagger.limit_length(MOTION.max_stagger_speed)
	var stagger_speed: float = _stagger.length()
	stat_max_stagger = maxf(stat_max_stagger, stagger_speed)
	stat_stagger_distance += stagger_speed * delta


## A push into a wall stops there (no sliding along it forever).
func _absorb_wall_hits() -> void:
	for i: int in get_slide_collision_count():
		var normal: Vector3 = get_slide_collision(i).get_normal()
		if absf(normal.y) > 0.7:
			continue
		var into: float = _stagger.dot(normal)
		if into < 0.0:
			_stagger -= normal * into


## Head on a damped spring driven by felt acceleration: lurches forward when
## braking, leans out on turns, dips on bumps. Plus a light engine rumble.
func _update_head_sway(delta: float) -> void:
	var dt: float = minf(delta, 1.0 / 30.0)
	var felt: Vector3 = _felt_here() - Vector3(0.0, -_gravity, 0.0)
	var target: Vector3 = Basis(Vector3.UP, rotation.y).inverse() * felt
	var spring: Vector3 = (target - _sway) * MOTION.sway_stiffness - _sway_speed * MOTION.sway_damping
	_sway_speed += spring * dt
	_sway += _sway_speed * dt

	var offset: Vector3 = (_sway * MOTION.sway_offset_gain).limit_length(MOTION.max_sway_offset)
	var roll: float = clampf(-_sway.x * MOTION.sway_tilt_gain, -MOTION.max_sway_tilt, MOTION.max_sway_tilt)
	var nod: float = clampf(_sway.z * MOTION.sway_tilt_gain, -MOTION.max_sway_tilt, MOTION.max_sway_tilt)

	var speed_ratio: float = clampf(crawler.current_velocity().length() / crawler.config.max_speed, 0.0, 1.0)
	_rumble_phase += dt * MOTION.rumble_frequency * TAU
	var rumble: float = MOTION.rumble_amplitude * (0.3 + 0.7 * speed_ratio)
	offset.y += rumble * (sin(_rumble_phase) * 0.6 + sin(_rumble_phase * 2.37) * 0.4)
	offset.x += rumble * 0.5 * sin(_rumble_phase * 0.73)

	_head.position = Vector3(0.0, EYE_HEIGHT, 0.0) + offset
	_head.rotation = Vector3(pitch + nod, 0.0, roll)


# --- Network state ----------------------------------------------------------

func _publish_state() -> void:
	net_state = SnapshotBuffer.pack(_sim_time, Transform3D(Basis(Vector3.UP, rotation.y), position),
			velocity, Vector3.ZERO, PackedFloat64Array([pitch]))


func _apply_remote_snapshot(s: PackedFloat64Array) -> void:
	if s.is_empty():
		return
	position = SnapshotBuffer.position_of(s)
	rotation.y = Basis(SnapshotBuffer.rotation_of(s)).get_euler().y
	if s.size() > SnapshotBuffer.EXTRA:
		pitch = s[SnapshotBuffer.EXTRA]


func _set_net_state(value: PackedFloat64Array) -> void:
	net_state = value
	if is_inside_tree() and not is_multiplayer_authority():
		net_buffer.receive(value)


func _send_drive_input() -> void:
	var drive := autopilot
	if drive == Vector2.ZERO:
		drive.x = Input.get_axis(&"move_back", &"move_forward")
		drive.y = Input.get_axis(&"move_left", &"move_right")
	crawler.submit_drive_input.rpc_id(1, drive.x, drive.y)


## The seat the player is looking at, if any, ray-cast inside the interior proxy.
func _look_target() -> Seat:
	var eye: Vector3 = global_position + Vector3.UP * EYE_HEIGHT
	var look: Vector3 = (global_basis * Basis(Vector3.RIGHT, pitch)) * Vector3.FORWARD
	var query := PhysicsRayQueryParameters3D.create(eye, eye + look * INTERACT_RANGE, Crawler.INTERIOR_LAYER, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return hit["collider"] as Seat


func _update_hint() -> void:
	var lines: PackedStringArray = []
	var seat := _look_target()
	if is_driving():
		seat = crawler.driver_seat
		lines.append("W/S: газ і реверс   A/D: поворот")
	if seat != null:
		lines.append(seat.interact_hint(get_multiplayer_authority()))
	lines.append("%d км/год" % roundi(crawler.speed_kmh()))
	_hint.text = "\n".join(lines)


func _build_avatar() -> void:
	_avatar = Node3D.new()
	_avatar.name = "Avatar"
	_avatar.top_level = true
	_avatar.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_avatar)

	var material := StandardMaterial3D.new()
	material.albedo_color = SUIT_COLOR
	material.roughness = 0.8
	var capsule := CapsuleMesh.new()
	capsule.height = CAPSULE_HEIGHT
	capsule.radius = CAPSULE_RADIUS
	capsule.material = material
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = capsule
	body.position.y = CAPSULE_HEIGHT * 0.5
	_avatar.add_child(body)

	_head = Node3D.new()
	_head.name = "Head"
	_head.position.y = EYE_HEIGHT
	_avatar.add_child(_head)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 75.0
	_camera.near = 0.05
	_head.add_child(_camera)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	var path := NodePath(".:net_state")
	replication.add_property(path)
	replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = NET_SEND_INTERVAL
	add_child(sync)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	var crosshair := Label.new()
	crosshair.text = "·"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	layer.add_child(crosshair)
	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.offset_bottom = -40.0
	layer.add_child(_hint)
