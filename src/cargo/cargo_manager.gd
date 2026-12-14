class_name CargoManager
extends Node3D
## All physical cargo of a match, and the host's rules for handling it.
##
## The host spawns items (MultiplayerSpawner, so clients get them too) and
## decides every pickup, drop, pour and tie-down; crew only send requests.
## Also lets crew carry a frozen teammate, with the same hands.

const HAND_FORWARD: float = 0.65
const HAND_HEIGHT: float = 1.0
## Host tolerance for reach checks: it sees remote crew slightly in the past.
const REACH: float = 2.6
## Drop within this distance of a free tie-down slot and the item snaps into it.
const SLOT_SNAP: float = 1.3
## Carriers further apart than this lose their grip on a shared item.
const SHARED_GRIP_DISTANCE: float = 3.0
## A carried teammate is let go once they thaw to this warmth.
const THAWED_WARMTH: float = 30.0

var crawler: Crawler
var _spawner: MultiplayerSpawner
var _next_id: int = 1
## Host: slot index -> item net id (0 = free).
var _slots: PackedInt32Array = PackedInt32Array()

## Test stats (host).
var stat_poured_litres: float = 0.0
var stat_secured: int = 0


func setup(p_crawler: Crawler) -> void:
	crawler = p_crawler
	crawler.cargo = self
	_slots.resize(CrawlerLayout.CARGO_SLOT_COUNT)
	_slots.fill(0)
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	_spawner.spawn_function = _spawn_item
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(self)
	_build_slot_marks()
	multiplayer.peer_disconnected.connect(_release_peer)


func items() -> Array[CargoItem]:
	var result: Array[CargoItem] = []
	for child: Node in get_children():
		if child is CargoItem and not child.is_queued_for_deletion():
			result.append(child as CargoItem)
	return result


func item_held_by(peer_id: int) -> CargoItem:
	for item: CargoItem in items():
		if item.holders.has(peer_id):
			return item
	return null


func player(peer_id: int) -> Player:
	return crawler.interior_space.get_node_or_null(str(peer_id)) as Player


## Teammate this player is carrying, if any.
func teammate_carried_by(peer_id: int) -> Player:
	for child: Node in crawler.interior_space.get_children():
		var p := child as Player
		if p != null and p.carried_by == peer_id:
			return p
	return null


# --- Spawning (host) --------------------------------------------------------

## Host: put a new item in the world (`inside` = in the cabin, `xf` in that space).
func spawn(cargo_id: StringName, xf: Transform3D, p_inside: bool = false) -> CargoItem:
	if not multiplayer.is_server() or ContentLibrary.cargo(cargo_id) == null:
		return null
	var id: int = _next_id
	_next_id += 1
	return _spawner.spawn({"id": id, "cargo": cargo_id, "xf": xf, "inside": p_inside}) as CargoItem


## Host: spawn an item secured in a cabin tie-down slot.
func spawn_secured(cargo_id: StringName, slot_index: int) -> CargoItem:
	var data: CargoData = ContentLibrary.cargo(cargo_id)
	if data == null or slot_index < 0 or slot_index >= _slots.size() or _slots[slot_index] != 0:
		return null
	var item: CargoItem = spawn(cargo_id, slot_transform(slot_index, data), true)
	if item != null:
		_secure(item, slot_index)
	return item


## Host: remove everything (new match).
## Host: the item is used up (scrap at the workbench). Whoever held it lets go.
func consume(item: CargoItem) -> void:
	if not multiplayer.is_server() or item == null:
		return
	item.holders = PackedInt32Array()
	item.queue_free()


func clear_all() -> void:
	if not multiplayer.is_server():
		return
	for item: CargoItem in items():
		item.queue_free()
	_slots.fill(0)


func _spawn_item(spawn_data: Variant) -> Node:
	var d: Dictionary = spawn_data
	var item := CargoItem.new()
	item.setup(ContentLibrary.cargo(d["cargo"]), d["id"], self, d["xf"], d["inside"])
	return item


