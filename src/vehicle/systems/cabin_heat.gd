class_name CabinHeat
extends RefCounted
## Cabin air temperature: drifts toward the outside, pushed up by the engine,
## the heating line and the stove; every pass through the hatch lets heat out.
## Pure logic.

var config: HeatConfig
var temperature: float


func _init(p_config: HeatConfig) -> void:
	config = p_config
	temperature = config.start_temperature


func gain(engine_running: bool, heating_divisions: int, stove_lit: bool) -> float:
	var g: float = config.heating_per_division * float(heating_divisions)
	if engine_running:
		g += config.engine_heat
	if stove_lit:
		g += config.stove_heat
	return g


func step(delta: float, ambient: float, heat_gain: float) -> void:
	temperature += ((ambient - temperature) / config.loss_time_constant + heat_gain) * delta


## Temperature the cabin settles at with a steady gain.
func equilibrium(ambient: float, heat_gain: float) -> float:
	return ambient + heat_gain * config.loss_time_constant


func hatch_used() -> void:
	temperature -= config.hatch_heat_loss
