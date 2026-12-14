extends SceneTree
## Checks the vehicle systems' numbers against the MVP design targets.
## Exit code 1 on any problem.
##   godot --headless --path . --script res://tests/test_systems.gd

const FUEL: FuelConfig = preload("res://resources/power/fuel_mvp.tres")
const GENERATOR: GeneratorConfig = preload("res://resources/power/generator_mvp.tres")
const HEAT: HeatConfig = preload("res://resources/heat/heat_mvp.tres")
const DT: float = 0.1

var _errors: PackedStringArray = []


func _init() -> void:
	_check_fuel()
	_check_generator()
	_check_cabin()
	_check_body()
	_check_articulation()
	_check_sounds()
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


## Seconds until the tank is empty at a steady load.
func _endurance(throttle: float, divisions: int, stove: bool) -> float:
	var tank := FuelTank.new(FUEL)
	var t: float = 0.0
	while not tank.is_empty() and t < 7200.0:
		tank.step(DT, tank.burn_rate(true, throttle, divisions, stove))
		t += DT
	return t


func _check_fuel() -> void:
	var typical: float = _endurance(0.6, 3, false)
	_expect(typical >= 600.0 and typical <= 720.0,
			"fuel: typical driving should stall at 10-12 min without refuelling, got %.0f s" % typical)
	var flat_out: float = _endurance(1.0, 3, false)
	_expect(flat_out >= 420.0 and flat_out < typical,
			"fuel: full throttle should still last 7+ min, got %.0f s" % flat_out)
	var tank := FuelTank.new(FUEL)
	_expect(is_equal_approx(tank.add(1000.0), FUEL.capacity - FUEL.start_fuel), "fuel: add() must stop at capacity")
	_expect(tank.burn_rate(false, 1.0, 3, false) == 0.0, "fuel: engine off and stove out must burn nothing")


func _check_generator() -> void:
	var gen := Generator.new(GENERATOR)
	_expect(gen.requested_total() == 3 and gen.is_powered(), "generator: starts with 3 divisions, powered")
	var heating: int = gen.index_of(DataTypes.PowerLine.CABIN_HEATING)
	gen.cycle(heating)  # 1 -> 2: total 4 > 3
	_expect(gen.trips == 1 and gen.is_fuse_tripped(), "generator: overload must trip the fuse")
	_expect(gen.levels[heating] == 0, "generator: the overloading switch drops to 0")
	_expect(gen.output(DataTypes.PowerLine.SEARCHLIGHT_SONAR) == 0, "generator: no power while the fuse is out")
	for i: int in int(GENERATOR.fuse_seconds / DT) + 1:
		gen.step(DT, true)
	_expect(gen.is_powered() and gen.output(DataTypes.PowerLine.SEARCHLIGHT_SONAR) == 1, "generator: power returns after the fuse time")
	gen.step(DT, false)
	_expect(not gen.is_powered() and gen.divisions_in_use() == 0, "generator: no engine, no power")
	gen = Generator.new(GENERATOR)
	gen.set_level(gen.index_of(DataTypes.PowerLine.CABIN_HEATING), 0)
	gen.cycle(gen.index_of(DataTypes.PowerLine.TRACTION_BOOST))  # 1 -> 2, total 3
	gen.cycle(gen.index_of(DataTypes.PowerLine.TRACTION_BOOST))  # 2 -> 0
	_expect(gen.trips == 0 and gen.levels[gen.index_of(DataTypes.PowerLine.TRACTION_BOOST)] == 0,
			"generator: cycling wraps to 0")


