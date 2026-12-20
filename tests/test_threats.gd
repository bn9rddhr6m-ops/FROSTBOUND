extends SceneTree
## Checks the M5 rules: weather over the night, the searchlight cone, the
## director's pressure and one Світлоїд's behaviour. Exit code 1 on any problem.
##   godot --headless --path . --script res://tests/test_threats.gd

const TIMELINE: WeatherTimeline = preload("res://resources/weather_timelines/mvp_night.tres")
const THREATS: ThreatConfig = preload("res://resources/threats/light_eaters_mvp.tres")
const HEAT: HeatConfig = preload("res://resources/heat/heat_mvp.tres")
const DT: float = 0.05

var _errors: PackedStringArray = []


func _init() -> void:
	_check_configs()
	_expect(not THREATS.enabled, "Світлоїди stay off in the game until the user brings them back")
	_check_weather()
	_check_cone()
	_check_budget()
	_check_eater()
	_check_body_heat()
	if _errors.is_empty():
		print("OK")
		quit(0)
	else:
		for e: String in _errors:
			printerr(e)
		quit(1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)


func _check_configs() -> void:
	for e: String in TIMELINE.validate():
		_errors.append("timeline: " + e)
	for e: String in THREATS.validate():
		_errors.append("threats: " + e)


func _check_weather() -> void:
	var start := WeatherState.sample(TIMELINE, 0.0, HEAT.default_ambient)
	var end := WeatherState.sample(TIMELINE, 900.0, HEAT.default_ambient)
	var mid := WeatherState.sample(TIMELINE, 540.0 + TIMELINE.blend_seconds * 0.5, HEAT.default_ambient)
	_expect(start.stage.id == &"clear_night" and not start.is_storm, "night starts clear")
	_expect(end.stage.id == &"blizzard" and end.is_storm, "night ends in a blizzard")
	_expect(start.visibility > 250.0, "clear night: see far (%.0f m)" % start.visibility)
	_expect(end.visibility < 60.0 and end.visibility > 25.0, "blizzard: 25-60 m visibility (%.0f)" % end.visibility)
	_expect(mid.visibility < WeatherState.sample(TIMELINE, 539.0, HEAT.default_ambient).visibility
			and mid.visibility > end.visibility, "blizzard blends in gradually")
	_expect(end.outside_temperature < start.outside_temperature - 2.0, "the storm is colder")
	_expect(end.wind > 0.8, "blizzard wind is strong")
	# Visibility never rises during the MVP night (white-out bursts aside).
	var last: float = INF
	var t: float = 0.0
	var bursts: int = 0
	var was_white: bool = false
	var first_white: float = -1.0
	while t < 1500.0:
		var w := WeatherState.sample(TIMELINE, t, HEAT.default_ambient)
		var white: bool = w.whiteout > 0.0
		if white and not was_white:
			bursts += 1
			if first_white < 0.0:
				first_white = t
		was_white = white
		if not white:
			_expect(w.visibility <= last + 0.01, "visibility rose at %.0f s" % t)
			last = w.visibility
		elif w.whiteout > 0.99:
			_expect(w.visibility <= TIMELINE.whiteout_visibility + 0.5, "white-out: %.0f m at %.0f s" % [w.visibility, t])
		t += 1.0
	_expect(first_white >= TIMELINE.whiteout_after and first_white < TIMELINE.whiteout_after + 5.0,
			"first white-out right after %.0f s (%.0f)" % [TIMELINE.whiteout_after, first_white])
	_expect(bursts >= 3 and bursts <= 6, "3-6 white-outs in 25 min (%d)" % bursts)
	_expect(WeatherState.sample(TIMELINE, 300.0, HEAT.default_ambient).whiteout == 0.0, "no white-out before the blizzard")
	_expect(absf(start.wind_direction.length() - 1.0) < 0.01 and absf(start.wind_direction.y) < 0.001, "wind is flat and unit")


func _check_cone() -> void:
	var origin := Vector3.ZERO
	var fwd := Vector3.FORWARD
	_expect(SearchlightControl.cone_contains(origin, fwd, 55.0, 18.0, Vector3(0, 0, -30)), "straight ahead is lit")
	_expect(SearchlightControl.cone_contains(origin, fwd, 55.0, 18.0, Vector3(5, 0, -30)), "a little aside is lit")
	_expect(not SearchlightControl.cone_contains(origin, fwd, 55.0, 18.0, Vector3(15, 0, -30)), "far aside is dark")
	_expect(not SearchlightControl.cone_contains(origin, fwd, 55.0, 18.0, Vector3(0, 0, -70)), "beyond range is dark")
	_expect(not SearchlightControl.cone_contains(origin, fwd, 55.0, 18.0, Vector3(0, 0, 20)), "behind is dark")


