class_name FuelConfig
extends Resource
## Diesel tank and burn rates. One unit ~ one litre. GUESSES until playtest:
## at typical driving (60% throttle, 3 power divisions) a full start lasts ~11 min.

@export var capacity: float = 100.0
@export var start_fuel: float = 45.0
## Engine running at idle, units/s.
@export var engine_idle_burn: float = 0.025
## Added at full throttle on top of idle, units/s (scales with |throttle|).
@export var engine_full_throttle_extra: float = 0.05
## Per generator division in use, units/s.
@export var generator_burn_per_division: float = 0.004
## Stove while lit, units/s.
@export var stove_burn: float = 0.02
