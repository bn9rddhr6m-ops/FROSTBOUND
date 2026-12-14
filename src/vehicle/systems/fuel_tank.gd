class_name FuelTank
extends RefCounted
## Diesel tank. Pure logic, no nodes or networking: VehicleSystems runs it on
## the host, tests run it directly.

var config: FuelConfig
var fuel: float
## Units burned since the start, for reports.
var burned: float = 0.0


func _init(p_config: FuelConfig) -> void:
	config = p_config
	fuel = config.start_fuel


func is_empty() -> bool:
	return fuel <= 0.0


func fraction() -> float:
	return fuel / config.capacity


## Units per second for the given load.
func burn_rate(engine_on: bool, throttle_abs: float, generator_divisions: int, stove_lit: bool) -> float:
	var rate: float = 0.0
	if engine_on:
		rate += config.engine_idle_burn + config.engine_full_throttle_extra * clampf(throttle_abs, 0.0, 1.0)
		rate += config.generator_burn_per_division * float(generator_divisions)
	if stove_lit:
		rate += config.stove_burn
	return rate


func step(delta: float, rate: float) -> void:
	var used: float = minf(rate * delta, fuel)
	fuel -= used
	burned += used


## Pours fuel in; returns how much fit.
func add(amount: float) -> float:
	var accepted: float = clampf(amount, 0.0, config.capacity - fuel)
	fuel += accepted
	return accepted