func _check_budget() -> void:
	_expect(ThreatDirector.budget(THREATS, 30.0, false) == 0, "no eaters in the first minute")
	_expect(ThreatDirector.budget(THREATS, 120.0, false) == 1, "one eater after 90 s")
	_expect(ThreatDirector.budget(THREATS, 600.0, false) == 3, "three late")
	_expect(ThreatDirector.budget(THREATS, 600.0, true) == 4, "storm adds one")
	_expect(ThreatDirector.budget(THREATS, 30.0, true) == 0, "storm adds none while calm")


func _check_eater() -> void:
	# Creeps to a target 30 m away and starts feeding.
	var brain := LightEaterBrain.new(THREATS, Vector3(0, 0, 30))
	var t: float = 0.0
	while not brain.is_feeding() and t < 30.0:
		brain.step(DT, Vector3.ZERO, THREATS.player_reach, false, false, Vector3.ZERO)
		t += DT
	var expected: float = (30.0 - THREATS.player_reach) / THREATS.approach_speed
	_expect(brain.is_feeding() and absf(t - expected) < 1.0, "reaches and feeds in ~%.1f s (took %.1f)" % [expected, t])
	# A walking player (3.2 m/s) cannot outrun it, a sprinting one (5.2) can.
	_expect(THREATS.approach_speed > 3.2 and THREATS.approach_speed < 5.2, "sprint escapes, walking does not")

	# Light: it flees at once, and dissolves after enough of it.
	var lit := LightEaterBrain.new(THREATS, Vector3(0, 0, 10))
	lit.step(DT, Vector3.ZERO, 2.0, true, false, Vector3.ZERO)
	_expect(lit.state == LightEaterBrain.State.FLEE, "light makes it flee")
	var before: float = lit.position.z
	lit.step(DT, Vector3.ZERO, 2.0, false, false, Vector3.ZERO)
	_expect(lit.position.z > before, "it flees away from the light")
	var held: float = DT
	while lit.state != LightEaterBrain.State.GONE and held < 10.0:
		lit.step(DT, Vector3.ZERO, 2.0, true, false, Vector3.ZERO)
		held += DT
	_expect(lit.state == LightEaterBrain.State.GONE and absf(held - THREATS.banish_lit_seconds) < 0.2,
			"dissolves after %.1f s of light (took %.1f)" % [THREATS.banish_lit_seconds, held])

	# A flare keeps it away but does not dissolve it; it comes back afterwards.
	var scared := LightEaterBrain.new(THREATS, Vector3(0, 0, 9))
	scared.step(DT, Vector3.ZERO, 2.0, false, true, Vector3.ZERO)
	_expect(scared.state == LightEaterBrain.State.FLEE and scared.lit_seconds == 0.0, "a flare scares, never burns")
	var s: float = 0.0
	while scared.state == LightEaterBrain.State.FLEE and s < 10.0:
		scared.step(DT, Vector3.ZERO, 2.0, false, false, Vector3.ZERO)
		s += DT
	_expect(scared.state == LightEaterBrain.State.APPROACH, "after fleeing it hunts again")


func _check_body_heat() -> void:
	var calm: float = BodyHeat.rate(HEAT, true, 10.0, false)
	var windy: float = BodyHeat.rate(HEAT, true, 10.0, false, 1.0 + Weather.WIND_CHILL)
	_expect(windy < calm, "wind chill drains faster outside")
	var fed_on: float = BodyHeat.rate(HEAT, true, 10.0, false, 1.0, THREATS.player_drain)
	var seconds_to_freeze: float = BodyHeat.MAX_WARMTH / -fed_on
	_expect(seconds_to_freeze > 12.0 and seconds_to_freeze < 30.0,
			"an eater on you outside freezes you in 12-30 s (%.0f)" % seconds_to_freeze)
	var cabin := CabinHeat.new(HEAT)
	var gain: float = cabin.gain(true, 1, false)
	var drained: float = cabin.equilibrium(-38.0, gain - THREATS.hull_drain)
	_expect(drained < cabin.equilibrium(-38.0, gain) - 10.0, "an eater on the hull chills the cabin a lot")
