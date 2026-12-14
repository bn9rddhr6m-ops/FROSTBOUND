class_name HeatConfig
extends Resource
## Cabin and body heat. Temperatures in °C. GUESSES until playtest.

@export_group("Cabin")
@export var start_temperature: float = 15.0
## Outside temperature until sectors provide one (SectorData.base_temperature_c).
@export var default_ambient: float = -30.0
## How fast the cabin drifts toward the outside temperature (time constant, s).
@export var loss_time_constant: float = 300.0
## Heat added per second, °C/s.
@export var engine_heat: float = 0.06
@export var heating_per_division: float = 0.08
@export var stove_heat: float = 0.12
## Each pass through the hatch lets this much heat out, °C.
@export var hatch_heat_loss: float = 1.0

@export_group("Body")
## Warmth 0..100. Outside it drains at this rate, per s (100/120 = a full bar lasts 2 min).
@export var body_drain_outside: float = 0.833
## Inside, warmth changes by this much per °C above comfort, per s.
@export var body_rate_per_degree: float = 0.4
@export var body_comfort_temperature: float = 5.0
@export var body_recover_max: float = 8.0
@export var body_drain_cold_cabin_max: float = 0.5
## Standing next to a lit stove, per s. Also thaws frozen crew.
@export var body_recover_stove: float = 10.0
@export var stove_reach: float = 2.2
