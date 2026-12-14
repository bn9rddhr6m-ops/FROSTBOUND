class_name HullDamage
extends RefCounted
## The crawler's hull integrity (0..100): hard hits dent it, dents leak heat
## and, past a point, cost drive force; scrap at the workbench mends it.
## Pure logic; VehicleSystems runs it on the host.

const MAX: float = 100.0

var config: HullConfig
var integrity: float = MAX
var impacts: int = 0
var _cooldown: float = 0.0


func _init(p_config: HullConfig) -> void:
	config = p_config


## One physics tick: `lost_speed` is how much speed the crawler lost this tick
## (m/s, never negative). Returns the damage dealt (0 if none).
func step(delta: float, lost_speed: float) -> float:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if lost_speed < config.impact_threshold or _cooldown > 0.0:
		return 0.0
	_cooldown = config.impact_cooldown
	var damage: float = (lost_speed - config.impact_threshold * 0.5) * config.damage_per_mps
	integrity = maxf(integrity - damage, 0.0)
	impacts += 1
	return damage


## Extra cabin heat loss through cracks, °C/s.
func leak() -> float:
	return config.leak_at_zero * (1.0 - integrity / MAX)


## Multiplier on drive force from bent tracks and wheels.
func drive_factor() -> float:
	if integrity >= config.drive_damage_below:
		return 1.0
	return lerpf(config.drive_factor_at_zero, 1.0, integrity / config.drive_damage_below)


## Mend with one scrap crate. Returns how much was repaired.
func repair() -> float:
	var before: float = integrity
	integrity = minf(integrity + config.repair_per_scrap, MAX)
	return integrity - before