# --- Placement --------------------------------------------------------------

## Where a carried item is, on this peer: at its carriers' hands.
func hold_transform(item: CargoItem) -> Transform3D:
	var hands := Vector3.ZERO
	var basis := Basis.IDENTITY
	var count: int = 0
	for peer_id: int in item.holders:
		var p: Player = player(peer_id)
		if p == null:
			continue
		var yaw := Basis(Vector3.UP, p.rotation.y)
		var hand: Vector3 = p.global_position + yaw * Vector3(0.0, HAND_HEIGHT, -HAND_FORWARD)
		if not item.is_lifted():
			hand.y = p.global_position.y + item.data.size.y * 0.5 + 0.02  # dragged along the floor
		hands += hand
		if count == 0:
			basis = yaw
		count += 1
	if count == 0:
		return item.global_transform
	return Transform3D(basis, hands / float(count))


## A tie-down slot's pose in the interior proxy, for an item of this size.
func slot_transform(slot_index: int, data: CargoData) -> Transform3D:
	var box: AABB = CrawlerLayout.cargo_slot_box(crawler.config.hull_size, slot_index)
	var local := Vector3(box.get_center().x, box.position.y + data.size.y * 0.5 + 0.01, box.get_center().z)
	return Transform3D(Basis.IDENTITY, crawler.local_to_interior(local))


## Speed multiplier for a player's hands (1 = free).
func carry_speed_factor(peer_id: int) -> float:
	if teammate_carried_by(peer_id) != null:
		return 0.55
	var item: CargoItem = item_held_by(peer_id)
	if item == null:
		return 1.0
	if not item.is_lifted():
		return 0.3  # dragging something meant for two
	var per_person: float = item.data.mass_kg / float(item.holders.size())
	return clampf(1.0 - per_person / 90.0, 0.5, 1.0)


# --- Requests from crew (host decides) ---------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request_pickup(item_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var p: Player = player(sender)
	var item := get_node_or_null("C%d" % item_id) as CargoItem
	if p == null or item == null or p.is_driving() or _hands_full(sender):
		return
	if item.inside == p.outside or item.holders.size() >= maxi(item.data.carriers, 1):
		return
	if _hand_point(p).distance_to(item.global_position) > REACH:
		return
	if item.is_secured():
		_slots[item.slot] = 0
		item.slot = -1
	var h: PackedInt32Array = item.holders.duplicate()
	h.append(sender)
	item.holders = h


