class_name WeatherState
extends RefCounted
## What the weather is at one moment of the match. Pure logic: every peer
## computes it from the replicated session clock, so nothing extra is sent.

## How far you can see, m.
var visibility: float = 320.0
## Outside air, °C.
var outside_temperature: float = -30.0
## Wind strength 0..1.
var wind: float = 0.0
## Where the wind blows TO, a flat unit vector in world space.
var wind_direction: Vector3 = Vector3.FORWARD
## The dominant stage (the one blending in once past half way).
var stage: WeatherData
var is_storm: bool = false


static func sample(timeline: WeatherTimeline, clock: float, base_temperature: float) -> WeatherState:
	var s := WeatherState.new()
	var index: int = 0
	for i: int in timeline.starts.size():
		if clock >= timeline.starts[i]:
			index = i
	var current: WeatherData = timeline.stages[index]
	var previous: WeatherData = timeline.stages[maxi(index - 1, 0)]
	var blend: float = 1.0
	if index > 0 and timeline.blend_seconds > 0.0:
		blend = clampf((clock - timeline.starts[index]) / timeline.blend_seconds, 0.0, 1.0)
	blend = smoothstep(0.0, 1.0, blend)
	s.visibility = lerpf(_visibility(timeline, previous), _visibility(timeline, current), blend)
	s.outside_temperature = lerpf(_temperature(previous, base_temperature), _temperature(current, base_temperature), blend)
	s.wind = lerpf(previous.wind, current.wind, blend)
	s.stage = current if blend >= 0.5 else previous
	s.is_storm = s.stage.is_storm
	var swing: float = sin(clock * 0.013) * timeline.wind_swing_degrees
	var from := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-(timeline.wind_from_degrees + swing)))
	s.wind_direction = -from
	return s


static func _visibility(timeline: WeatherTimeline, data: WeatherData) -> float:
	return StatModifier.apply_all(timeline.base_visibility, DataTypes.Stat.VISIBILITY, data.modifiers)


static func _temperature(data: WeatherData, base_temperature: float) -> float:
	return StatModifier.apply_all(base_temperature, DataTypes.Stat.OUTSIDE_TEMPERATURE, data.modifiers)
