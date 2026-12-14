class_name BodyHeat
extends RefCounted
## How fast a crew member's warmth (0..100) changes. Pure logic; the host
## applies it to every player (VehicleSystems).

const MAX_WARMTH: float = 100.0


## outside_factor scales the drain outside (wind chill); extra_drain is taken
## on top wherever the player is (a feeding Світлоїд).
static func rate(config: HeatConfig, outside: bool, cabin_temperature: float, near_lit_stove: bool,
		outside_factor: float = 1.0, extra_drain: float = 0.0) -> float:
	return _base_rate(config, outside, cabin_temperature, near_lit_stove, outside_factor) - extra_drain


static func _base_rate(config: HeatConfig, outside: bool, cabin_temperature: float, near_lit_stove: bool,
		outside_factor: float) -> float:
	if outside:
		return -config.body_drain_outside * outside_factor
	if near_lit_stove:
		return config.body_recover_stove
	var r: float = (cabin_temperature - config.body_comfort_temperature) * config.body_rate_per_degree
	return clampf(r, -config.body_drain_cold_cabin_max, config.body_recover_max)


static func step(warmth: float, delta: float, rate_per_s: float) -> float:
	return clampf(warmth + rate_per_s * delta, 0.0, MAX_WARMTH)
