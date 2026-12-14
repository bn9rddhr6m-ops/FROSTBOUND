class_name WeatherTimeline
extends Resource
## How the weather changes over one match: stage i starts at starts[i] seconds
## of match time and blends in from the previous stage over blend_seconds.
## The MVP night goes from clear to a blizzard, so visibility falls toward the
## finale (ROADMAP M5). Numbers are guesses until the first playtest.

@export var stages: Array[WeatherData] = []
## Match time each stage starts at, s. Same length as stages, ascending, first is 0.
@export var starts: PackedFloat32Array = PackedFloat32Array()
## How long one stage takes to fade into the next, s.
@export var blend_seconds: float = 60.0
## Visibility with no weather modifiers, m. VISIBILITY modifiers scale it.
@export var base_visibility: float = 320.0
## Wind from this compass direction at the start, degrees (0 = from -Z, ahead).
@export var wind_from_degrees: float = 200.0
## The wind slowly swings this far either side, degrees.
@export var wind_swing_degrees: float = 25.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if stages.is_empty():
		errors.append("timeline needs at least one stage")
	if stages.size() != starts.size():
		errors.append("stages and starts must be the same length")
	for i: int in starts.size():
		if i == 0 and starts[i] != 0.0:
			errors.append("first stage must start at 0")
		if i > 0 and starts[i] <= starts[i - 1]:
			errors.append("starts must ascend")
	for stage: WeatherData in stages:
		if stage == null:
			errors.append("null stage")
	if blend_seconds < 0.0 or base_visibility <= 0.0:
		errors.append("blend_seconds >= 0 and base_visibility > 0")
	return errors
