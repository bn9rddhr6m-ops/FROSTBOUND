class_name WindshieldFrost
extends RefCounted
## Ice on the cab's windshield, 0 (clear) .. 1 (blind). Pure logic, host only.
## Cold and wind add frost, the heating line melts it, a crew member outside
## can scrape it off by hand.

var config: WindshieldConfig
var frost: float = 0.0
## Seconds of scraping done this match (for the result screen and tests).
var scraped_seconds: float = 0.0


func _init(p_config: WindshieldConfig) -> void:
	config = p_config


## Net change per second for this weather and heating, without scraping.
func rate(outside_temperature: float, wind: float, heating_divisions: int) -> float:
	var grow: float = 0.0
	if outside_temperature < config.freeze_below:
		grow = config.frost_rate * (1.0 + config.wind_factor * clampf(wind, 0.0, 1.0))
	return grow - config.clear_per_division * float(heating_divisions)


func step(delta: float, outside_temperature: float, wind: float, heating_divisions: int) -> void:
	frost = clampf(frost + rate(outside_temperature, wind, heating_divisions) * delta, 0.0, 1.0)


## Scrape for `seconds`; returns how much frost came off.
func scrape(seconds: float) -> float:
	var before: float = frost
	frost = maxf(frost - config.scrape_rate * seconds, 0.0)
	scraped_seconds += seconds
	return before - frost


func is_blind() -> bool:
	return frost >= 0.85
