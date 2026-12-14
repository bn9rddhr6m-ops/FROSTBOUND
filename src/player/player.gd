class_name Player
extends CharacterBody3D
## A crew member.
##
## Inside: the body moves in the static interior proxy (see Crawler) and the
## avatar is drawn in the world at the matching spot.
## Outside: the body moves in world space, on foot in the snow, usually clipped
## onto the safety tether anchored at the rear hatch.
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

## Tether length in metres. Past it, the line stops you; if the crawler drives
## away, it drags you along.
const TETHER_LENGTH: float = 25.0
## Height of the tether clip on the suit.
const TETHER_CLIP_HEIGHT: float = 1.0
## How close to the hatch you must be to climb in or re-clip.
const HATCH_REACH: float = 2.5
const ROPE_SEGMENTS: int = 16
const ROPE_COLOR: Color = Color(1.0, 0.78, 0.1)

## Replicated: head pitch, so others can see where you look.
var pitch: float = 0.0
## Replicated: body is in world space (outside the crawler).
var outside: bool = false
## Replicated: clipped onto the safety tether.
var tethered: bool = false
## Set by the test harness: when non-zero, overrides driving input (x = throttle, y = steer).
var autopilot: Vector2 = Vector2.ZERO

var crawler: Crawler
var _spawn_position: Vector3
var _avatar: Node3D
var _head: Node3D
var _camera: Camera3D
var _rope: MeshInstance3D
var _rope_mesh: ImmediateMesh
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
	_build_rope()
	_build_synchronizer()
	set_multiplayer_authority(peer_id)


func is_local() -> bool:
	return is_multiplayer_authority()


func is_driving() -> bool:
	return crawler.driver_peer_id == get_multiplayer_authority()


## Distance from the tether anchor to the suit clip, in metres.
func tether_distance() -> float:
	return crawler.tether_anchor_world().distance_to(global_position + Vector3.UP * TETHER_CLIP_HEIGHT)


func _ready() -> void:
	if is_local():
		_camera.current = true
		_avatar.get_node("Body").visible = false
		_build_hud()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- Inside <-> outside -----------------------------------------------------

