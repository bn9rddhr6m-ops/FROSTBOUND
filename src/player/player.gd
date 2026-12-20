class_name Player
extends CharacterBody3D
## A crew member.
##
## Inside: the body moves in the static interior proxy (see Crawler) and the
## avatar is drawn in the world at the matching spot.
## Outside: the body moves in world space, on foot in the snow. Sorties are
## kept short by the cold: warmth drains outside and recovers inside. The host
## owns warmth (VehicleSystems applies BodyHeat) and replicates it to everyone.
##
## Networking: each peer owns its own Player (client-authoritative movement,
## fine for co-op). It sends timestamped snapshots; other peers replay them
## through a SnapshotBuffer so remote crew move smoothly, not in 30 Hz steps.
## Snapshot extras: [pitch, outside (0/1)].
##
## Hatch: going out or in is a request to the host (`request_hatch`). The host
## checks distance and crawler speed, then tells the owner to move, so every
## peer agrees on who is outside.
##
## Inertia (inside only): the body never rides a moving floor, so the crawler's
## motion is brought back on purpose. `Crawler.felt_acceleration_at()` gives the
## force a real crew member would feel; above `floor_grip` it pushes the player
## (stagger), and the head sways on a spring with it. See CrewMotionConfig.

const PLAYER_LAYER: int = 1 << 2
const WALK_SPEED: float = 3.2
const SPRINT_SPEED: float = 5.2
const ACCELERATION: float = 30.0
const JUMP_VELOCITY: float = 4.0
const EYE_HEIGHT: float = 1.6
## Eye above the seat cushion when driving or navigating: level with the
## middle of the cab's windshield, not up under the roof.
const SEATED_EYE_HEIGHT: float = 1.15
const CAPSULE_HEIGHT: float = 1.8
const CAPSULE_RADIUS: float = 0.35
const MOUSE_SENSITIVITY: float = 0.0025
const INTERACT_RANGE: float = 2.2
const SUIT_COLOR: Color = Color(0.95, 0.45, 0.1)
const NET_SEND_INTERVAL: float = 1.0 / 30.0
const MOTION: CrewMotionConfig = preload("res://resources/crew/default_crew_motion.tres")
## Felt-acceleration point above the feet (roughly the body's centre), m.
const BODY_CENTRE: float = 0.9

## How close to the hatch you must be to climb back in.
const HATCH_REACH: float = 2.5
## Extra distance the host allows, since it sees remote players slightly in the past.
const HATCH_NET_TOLERANCE: float = 1.5
const MAX_WARMTH: float = BodyHeat.MAX_WARMTH
## Movement speed multiplier when frozen (warmth at 0).
const FROZEN_SPEED_FACTOR: float = 0.45

## Replicated (in net_state): head pitch, so others can see where you look.
var pitch: float = 0.0
## Replicated (in net_state): body is in world space (outside the crawler).
var outside: bool = false
## Body warmth 0..100, set by the host (VehicleSystems), replicated by HeatSync.
var warmth: float = MAX_WARMTH
## Peer carrying this (frozen) player, 0 if none. Set by the host (CargoManager).
var carried_by: int = 0
## Hand flares left this match (host-owned, see ThreatDirector).
var flares: int = 0
## Replicated: timestamped state for remote playback (see SnapshotBuffer).
var net_state: PackedFloat64Array = PackedFloat64Array():
	set = _set_net_state
var net_buffer: SnapshotBuffer = SnapshotBuffer.new()
## Set by the test harness: when non-zero, overrides driving input (x = throttle, y = steer).
var autopilot: Vector2 = Vector2.ZERO
## Set by test bots: walk (sprinting) toward `bot_walk_target` in the body's own space.
var bot_walk_active: bool = false
var bot_walk_target: Vector3 = Vector3.ZERO
## Test bots hold "scrape the windshield" with this instead of the E key.
var bot_scrape: bool = false
var _scrape_timer: float = 0.0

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

## A hatch request is waiting for the host's answer.
var _hatch_pending: bool = false
## Short message from the host (e.g. a refused hatch), shown until this time.
var _notice: String = ""
var _notice_until_msec: int = 0

## Test stats.
var stat_max_stagger: float = 0.0
var stat_stagger_distance: float = 0.0
## Host only: hatch transitions this host approved for this player.
var stat_hatch_approved: int = 0
## Owner only: times the body fell out of the world outside.
var stat_falls: int = 0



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
	get_node("HeatSync").set_multiplayer_authority(1)


