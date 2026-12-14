class_name WeatherData
extends ContentData
## A weather state a sector can roll: clear night, snowfall, blizzard, ice fog...
## Kept small on purpose; the weather system itself is a later sprint.

## How long this weather lasts before the director may change it, seconds.
@export var duration_range: Vector2 = Vector2(120.0, 300.0)
## Changes to OUTSIDE_TEMPERATURE, VISIBILITY, ENGINE_NOISE and so on.
@export var modifiers: Array[StatModifier] = []
## Wind strength 0..1, drives particles, sound and player push outside.
@export_range(0.0, 1.0, 0.01) var wind: float = 0.0
## Ether Mimics only fake signals during storms (design doc).
@export var is_storm: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = super()
	if duration_range.x <= 0.0 or duration_range.x > duration_range.y:
		errors.append("duration_range must be 0 < min <= max")
	return errors