@rpc("any_peer", "call_local", "reliable")
func request_carry_teammate(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var carrier: Player = player(sender)
	var target: Player = player(peer_id)
	if carrier == null or target == null or carrier == target or _hands_full(sender):
		return
	if not target.is_frozen() or target.carried_by != 0 or target.outside != carrier.outside:
		return
	if carrier.global_position.distance_to(target.global_position) > REACH:
		return
	target.carried_by = sender


## Put down whatever this player holds (an item or a teammate).
@rpc("any_peer", "call_local", "reliable")
func request_drop() -> void:
	if multiplayer.is_server():
		_release_peer(multiplayer.get_remote_sender_id())


## Pour a held fuel can into the tank through the filler.
@rpc("any_peer", "call_local", "reliable")
func request_pour() -> void:
	if not multiplayer.is_server() or crawler.systems == null:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var p: Player = player(sender)
	var item: CargoItem = item_held_by(sender)
	if p == null or item == null or not item.is_fuel() or item.litres <= 0.0 or p.outside:
		return
	var filler: Vector3 = crawler.local_to_interior(CrawlerLayout.fuel_filler_box(crawler.config.hull_size).get_center())
	if _hand_point(p).distance_to(filler) > REACH:
		return
	var accepted: float = crawler.systems.add_fuel(item.litres)
	item.litres -= accepted
	stat_poured_litres += accepted


func _hands_full(peer_id: int) -> bool:
	return item_held_by(peer_id) != null or teammate_carried_by(peer_id) != null


func _hand_point(p: Player) -> Vector3:
	return p.global_position + Basis(Vector3.UP, p.rotation.y) * Vector3(0.0, HAND_HEIGHT, -HAND_FORWARD)


## Host: this player lets go of everything.
func _release_peer(peer_id: int) -> void:
	var teammate: Player = teammate_carried_by(peer_id)
	if teammate != null:
		teammate.carried_by = 0
	var item: CargoItem = item_held_by(peer_id)
	if item == null:
		return
	var drop_xf: Transform3D = hold_transform(item)
	var h: PackedInt32Array = item.holders.duplicate()
	h.remove_at(h.find(peer_id))
	if not h.is_empty():
		item.holders = h
		return
	# Last hands off: set it down in front of the carrier, or tie it down if a slot is close.
	var carrier: Player = player(peer_id)
	if carrier != null:
		drop_xf.origin.y = carrier.global_position.y + item.data.size.y * 0.5 + 0.05
	item.global_transform = drop_xf
	item.linear_velocity = Vector3.ZERO
	item.angular_velocity = Vector3.ZERO
	item.holders = h
	if item.inside:
		var free_slot: int = _nearest_free_slot(drop_xf.origin)
		if free_slot >= 0:
			_secure(item, free_slot)
	item.publish()


func _nearest_free_slot(point: Vector3) -> int:
	var best: int = -1
	var best_distance: float = SLOT_SNAP
	for i: int in _slots.size():
		if _slots[i] != 0:
			continue
		var centre: Vector3 = crawler.local_to_interior(CrawlerLayout.cargo_slot_box(crawler.config.hull_size, i).get_center())
		var d: float = Vector2(point.x - centre.x, point.z - centre.z).length()
		if d < best_distance:
			best_distance = d
			best = i
	return best


func _secure(item: CargoItem, slot_index: int) -> void:
	_slots[slot_index] = item.net_id
	item.slot = slot_index
	item.global_transform = slot_transform(slot_index, item.data)
	stat_secured += 1


## Host: a player went through the hatch. A sole carrier takes their load
## along; someone sharing a load lets go of it.
func on_player_hatch(peer_id: int, to_outside: bool) -> void:
	var item: CargoItem = item_held_by(peer_id)
	if item == null:
		return
	if item.holders.size() > 1:
		_release_peer(peer_id)
	else:
		item.inside = not to_outside


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	# Shared loads: carriers who drift apart lose their grip; thawed teammates walk again.
	for item: CargoItem in items():
		if item.holders.size() < 2:
			continue
		var a: Player = player(item.holders[0])
		var b: Player = player(item.holders[1])
		if a != null and b != null and (a.outside != b.outside or a.global_position.distance_to(b.global_position) > SHARED_GRIP_DISTANCE):
			_release_peer(item.holders[1])
	for child: Node in crawler.interior_space.get_children():
		var p := child as Player
		if p != null and p.carried_by != 0 and p.warmth >= THAWED_WARMTH:
			p.carried_by = 0


func _build_slot_marks() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.7, 0.15)
	material.roughness = 0.9
	for i: int in CrawlerLayout.CARGO_SLOT_COUNT:
		var box: AABB = CrawlerLayout.cargo_slot_box(crawler.config.hull_size, i)
		var mark := MeshInstance3D.new()
		mark.name = "SlotMark%d" % i
		var plate := BoxMesh.new()
		plate.size = Vector3(box.size.x, 0.01, box.size.z)
		plate.material = material
		mark.mesh = plate
		mark.position = Vector3(box.get_center().x, box.position.y + 0.005, box.get_center().z)
		var label := Label3D.new()
		label.text = "Кріплення %d" % (i + 1)
		label.font_size = 24
		label.pixel_size = 0.002
		label.rotation.x = -PI * 0.5
		label.position.y = 0.01
		mark.add_child(label)
		crawler.attach_visual(mark, crawler)