func is_local() -> bool:
	return is_multiplayer_authority()


func is_driving() -> bool:
	return crawler.driver_peer_id == get_multiplayer_authority()


func is_navigating() -> bool:
	return crawler.searchlight != null and crawler.searchlight.navigator_peer_id == get_multiplayer_authority()


func _eye_height() -> float:
	return SEATED_EYE_HEIGHT if _seat_position() != Vector3.INF else EYE_HEIGHT


## Where the body sits when in a seat, or Vector3.INF when standing.
func _seat_position() -> Vector3:
	if is_driving():
		return crawler.driver_seat.sit_position
	if is_navigating():
		return crawler.searchlight.navigator_seat.sit_position
	return Vector3.INF


func is_frozen() -> bool:
	return warmth <= 0.0


func _ready() -> void:
	if is_local():
		_camera.current = true
		_avatar.get_node("Body").visible = false
		_build_hud()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- Inside <-> outside -----------------------------------------------------

## Ask the host to go through the rear hatch (out if inside, in if outside).
## Local player only; the answer arrives in `_hatch_result`.
func request_hatch() -> void:
	if not is_local() or _hatch_pending or is_driving() or is_navigating():
		return
	_hatch_pending = true
	_server_hatch.rpc_id(1, not outside)


func is_hatch_pending() -> bool:
	return _hatch_pending


## Host: is this player allowed through the hatch right now? Returns "" if yes,
## otherwise the reason shown to the player.
func hatch_refusal(to_outside: bool) -> String:
	var hull: Vector3 = crawler.config.hull_size
	if to_outside:
		var inside_point: Vector3 = crawler.local_to_interior(CrawlerLayout.hatch_inside_point(hull))
		if global_position.distance_to(inside_point) > HATCH_REACH + HATCH_NET_TOLERANCE:
			return "Підійдіть ближче до люка"
		return ""
	var outside_point: Vector3 = crawler.local_to_world(CrawlerLayout.hatch_outside_point(hull))
	if global_position.distance_to(outside_point) > HATCH_REACH + HATCH_NET_TOLERANCE:
		return "Підійдіть ближче до люка"
	if crawler.speed_kmh() > crawler.config.hatch_entry_max_speed_kmh:
		return "Машина їде надто швидко, щоб залізти"
	return ""


