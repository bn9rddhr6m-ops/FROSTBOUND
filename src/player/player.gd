class_name Player
extends CharacterBody3D
## A crew member. The body moves inside the static interior proxy (see Crawler);
## the avatar (mesh + camera) is drawn in the world at the matching spot.
##
## Networking: each peer owns its own Player (client-authoritative movement,
## fine for co-op), replicated to others with a MultiplayerSynchronizer.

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

## Replicated: head pitch, so others can see where you look.
var pitch: float = 0.0
## Set by test harness: when non-zero, overrides driving input (x = throttle, y = steer).
var autopilot: Vector2 = Vector2.ZERO

var crawler: Crawler
var _spawn_position: Vector3
var _avatar: Node3D
var _head: Node3D
var _camera: Camera3D
var _hint: Label
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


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
		return
	if is_driving():
		global_position = crawler.driver_seat.sit_position
		velocity = Vector3.ZERO
		_send_drive_input()
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_VELOCITY

	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var direction := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var speed: float = SPRINT_SPEED if Input.is_action_pressed(&"sprint") else WALK_SPEED
	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta)
	move_and_slide()

	# Safety net: should never happen inside a closed hull.
	if position.y < _spawn_position.y - 20.0:
		position = _spawn_position
		velocity = Vector3.ZERO


func _process(_delta: float) -> void:
	_avatar.global_transform = crawler.interior_to_world(get_global_transform_interpolated())
	_head.rotation.x = pitch
	if _hint != null:
		_update_hint()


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
	for property: String in [".:position", ".:rotation", ".:pitch"]:
		var path := NodePath(property)
		replication.add_property(path)
		replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = 1.0 / 30.0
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
