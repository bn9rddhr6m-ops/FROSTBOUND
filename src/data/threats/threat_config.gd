class_name ThreatConfig
extends Resource
## Світлоїди and the director that sends them. Numbers are guesses until the
## first playtest (ROADMAP M5).

@export_group("Director")
## Off: no Світлоїди in the game (user decision 2026-12-14, "забери поки").
## Tests switch them on with --threat-now.
@export var enabled: bool = false
## Pressure steps: from pressure_times[i] seconds of match time, at most
## max_alive[i] eaters hunt at once. Same length, ascending, first is 0.
@export var pressure_times: PackedFloat32Array = PackedFloat32Array([0.0, 90.0, 300.0, 540.0])
@export var max_alive: PackedInt32Array = PackedInt32Array([0, 1, 2, 3])
## A storm (WeatherData.is_storm) adds this many on top.
@export var storm_bonus: int = 1
## At most one new eater per this many seconds.
@export var spawn_interval: float = 25.0
## Eaters rise out of the dark this far from the crawler, m.
@export var spawn_distance: Vector2 = Vector2(45.0, 70.0)
## An eater this far from everything warm gives up and fades, m.
@export var give_up_distance: float = 160.0

@export_group("Light eater")
## Walking pace toward warmth, m/s. Between a walk (3.2) and a sprint (5.2).
@export var approach_speed: float = 3.6
@export var flee_speed: float = 9.0
## After the light leaves it, an eater keeps fleeing this long, s.
@export var flee_seconds: float = 4.0
## Total seconds in direct light that dissolve an eater for good.
@export var banish_lit_seconds: float = 2.5
## It feeds on a player outside within this range, m.
@export var player_reach: float = 2.5
## It feeds on the crawler within this range of the hull, m.
@export var hull_reach: float = 1.5
## Warmth per second one eater takes from a player (warmth is 0..100).
@export var player_drain: float = 4.0
## °C per second one eater takes from the cabin.
@export var hull_drain: float = 0.05
## Players outside smell warmer: they count this much closer when it picks a target, m.
@export var player_bait: float = 10.0
## Frost on the glass and the whine start at this distance, m.
@export var warning_distance: float = 24.0

@export_group("Flares")
@export var flares_per_player: int = 2
@export var flare_seconds: float = 30.0
## Eaters will not come closer to a burning flare than this, m.
@export var flare_radius: float = 10.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if pressure_times.size() != max_alive.size() or pressure_times.is_empty():
		errors.append("pressure_times and max_alive must be the same non-empty length")
	elif pressure_times[0] != 0.0:
		errors.append("pressure_times must start at 0")
	for i: int in range(1, pressure_times.size()):
		if pressure_times[i] <= pressure_times[i - 1]:
			errors.append("pressure_times must ascend")
	if spawn_distance.x <= 0.0 or spawn_distance.x > spawn_distance.y:
		errors.append("spawn_distance must be 0 < min <= max")
	if approach_speed <= 0.0 or flee_speed <= approach_speed:
		errors.append("eaters must flee faster than they approach")
	return errors
