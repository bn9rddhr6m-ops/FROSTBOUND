class_name SearchlightControl
extends Node3D
## The roof searchlight's turret. The navigator aims it by looking around from
## the navigator seat; the turret slews toward that aim at a motor's pace.
## Power (on/off, brightness, range) comes from the generator line in
## VehicleSystems. The host answers "is this point in the beam?" for threats.

## Turret slew speed, rad/s.
const SLEW_SPEED: float = 1.8
## Turret limits relative to the crawler's nose, rad.
const MAX_YAW: float = deg_to_rad(178.0)
const MIN_PITCH: float = deg_to_rad(-35.0)
const MAX_PITCH: float = deg_to_rad(20.0)
## The beam rests slightly down at the snow ahead.
const REST_PITCH: float = deg_to_rad(-8.0)
const AIM_SEND_INTERVAL: float = 1.0 / 20.0

var crawler: Crawler
var navigator_seat: NavigatorSeat

## Replicated from the host.
var navigator_peer_id: int = 0
## Where the navigator wants the beam: x = yaw, y = pitch, crawler-local rad.
var target_aim: Vector2 = Vector2(0.0, REST_PITCH)

## Where the turret points now (every peer slews on its own).
var aim: Vector2 = Vector2(0.0, REST_PITCH)
## Host: seconds the beam has spent on any threat (test report).
var stat_seconds_on_target: float = 0.0

var _light: SpotLight3D
var _send_cooldown: float = 0.0


func setup(p_crawler: Crawler) -> void:
	crawler = p_crawler
	crawler.searchlight = self
	_light = crawler.get_node_or_null("Visuals/Searchlight") as SpotLight3D
	if _light != null:
		_light.position = CrawlerLayout.searchlight_mount(crawler.config.hull_size)
		_build_turret()
	_build_seat()
	_build_synchronizer()
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		if multiplayer.is_server() and id == navigator_peer_id:
			_release())


## Host: new match, free the seat and park the turret.
func reset() -> void:
	_release()
	aim = target_aim


## True when the beam is powered.
func is_on() -> bool:
	return _light != null and _light.visible and _light.light_energy > 0.0


## Is `point` (world space) inside the lit cone? Host and clients agree
## closely enough; only the host's answer matters for threats.
func lights(point: Vector3) -> bool:
	if not is_on():
		return false
	var xf: Transform3D = _light.global_transform
	return SearchlightControl.cone_contains(xf.origin, -xf.basis.z, _light.spot_range, _light.spot_angle, point)


## The navigator's view: head out of the roof hatch, just behind the lamp,
## looking where it points (world space).
func view_transform() -> Transform3D:
	if _light == null:
		return crawler.global_transform
	var xf: Transform3D = _light.global_transform
	return Transform3D(xf.basis, xf.origin + xf.basis * Vector3(0.55, 0.8, 1.2))


## The beam's lamp (null on a crawler without one).
func light() -> SpotLight3D:
	return _light


## Beam origin in world space (spawns avoid it, bots aim from it).
func beam_origin() -> Vector3:
	return _light.global_position if _light != null else crawler.global_position


static func cone_contains(origin: Vector3, forward: Vector3, max_range: float, half_angle_degrees: float, point: Vector3) -> bool:
	var to_point: Vector3 = point - origin
	var distance: float = to_point.length()
	if distance > max_range or distance < 0.01:
		return distance < 0.01
	return forward.normalized().dot(to_point / distance) >= cos(deg_to_rad(half_angle_degrees))


## Local navigator: send where they look (crawler-local yaw/pitch).
func send_aim(yaw: float, pitch: float, delta: float) -> void:
	_send_cooldown -= delta
	if _send_cooldown > 0.0:
		return
	_send_cooldown = AIM_SEND_INTERVAL
	submit_aim.rpc_id(1, yaw, pitch)


@rpc("any_peer", "call_local", "reliable")
func request_seat() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var player := crawler.interior_space.get_node_or_null(str(sender)) as Player
	if player == null or player.outside or crawler.driver_peer_id == sender:
		return
	if navigator_peer_id == 0:
		navigator_peer_id = sender


@rpc("any_peer", "call_local", "reliable")
func request_leave_seat() -> void:
	if multiplayer.is_server() and navigator_peer_id == multiplayer.get_remote_sender_id():
		_release()


@rpc("any_peer", "call_local", "unreliable_ordered")
func submit_aim(yaw: float, pitch: float) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != navigator_peer_id:
		return
	target_aim = Vector2(clampf(wrapf(yaw, -PI, PI), -MAX_YAW, MAX_YAW), clampf(pitch + REST_PITCH, MIN_PITCH, MAX_PITCH))


func _release() -> void:
	navigator_peer_id = 0


func _process(delta: float) -> void:
	var step: float = SLEW_SPEED * delta
	aim.x = move_toward(aim.x, target_aim.x, step)
	aim.y = move_toward(aim.y, target_aim.y, step)
	if _light != null:
		_light.rotation = Vector3(aim.y, aim.x, 0.0)


func _build_seat() -> void:
	var box: AABB = CrawlerLayout.navigator_seat_box(crawler.config.hull_size)
	navigator_seat = NavigatorSeat.new()
	navigator_seat.name = "NavigatorSeat"
	navigator_seat.crawler = crawler
	navigator_seat.collision_layer = Crawler.INTERIOR_LAYER
	navigator_seat.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = box.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = box.get_center()
	navigator_seat.add_child(collision)
	crawler.interior_space.add_child(navigator_seat)
	var seat_top: Vector3 = box.get_center() + Vector3(0.0, box.size.y * 0.5, 0.0)
	navigator_seat.sit_position = crawler.interior_space.global_transform * seat_top
	if crawler.has_furnished_interior():
		return  # the Seat prop is drawn by CrawlerInterior

	var mesh := BoxMesh.new()
	mesh.size = box.size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.35, 0.12, 0.08)
	material.roughness = 0.9
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = "NavigatorSeatVisual"
	visual.mesh = mesh
	visual.position = box.get_center()
	add_child(visual)


## A lamp housing on a mast, so the beam has something visible behind it.
func _build_turret() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.15, 0.14)
	metal.metallic = 0.8
	metal.roughness = 0.5
	var mount: Vector3 = CrawlerLayout.searchlight_mount(crawler.config.hull_size)
	var roof: float = crawler.config.hull_size.y * 0.5
	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.07
	mast_mesh.bottom_radius = 0.09
	mast_mesh.height = mount.y - roof
	mast_mesh.material = metal
	var mast := MeshInstance3D.new()
	mast.name = "SearchlightMast"
	mast.mesh = mast_mesh
	mast.position = Vector3(mount.x, (mount.y + roof) * 0.5 - 0.15, mount.z)
	# The KV-4 model has its own yoke on the cab roof; the mast is for the greybox only.
	if crawler.visuals == null or crawler.visuals.model == null:
		add_child(mast)
	else:
		mast.free()
	var housing_mesh := CylinderMesh.new()
	housing_mesh.top_radius = 0.24
	housing_mesh.bottom_radius = 0.2
	housing_mesh.height = 0.45
	housing_mesh.material = metal
	var housing := MeshInstance3D.new()
	housing.name = "Housing"
	housing.mesh = housing_mesh
	housing.rotation.x = -PI * 0.5
	housing.position = Vector3(0.0, 0.0, 0.25)
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light.add_child(housing)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	for property: String in [".:navigator_peer_id", ".:target_aim"]:
		var path := NodePath(property)
		replication.add_property(path)
		replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = 0.05
	sync.delta_interval = 0.05
	add_child(sync)