@rpc("any_peer", "call_local", "reliable")
func _server_hatch(to_outside: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != get_multiplayer_authority():
		return
	var refusal: String = hatch_refusal(to_outside)
	if refusal.is_empty():
		stat_hatch_approved += 1
		crawler.hatch_used.emit()
		if crawler.cargo != null:
			crawler.cargo.on_player_hatch(sender, to_outside)
	_hatch_result.rpc_id(sender, to_outside, refusal)


@rpc("any_peer", "call_local", "reliable")
func _hatch_result(to_outside: bool, refusal: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_local():
		return
	_hatch_pending = false
	if not refusal.is_empty():
		show_notice(refusal)
	elif to_outside:
		_go_outside()
	else:
		_go_inside()


func show_notice(text: String, seconds: float = 2.5) -> void:
	_notice = text
	_notice_until_msec = Time.get_ticks_msec() + int(seconds * 1000.0)


## Back to the cabin spawn point with full warmth (new match). Called on every
## peer; the host resets warmth, the owner moves the body.
func reset_for_new_match() -> void:
	if multiplayer.is_server():
		warmth = MAX_WARMTH
	if not is_local():
		return
	outside = false
	collision_mask = Crawler.INTERIOR_LAYER
	position = _spawn_position
	rotation = Vector3.ZERO
	pitch = 0.0
	velocity = Vector3.ZERO
	_hatch_pending = false
	_reset_inertia()
	reset_physics_interpolation()


func _go_outside() -> void:
	if outside:
		return
	var hull: Vector3 = crawler.config.hull_size
	outside = true
	collision_mask = Crawler.WORLD_LAYER | Crawler.VEHICLE_LAYER
	global_position = crawler.local_to_world(CrawlerLayout.hatch_outside_point(hull))
	# Face away from the crawler (its +Z), so you see where you're going.
	rotation = Vector3(0.0, crawler.global_rotation.y + PI, 0.0)
	velocity = Vector3.ZERO
	_reset_inertia()
	reset_physics_interpolation()


func _go_inside() -> void:
	if not outside:
		return
	var hull: Vector3 = crawler.config.hull_size
	outside = false
	collision_mask = Crawler.INTERIOR_LAYER
	global_position = crawler.local_to_interior(CrawlerLayout.hatch_inside_point(hull))
	rotation = Vector3.ZERO  # facing the cab
	velocity = Vector3.ZERO
	_reset_inertia()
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
	elif event.is_action_pressed(&"horn") and is_driving():
		crawler.request_horn.rpc_id(1)
	elif event.is_action_pressed(&"flare"):
		light_flare()


## Light a hand flare at your feet (outside only).
func light_flare() -> void:
	if ThreatDirector.instance == null or not ThreatDirector.instance.is_active():
		return  # no Світлоїди this game, so no flares
	if not outside:
		show_notice("Фальшфеєр палять лише надворі")
	elif flares <= 0:
		show_notice("Фальшфеєрів не лишилося")
	elif ThreatDirector.instance != null:
		ThreatDirector.instance.request_flare.rpc_id(1)


func _interact() -> void:
	if carried_by != 0:
		return
	if outside and _near_hatch_outside():
		request_hatch()
		return
	if is_driving():
		crawler.driver_seat.interact(self)
		return
	if is_navigating():
		crawler.searchlight.navigator_seat.interact(self)
		return
	var hit: Object = _look_hit()
	var cargo: CargoManager = crawler.cargo
	if cargo != null and _hands_full():
		# Hands full: only the filler and the hatch work, anything else puts the load down.
		if hit is FuelFiller or hit is Hatch or hit is Workbench:
			(hit as Interactable).interact(self)
		else:
			cargo.request_drop.rpc_id(1)
		return
	if hit is Interactable:
		(hit as Interactable).interact(self)
	elif hit is CargoItem and cargo != null:
		cargo.request_pickup.rpc_id(1, (hit as CargoItem).net_id)
	elif cargo != null:
		var mate: Player = _frozen_mate_nearby()
		if mate != null:
			cargo.request_carry_teammate.rpc_id(1, mate.get_multiplayer_authority())


func _hands_full() -> bool:
	var cargo: CargoManager = crawler.cargo
	if cargo == null:
		return false
	var me: int = get_multiplayer_authority()
	return cargo.item_held_by(me) != null or cargo.teammate_carried_by(me) != null


func _frozen_mate_nearby() -> Player:
	for child: Node in get_parent().get_children():
		var p := child as Player
		if p != null and p != self and p.is_frozen() and p.carried_by == 0 and p.outside == outside \
				and p.global_position.distance_to(global_position) < 1.8:
			return p
	return null


## Owner of a frozen player being carried: ride along with the carrier.
func _follow_carrier() -> bool:
	var carrier := get_parent().get_node_or_null(str(carried_by)) as Player
	if carrier == null:
		return false
	if carrier.outside != outside:
		outside = carrier.outside
		collision_mask = (Crawler.WORLD_LAYER | Crawler.VEHICLE_LAYER) if outside else Crawler.INTERIOR_LAYER
	global_position = carrier.global_position + Basis(Vector3.UP, carrier.rotation.y) * Vector3(0.4, 0.0, 0.5)
	velocity = Vector3.ZERO
	_reset_inertia()
	return true


func _physics_process(delta: float) -> void:
	if not is_local():
		_apply_remote_snapshot(net_buffer.sample(delta))
		return
	_sim_time += delta
	var seat: Vector3 = _seat_position()
	if seat != Vector3.INF:
		global_position = seat
		velocity = Vector3.ZERO
		_reset_inertia()
		if is_driving():
			_send_drive_input()
		else:
			crawler.searchlight.send_aim(rotation.y, pitch, delta)
		_publish_state()
		return
	if carried_by != 0 and _follow_carrier():
		_publish_state()
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_VELOCITY

	var direction: Vector3
	var speed: float
	if bot_walk_active:
		var to_target := bot_walk_target - global_position
		to_target.y = 0.0
		direction = to_target.normalized() if to_target.length() > 0.3 else Vector3.ZERO
		if direction != Vector3.ZERO:
			rotation.y = atan2(-direction.x, -direction.z)
		speed = SPRINT_SPEED
	else:
		var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		direction = (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
		speed = SPRINT_SPEED if Input.is_action_pressed(&"sprint") else WALK_SPEED
	if is_frozen():
		speed *= FROZEN_SPEED_FACTOR
	if crawler.cargo != null:
		speed *= crawler.cargo.carry_speed_factor(get_multiplayer_authority())
	var target := direction * speed
	_walk_velocity.x = move_toward(_walk_velocity.x, target.x, ACCELERATION * delta)
	_walk_velocity.z = move_toward(_walk_velocity.z, target.z, ACCELERATION * delta)
	if not outside:
		_update_stagger(delta)  # the crawler's motion only pushes you inside it
	velocity.x = _walk_velocity.x + _stagger.x
	velocity.z = _walk_velocity.z + _stagger.z
	if outside and Weather.instance != null:
		var gust: Vector3 = Weather.instance.wind_push()
		velocity.x += gust.x
		velocity.z += gust.z
	move_and_slide()
	if not outside:
		_absorb_wall_hits()

	if outside:
		_update_scrape(delta)
		if global_position.y < -50.0:
			stat_falls += 1
			_go_inside()  # fell out of the world: haul them back in
	elif position.y < _spawn_position.y - 20.0:
		# Safety net: should never happen inside a closed hull.
		position = _spawn_position
		velocity = Vector3.ZERO
	_publish_state()

## Holding E on the cab's track step scrapes the windshield (host checks reach and speed).
func _update_scrape(delta: float) -> void:
	var holding: bool = bot_scrape or (Input.is_action_pressed(&"interact") and not _hands_full())
	_scrape_timer -= delta
	if not holding or _scrape_timer > 0.0 or crawler.systems == null:
		return
	if crawler.systems.windshield_frost <= 0.0 or not crawler.systems.can_scrape_from(global_position):
		return
	_scrape_timer = VehicleSystems.SCRAPE_INTERVAL
	crawler.systems.request_scrape.rpc_id(1)


func _send_drive_input() -> void:
	var drive := autopilot
	if drive == Vector2.ZERO:
		drive.x = Input.get_axis(&"move_back", &"move_forward")
		drive.y = Input.get_axis(&"move_left", &"move_right")
	crawler.submit_drive_input.rpc_id(1, drive.x, drive.y)


## What the player is looking at inside the interior proxy, if anything.
func _look_target() -> Interactable:
	return _look_hit() as Interactable


## What the player is looking at: an Interactable (inside) or a CargoItem.
func _look_hit() -> Object:
	var eye: Vector3 = global_position + Vector3.UP * _eye_height()
	var look: Vector3 = (global_basis * Basis(Vector3.RIGHT, pitch)) * Vector3.FORWARD
	var mask: int = (Crawler.WORLD_LAYER | Crawler.VEHICLE_LAYER) if outside else Crawler.INTERIOR_LAYER
	var query := PhysicsRayQueryParameters3D.create(eye, eye + look * INTERACT_RANGE, mask | CargoItem.LAYER, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return hit["collider"]


# --- Presentation -----------------------------------------------------------

func _cargo_hint() -> PackedStringArray:
	var lines: PackedStringArray = []
	var me: int = get_multiplayer_authority()
	var item: CargoItem = crawler.cargo.item_held_by(me)
	if item != null:
		var line: String = "Несете: %s   E: покласти" % item.describe()
		if not item.is_lifted():
			line += "\nВажке: потрібна ще одна людина"
		lines.append(line)
		var hit: Object = _look_hit()
		if hit is FuelFiller or hit is Workbench:
			lines.append((hit as Interactable).interact_hint(self))
	elif crawler.cargo.teammate_carried_by(me) != null:
		lines.append("Несете товариша: до запаленої пічки   E: покласти")
	else:
		var hit: Object = _look_hit()
		if hit is CargoItem:
			var target := hit as CargoItem
			lines.append("E: %s %s" % ["підхопити" if target.is_carried() else "підняти", target.describe()])
		elif not is_driving() and _frozen_mate_nearby() != null:
			lines.append("E: нести замерзлого товариша")
	return lines


func _process(delta: float) -> void:
	if outside:
		_avatar.global_transform = get_global_transform_interpolated()
	else:
		_avatar.global_transform = crawler.interior_to_world(get_global_transform_interpolated())
	if is_local() and not outside:
		_update_head_sway(delta)
	else:
		_head.position = Vector3(0.0, _eye_height(), 0.0)
		_head.rotation = Vector3(pitch, 0.0, 0.0)
	if is_local() and is_navigating():
		# Head out of the roof hatch behind the searchlight.
		_camera.global_transform = crawler.searchlight.view_transform()
	elif _camera.transform != Transform3D.IDENTITY:
		_camera.transform = Transform3D.IDENTITY
	if _hint != null:
		_update_hint()

# --- Inertia ----------------------------------------------------------------

## Felt acceleration at this player's body centre, interior frame.
func _felt_here() -> Vector3:
	var local_point: Vector3 = crawler.interior_to_local(global_position + Vector3.UP * BODY_CENTRE)
	return crawler.interior_space.global_basis * crawler.felt_acceleration_at(local_point)


func _reset_inertia() -> void:
	_walk_velocity = Vector3.ZERO
	_stagger = Vector3.ZERO
	_sway = Vector3.ZERO
	_sway_speed = Vector3.ZERO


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

	_head.position = Vector3(0.0, _eye_height(), 0.0) + offset
	_head.rotation = Vector3(pitch + nod, 0.0, roll)


# --- Network state ----------------------------------------------------------

func _publish_state() -> void:
	net_state = SnapshotBuffer.pack(_sim_time, Transform3D(Basis(Vector3.UP, rotation.y), position),
			velocity, Vector3.ZERO, PackedFloat64Array([pitch, 1.0 if outside else 0.0]))


func _apply_remote_snapshot(s: PackedFloat64Array) -> void:
	if s.is_empty():
		return
	position = SnapshotBuffer.position_of(s)
	rotation.y = Basis(SnapshotBuffer.rotation_of(s)).get_euler().y
	if s.size() > SnapshotBuffer.EXTRA + 1:
		pitch = s[SnapshotBuffer.EXTRA]
		outside = s[SnapshotBuffer.EXTRA + 1] > 0.5


func _set_net_state(value: PackedFloat64Array) -> void:
	net_state = value
	if is_inside_tree() and not is_multiplayer_authority():
		net_buffer.receive(value)


func _update_hint() -> void:
	var lines: PackedStringArray = []
	if carried_by != 0:
		lines.append("Вас несуть до пічки")
	elif crawler.cargo != null:
		lines.append_array(_cargo_hint())
	if outside:
		lines.append("ЗАМЕРЗАЄТЕ, повертайтеся в машину!" if is_frozen() else "Тепло: %d%%" % roundi(warmth))
		if flares > 0:
			lines.append("F: фальшфеєр (%d)" % flares)
		var systems: VehicleSystems = crawler.systems
		if systems != null and systems.windshield_frost > 0.02 and systems.near_scrape_point(global_position):
			if systems.can_scrape_from(global_position):
				lines.append("Утримуйте E: шкребти лобове скло (іній %d%%)" % roundi(systems.windshield_frost * 100.0))
			else:
				lines.append("Скло не пошкребеш, поки машина їде")
		if _near_hatch_outside():
			if crawler.speed_kmh() > crawler.config.hatch_entry_max_speed_kmh:
				lines.append("Машина їде надто швидко, щоб залізти")
			else:
				lines.append("E: залізти в машину")
	else:
		if is_frozen():
			lines.append("Ви замерзли: грійтеся біля пічки")
		elif warmth < 50.0:
			lines.append("Холодно: тепло %d%%" % roundi(warmth))
		var target: Interactable = _look_target() if not _hands_full() else null
		if is_driving():
			target = crawler.driver_seat
			lines.append("W/S: газ і реверс   A/D: поворот   H: гудок")
			if crawler.systems != null and crawler.systems.windshield_frost > 0.6:
				lines.append("Скло замерзає: обігрів на 2 поділки або пошкребти ззовні")
		elif is_navigating():
			target = crawler.searchlight.navigator_seat
			if crawler.searchlight.is_on():
				lines.append("Миша: наводити прожектор")
			else:
				lines.append("Прожектор без струму: увімкніть його лінію на щитку")
		if target != null:
			lines.append(target.interact_hint(self))
		lines.append("%d км/год" % roundi(crawler.speed_kmh()))
	if Time.get_ticks_msec() < _notice_until_msec:
		lines.append(_notice)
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
	# Region maps are 12 km long, with mountains on the horizon beyond.
	_camera.far = 20000.0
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

	# Warmth is the host's: a second synchronizer with the host as authority.
	var heat := SceneReplicationConfig.new()
	for property: String in [".:warmth", ".:carried_by", ".:flares"]:
		var host_path := NodePath(property)
		heat.add_property(host_path)
		heat.property_set_replication_mode(host_path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var heat_sync := MultiplayerSynchronizer.new()
	heat_sync.name = "HeatSync"
	heat_sync.root_path = NodePath("..")
	heat_sync.replication_config = heat
	heat_sync.replication_interval = 0.2
	heat_sync.delta_interval = 0.2
	add_child(heat_sync)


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
