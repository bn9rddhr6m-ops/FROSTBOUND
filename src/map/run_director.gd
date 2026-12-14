class_name RunDirector
extends Node
## Owns the run seed. The host rolls a new seed for every match (each time the
## session enters the briefing); the seed alone travels to clients, and every
## peer rebuilds the same RunState with RunPlanner.

signal plan_changed(state: RunState)

const SYNC_INTERVAL: float = 0.25

## Fixed seed for tests (--seed=N); 0 = random.
static var forced_seed: int = 0

var region: RegionData
var plan: RunState

## Replicated from the host. Setting it rebuilds the plan.
var run_seed: int = 0:
	set = _set_run_seed
## How many plans this peer has built, for test reports.
var plans_built: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(p_region: RegionData, session: GameSession) -> void:
	region = p_region
	_build_synchronizer()
	if multiplayer.is_server():
		_rng.randomize()
		session.phase_changed.connect(_on_phase_changed)
		_roll_seed()


func _on_phase_changed(phase: GameSession.Phase) -> void:
	if phase == GameSession.Phase.BRIEFING:
		_roll_seed()


func _roll_seed() -> void:
	var next: int = forced_seed + plans_built if forced_seed != 0 else _rng.randi_range(1, 2_000_000_000)
	run_seed = next


func _set_run_seed(value: int) -> void:
	if value == run_seed or value == 0 or region == null:
		run_seed = value
		return
	run_seed = value
	plan = RunPlanner.plan(region, run_seed)
	plans_built += 1
	print("[map] peer=%d %s" % [multiplayer.get_unique_id(), plan.describe()])
	plan_changed.emit(plan)


func _build_synchronizer() -> void:
	var replication := SceneReplicationConfig.new()
	var path := NodePath(".:run_seed")
	replication.add_property(path)
	replication.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = replication
	sync.replication_interval = SYNC_INTERVAL
	add_child(sync)