## Step out through the rear hatch. Local player only.
func go_outside() -> void:
	if not is_local() or outside:
		return
	var hull: Vector3 = crawler.config.hull_size
	outside = true
	tethered = true
	collision_mask = Crawler.WORLD_LAYER | Crawler.VEHICLE_LAYER
	global_position = crawler.local_to_world(CrawlerLayout.hatch_outside_point(hull))
	# Face away from the crawler (its +Z), so you see where you're going.
	rotation = Vector3(0.0, crawler.global_rotation.y + PI, 0.0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Climb back in through the rear hatch. Local player only.
func go_inside() -> void:
	if not is_local() or not outside:
		return
	var hull: Vector3 = crawler.config.hull_size
	outside = false
	tethered = false
	collision_mask = Crawler.INTERIOR_LAYER
	global_position = crawler.local_to_interior(CrawlerLayout.hatch_inside_point(hull))
	rotation = Vector3.ZERO  # facing the cab
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _near_hatch_outside() -> bool:
	var hatch_point: Vector3 = crawler.local_to_world(CrawlerLayout.hatch_outside_point(crawler.config.hull_size))
	return global_position.distance_to(hatch_point) < HATCH_REACH


# --- Input & movement -------------------------------------------------------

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
		_interact()
	elif event.is_action_pressed(&"tether") and outside:
		if tethered:
			tethered = false
		elif _near_hatch_outside():
			tethered = true


func _interact() -> void:
	if outside:
		if _near_hatch_outside():
			go_inside()
		return
	var target: Interactable = crawler.driver_seat if is_driving() else _look_target()
	if target != null:
		target.interact(self)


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

	if outside:
		if tethered:
			_apply_tether()
		if global_position.y < -50.0:
			go_inside()  # fell off the map: haul them back in
	elif position.y < _spawn_position.y - 20.0:
		# Safety net: should never happen inside a closed hull.
		position = _spawn_position
		velocity = Vector3.ZERO


## Keeps the suit clip within TETHER_LENGTH of the anchor. Walking out stops at
## the end of the line; a crawler driving away drags the player behind it.
func _apply_tether() -> void:
	var anchor: Vector3 = crawler.tether_anchor_world()
	var clip: Vector3 = global_position + Vector3.UP * TETHER_CLIP_HEIGHT
	var offset: Vector3 = clip - anchor
	var distance: float = offset.length()
	if distance <= TETHER_LENGTH:
		return
	var direction: Vector3 = offset / distance
	move_and_collide(-direction * (distance - TETHER_LENGTH))
	var outward: float = velocity.dot(direction)
	if outward > 0.0:
		velocity -= direction * outward


func _send_drive_input() -> void:
	var drive := autopilot
	if drive == Vector2.ZERO:
		drive.x = Input.get_axis(&"move_back", &"move_forward")
		drive.y = Input.get_axis(&"move_left", &"move_right")
	crawler.submit_drive_input.rpc_id(1, drive.x, drive.y)


## What the player is looking at inside the interior proxy, if anything.
func _look_target() -> Interactable:
	var eye: Vector3 = global_position + Vector3.UP * EYE_HEIGHT
	var look: Vector3 = (global_basis * Basis(Vector3.RIGHT, pitch)) * Vector3.FORWARD
	var query := PhysicsRayQueryParameters3D.create(eye, eye + look * INTERACT_RANGE, Crawler.INTERIOR_LAYER, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return hit["collider"] as Interactable


# --- Presentation -----------------------------------------------------------

func _process(_delta: float) -> void:
	if outside:
		_avatar.global_transform = get_global_transform_interpolated()
	else:
		_avatar.global_transform = crawler.interior_to_world(get_global_transform_interpolated())
	_head.rotation.x = pitch
	_draw_rope()
	if _hint != null:
		_update_hint()


## Sagging tether line from the hatch anchor to the suit clip, drawn on every peer.
func _draw_rope() -> void:
	_rope_mesh.clear_surfaces()
	if not (outside and tethered):
		return
	var start: Vector3 = crawler.tether_anchor_world_interpolated()
	var end: Vector3 = _avatar.global_position + Vector3.UP * TETHER_CLIP_HEIGHT
	var slack: float = maxf(TETHER_LENGTH - start.distance_to(end), 0.0)
	var sag: float = minf(slack * 0.35, 3.0)
	_rope_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i: int in ROPE_SEGMENTS + 1:
		var t: float = float(i) / float(ROPE_SEGMENTS)
		var point: Vector3 = start.lerp(end, t)
		point.y -= sag * 4.0 * t * (1.0 - t)
		_rope_mesh.surface_add_vertex(point)
	_rope_mesh.surface_end()


func _update_hint() -> void:
	var lines: PackedStringArray = []
	if outside:
		if tethered:
			lines.append("Трос: %d / %d м   T: відстебнути" % [roundi(tether_distance()), roundi(TETHER_LENGTH)])
		else:
			lines.append("ТРОС ВІДСТЕБНУТО")
		if _near_hatch_outside():
			lines.append("E: залізти в машину" + ("" if tethered else "   T: пристебнути трос"))
	else:
		var target: Interactable = _look_target()
		if is_driving():
			target = crawler.driver_seat
			lines.append("W/S: газ і реверс   A/D: поворот")
		if target != null:
			lines.append(target.interact_hint(self))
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


func _build_rope() -> void:
	_rope_mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = ROPE_COLOR
	_rope = MeshInstance3D.new()
	_rope.name = "Rope"
	_rope.mesh = _rope_mesh
	_rope.material_override = material
	_rope.top_level = true
	_rope.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rope)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	for property: String in [".:position", ".:rotation", ".:pitch", ".:outside", ".:tethered"]:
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
