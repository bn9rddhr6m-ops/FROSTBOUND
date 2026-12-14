class_name LightEater
extends Node3D
## One Світлоїд in the world. The host runs its LightEaterBrain and picks what
## it hunts; every peer sees a dark, shifting mass that whines as it nears.
## Spawned and removed by ThreatDirector's MultiplayerSpawner.

const HEIGHT: float = 2.4
const NET_INTERVAL: float = 0.1
## It hovers this high over the ground it crosses, m.
const HOVER: float = 0.2

var director: ThreatDirector
var net_id: int = 0
var brain: LightEaterBrain

## Replicated from the host.
var net_position: Vector3 = Vector3.ZERO
var net_state: int = LightEaterBrain.State.APPROACH
## Host: what it is feeding on: a player's peer id, 0 for the hull, -1 nothing.
var feeding_on: int = -1

var _body: Node3D
var _parts: Array[MeshInstance3D] = []
var _whine: AudioStreamPlayer3D
var _phase: float = 0.0
var _fade: float = 0.0


func setup(p_director: ThreatDirector, p_id: int, at: Vector3) -> void:
	director = p_director
	net_id = p_id
	name = "E%d" % p_id
	position = at
	net_position = at
	if p_director.multiplayer.is_server():
		brain = LightEaterBrain.new(p_director.config, at)


func _ready() -> void:
	_build_visuals()
	_build_synchronizer()


func is_gone() -> bool:
	return net_state == LightEaterBrain.State.GONE


## Host tick, called by the director with what it decided this eater sees.
func think(delta: float, target: Vector3, reach: float, target_peer: int, lit: bool, scared: bool, scare_from: Vector3) -> void:
	brain.step(delta, target, reach, lit, scared, scare_from)
	var ground: float = director.ground_height(brain.position, position.y)
	brain.position.y = ground + HOVER
	position = brain.position
	net_position = position
	net_state = brain.state
	feeding_on = target_peer if brain.is_feeding() else -1


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		position = position.lerp(net_position, clampf(delta * 8.0, 0.0, 1.0))
	_phase += delta
	# A slow heave, faster and tighter when it feeds, smeared when it flees.
	var feeding: bool = net_state == LightEaterBrain.State.FEED
	var fleeing: bool = net_state == LightEaterBrain.State.FLEE
	var rate: float = 2.6 if feeding else 1.2
	for i: int in _parts.size():
		var part: MeshInstance3D = _parts[i]
		var wobble: float = sin(_phase * rate + float(i) * 1.7)
		part.position.x = wobble * 0.18
		part.scale = Vector3.ONE * (1.0 + 0.08 * wobble) * (1.3 if fleeing else 1.0)
	if is_gone():
		_fade = minf(_fade + delta / 1.2, 1.0)
		_body.scale = Vector3.ONE * (1.0 - _fade * 0.9)
	if _whine != null:
		_whine.pitch_scale = 1.25 if feeding else (0.8 if fleeing else 1.0)
		_whine.volume_db = -60.0 if is_gone() else 0.0


func _build_visuals() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	# Near-black and a little see-through: invisible in the dark, a hole in the
	# snow when a beam finds it.
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.015, 0.02, 0.03, 0.88)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	material.rim_enabled = true
	material.rim = 0.6
	material.rim_tint = 0.2
	for i: int in 3:
		var sphere := SphereMesh.new()
		var r: float = 0.75 - 0.15 * float(i)
		sphere.radius = r
		sphere.height = r * 2.6
		sphere.material = material
		var part := MeshInstance3D.new()
		part.mesh = sphere
		part.position.y = 0.6 + 0.65 * float(i)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(part)
		_parts.append(part)
	if DisplayServer.get_name() != "headless":
		_whine = AudioStreamPlayer3D.new()
		_whine.name = "Whine"
		_whine.stream = ProceduralSounds.eater_whine()
		_whine.max_distance = director.config.warning_distance * 1.6 if director != null else 40.0
		_whine.unit_size = 4.0
		_whine.autoplay = true
		_whine.position.y = 1.2
		add_child(_whine)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	var pos := NodePath(".:net_position")
	replication.add_property(pos)
	replication.property_set_replication_mode(pos, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var st := NodePath(".:net_state")
	replication.add_property(st)
	replication.property_set_replication_mode(st, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = NET_INTERVAL
	sync.delta_interval = NET_INTERVAL
	add_child(sync)
