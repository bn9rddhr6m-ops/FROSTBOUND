class_name GeneratorConfig
extends Resource
## Generator power split across lines (DataTypes.PowerLine). GUESSES until playtest.

## Divisions the generator can supply at once.
@export var capacity: int = 3
## Most divisions a single line accepts.
@export var max_per_line: int = 2
## Lines on the breaker panel, in panel order.
@export var lines: Array[DataTypes.PowerLine] = [
	DataTypes.PowerLine.CABIN_HEATING,
	DataTypes.PowerLine.SEARCHLIGHT_SONAR,
	DataTypes.PowerLine.TRACTION_BOOST,
]
## Divisions per line at the start of a match, same order as `lines`.
@export var start_levels: PackedInt32Array = PackedInt32Array([1, 1, 1])
## An overload trips the fuse: no power for this long, s.
@export var fuse_seconds: float = 10.0
## Drive force bonus per TRACTION_BOOST division (0.15 = +15%).
@export var traction_bonus_per_division: float = 0.15
