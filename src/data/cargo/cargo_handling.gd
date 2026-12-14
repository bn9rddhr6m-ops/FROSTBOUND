class_name CargoHandling
extends Resource
## Special handling rules for "cargo with character" (design pillar 4).
## Leave a CargoData's handling empty for ordinary cargo.
## GUESS: the thresholds are first numbers to tune in playtests.

@export_group("Temperature")
## Cargo is damaged while outside this range, Celsius.
@export var temperature_sensitive: bool = false
@export_range(-80.0, 60.0, 0.5, "suffix:°C") var min_temperature_c: float = -30.0
@export_range(-80.0, 60.0, 0.5, "suffix:°C") var max_temperature_c: float = 30.0
## Integrity lost per second per degree outside the range.
@export_range(0.0, 10.0, 0.01) var temperature_damage_rate: float = 0.5

@export_group("Shock")
@export var shock_sensitive: bool = false
## Collision speed above which the cargo takes damage, m/s.
@export_range(0.0, 30.0, 0.1, "suffix:m/s") var shock_threshold: float = 3.0
## Integrity lost per m/s above the threshold, per hit.
@export_range(0.0, 100.0, 0.1) var shock_damage_per_mps: float = 10.0

@export_group("Interference")
## Disturbs sonar, radio and compass nearby while carried.
@export var emits_interference: bool = false
@export_range(0.0, 50.0, 0.5, "suffix:m") var interference_radius: float = 0.0
## 0..1, how strongly it scrambles readings inside the radius.
@export_range(0.0, 1.0, 0.01) var interference_strength: float = 0.0

@export_group("Other")
## Catches fire or explodes on heavy damage (fuel cans, flares).
@export var volatile: bool = false
## Must sit in a secured slot or it takes damage every second it is loose.
@export var must_be_secured: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if temperature_sensitive and min_temperature_c >= max_temperature_c:
		errors.append("handling: min_temperature_c must be below max_temperature_c")
	if emits_interference and (interference_radius <= 0.0 or interference_strength <= 0.0):
		errors.append("handling: interference needs radius and strength above 0")
	return errors