func _check_cabin() -> void:
	var cabin := CabinHeat.new(HEAT)
	var ambient: float = HEAT.default_ambient
	var comfy: float = cabin.equilibrium(ambient, cabin.gain(true, 1, false))
	_expect(comfy >= 8.0 and comfy <= 20.0, "cabin: engine + 1 heating division should settle at 8-20 °C, got %.1f" % comfy)
	var engine_only: float = cabin.equilibrium(ambient, cabin.gain(true, 0, false))
	_expect(engine_only < HEAT.body_comfort_temperature, "cabin: engine heat alone must not be enough, got %.1f" % engine_only)
	var stove_only: float = cabin.equilibrium(ambient, cabin.gain(false, 0, true))
	_expect(stove_only > HEAT.body_comfort_temperature - 2.0, "cabin: the stove alone should keep the cabin near comfort, got %.1f" % stove_only)
	# Engine dies: how long until the cabin is below comfort?
	var t: float = 0.0
	while cabin.temperature > HEAT.body_comfort_temperature and t < 3600.0:
		cabin.step(DT, ambient, 0.0)
		t += DT
	_expect(t >= 45.0 and t <= 180.0, "cabin: after a stall it should get cold in 45-180 s, got %.0f s" % t)


func _check_body() -> void:
	var warmth: float = BodyHeat.MAX_WARMTH
	var t: float = 0.0
	while warmth > 0.0 and t < 3600.0:
		warmth = BodyHeat.step(warmth, DT, BodyHeat.rate(HEAT, true, 15.0, false))
		t += DT
	_expect(t >= 90.0 and t <= 150.0, "body: a full bar outside should last 1.5-2.5 min, got %.0f s" % t)
	_expect(BodyHeat.rate(HEAT, false, 15.0, false) > 0.0, "body: a warm cabin must warm you")
	_expect(BodyHeat.rate(HEAT, false, -20.0, false) < 0.0, "body: a frozen cabin must chill you")
	_expect(BodyHeat.rate(HEAT, false, -20.0, true) >= HEAT.body_recover_stove, "body: a lit stove warms even in a frozen cabin")


## The hitch bends the way the crawler turns, within its stops, at the rams' rate.
func _check_articulation() -> void:
	var right: float = Articulation.target_yaw(8.0, -0.3)
	_expect(right > 0.2 and right < Articulation.MAX_YAW, "right turn swings the module right: %.2f" % right)
	_expect(is_equal_approx(Articulation.target_yaw(8.0, 0.3), -right), "left turn mirrors the right one")
	_expect(absf(Articulation.target_yaw(8.0, 0.0)) < 0.001, "straight ahead: no bend")
	_expect(is_equal_approx(Articulation.target_yaw(0.0, -1.0), Articulation.MAX_YAW), "pivot turn on the spot: joint at its stop")
	_expect(Articulation.target_yaw(-3.0, -0.3) < 0.0, "reversing in a right-hand yaw bends the other way")
	_expect(Articulation.target_pitch(0.5, 10.0) < 0.0, "ground rising behind lifts the rear end")
	_expect(is_equal_approx(Articulation.target_pitch(-5.0, 10.0), Articulation.MAX_PITCH), "pitch has stops")
	var joint := Articulation.new()
	joint.step(0.5, Articulation.MAX_YAW, 0.0)
	_expect(is_equal_approx(joint.yaw, Articulation.YAW_RATE * 0.5), "rams limit the swing rate")
	var pivot := Vector3(0.0, -1.5, -1.6)
	_expect(joint.rear_transform(pivot) * pivot == pivot, "the hitch itself does not move")
	var tail: Vector3 = joint.rear_transform(pivot) * (pivot + Vector3(0.0, 0.0, 9.0))
	_expect(tail.x > 0.5, "positive yaw puts the rear end to the right: %s" % tail)


## Synthesized sounds build and loop where they should (nothing to license).
func _check_sounds() -> void:
	for pair: Array in [["horn", ProceduralSounds.horn(), false], ["wind", ProceduralSounds.wind_loop(), true],
			["diesel", ProceduralSounds.diesel_loop(), true], ["stove", ProceduralSounds.stove_loop(), true],
			["relay", ProceduralSounds.relay_click(), false], ["whine", ProceduralSounds.eater_whine(), true]]:
		var stream: AudioStreamWAV = pair[1]
		_expect(stream.data.size() > 1000, "sound %s is empty" % pair[0])
		_expect((stream.loop_mode == AudioStreamWAV.LOOP_FORWARD) == pair[2], "sound %s loop mode" % pair[0])
