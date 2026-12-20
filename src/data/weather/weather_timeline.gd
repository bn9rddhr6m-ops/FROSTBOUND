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

@export_group("Whiteout")
## Short bursts of white-out inside the blizzard: the world shrinks to a few
## metres and only the reflector poles in the searchlight beam show the road.
## The first one can start this far into the match, s (0 = no whiteouts).
@export var whiteout_after: float = 600.0
## Time from the start of one burst to the next, s (picked in this range).
@export var whiteout_every: Vector2 = Vector2(180.0, 240.0)
## How long one burst lasts, s (picked in this range).
@export var whiteout_duration: Vector2 = Vector2(30.0, 60.0)
## Visibility at the height of a burst, m.
@export var whiteout_visibility: float = 10.0
## Seconds to close in and to lift.
@export var whiteout_fade: float = 6.0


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
	if whiteout_after > 0.0 and (whiteout_every.x <= whiteout_duration.y or whiteout_every.y < whiteout_every.x):
		errors.append("whiteouts must not overlap: whiteout_every.x > whiteout_duration.y")
	if blend_seconds < 0.0 or base_visibility <= 0.0:
		errors.append("blend_seconds >= 0 and base_visibility > 0")
	return errors
