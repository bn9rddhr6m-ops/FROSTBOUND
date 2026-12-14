class_name Weather
extends Node3D
## The night's weather on every peer: fog, falling snow, wind sound, and the
## numbers the simulation needs (outside temperature, wind for players outside).
##
## Nothing is replicated: each peer samples WeatherTimeline at the session clock,
## which GameSession already sends. The host feeds the result into the heat model.

## Depth fog starts this far from the camera, so the cabin stays clear.
const FOG_BEGIN: float = 4.0
const SNOW_AMOUNT: int = 4000
const SNOW_BOX: Vector3 = Vector3(36.0, 18.0, 36.0)
## Wind push on a player standing outside at wind 1.0, m/s.
const WIND_PUSH: float = 1.4
## Body heat drain outside grows by this share at wind 1.0 (wind chill).
const WIND_CHILL: float = 0.6
const SNOW_FALL_SPEED: float = 2.2
const WIND_SPEED_AT_FULL: float = 16.0
const WIND_VOLUME_OUTSIDE_DB: float = -6.0
const WIND_VOLUME_INSIDE_DB: float = -20.0

static var instance: Weather

var timeline: WeatherTimeline
var session: GameSession
var crawler: Crawler
var base_temperature: float = -30.0
var state: WeatherState
## Lowest visibility seen this run (test report).
var stat_min_visibility: float = INF

var _environment: Environment
var _snow: GPUParticles3D
var _snow_material: ParticleProcessMaterial
var _wind_sound: AudioStreamPlayer
## The hatch just opened: the storm howls in for a moment.
var _hatch_gust: float = 0.0
var _was_inside: bool = true


func setup(p_timeline: WeatherTimeline, p_session: GameSession, p_crawler: Crawler,
		p_base_temperature: float, world_environment: WorldEnvironment) -> void:
	timeline = p_timeline
	session = p_session
	crawler = p_crawler
	base_temperature = p_base_temperature
	instance = self
	if world_environment != null:
		_environment = world_environment.environment
		_environment.fog_mode = Environment.FOG_MODE_DEPTH
		_environment.fog_depth_begin = FOG_BEGIN
		_environment.fog_depth_curve = 1.6
		# In depth mode density is the fog's strength at fog_depth_end: 1 = opaque.
		_environment.fog_density = 1.0
	_build_snow()
	_build_wind_sound()

	_sample()


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Weather now (never null after setup).
func current() -> WeatherState:
	return state


## Extra outside drain factor for body heat: 1.0 calm, up to 1 + WIND_CHILL.
func wind_chill_factor() -> float:
	return 1.0 + WIND_CHILL * state.wind


## Velocity the wind adds to a player standing outside, m/s.
func wind_push() -> Vector3:
	return state.wind_direction * state.wind * WIND_PUSH


func _sample() -> void:
	state = WeatherState.sample(timeline, session.clock() if session != null else 0.0, base_temperature)
	stat_min_visibility = minf(stat_min_visibility, state.visibility)


func _process(_delta: float) -> void:
	_sample()
	if _environment != null:
		_environment.fog_depth_end = state.visibility
		# Polar night: the fog is dark; thick snow is a shade paler.
		_environment.fog_light_color = Color(0.05, 0.065, 0.09).lerp(Color(0.09, 0.105, 0.13), state.wind)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_snow.global_position = camera.global_position + state.wind_direction * -6.0
	_snow.amount_ratio = 0.12 + 0.88 * state.wind
	var drift: Vector3 = state.wind_direction * state.wind * WIND_SPEED_AT_FULL
	_snow_material.direction = (drift + Vector3.DOWN * SNOW_FALL_SPEED).normalized()
	var speed: float = (drift + Vector3.DOWN * SNOW_FALL_SPEED).length()
	_snow_material.initial_velocity_min = speed * 0.8
	_snow_material.initial_velocity_max = speed * 1.2
	if _wind_sound != null:
		var inside: bool = _local_player_inside()
		if inside != _was_inside:
			_hatch_gust = 1.0  # we just went through the hatch
		_was_inside = inside
		_hatch_gust = move_toward(_hatch_gust, 0.0, _delta / 1.8)
		var level: float = WIND_VOLUME_INSIDE_DB if inside else WIND_VOLUME_OUTSIDE_DB
		if inside:
			level = lerpf(level, WIND_VOLUME_OUTSIDE_DB, _hatch_gust)
		_wind_sound.volume_db = level + linear_to_db(maxf(0.15 + 0.85 * state.wind, 0.001))
		_wind_sound.pitch_scale = 0.8 + 0.4 * state.wind + 0.05 * sin(Time.get_ticks_msec() * 0.0007)


func _local_player_inside() -> bool:
	if crawler == null or crawler.interior_space == null or not is_inside_tree():
		return true
	var me := crawler.interior_space.get_node_or_null(str(multiplayer.get_unique_id())) as Player
	return me == null or not me.outside


func _build_snow() -> void:
	_snow_material = ParticleProcessMaterial.new()
	_snow_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_snow_material.emission_box_extents = SNOW_BOX * 0.5
	_snow_material.spread = 8.0
	_snow_material.gravity = Vector3.ZERO
	_snow_material.turbulence_enabled = true
	_snow_material.turbulence_noise_strength = 0.6
	_snow_material.turbulence_noise_scale = 4.0
	_snow_material.scale_min = 0.6
	_snow_material.scale_max = 1.4
	_snow_material.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT

	var flake_material := StandardMaterial3D.new()
	flake_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flake_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_material.albedo_color = Color(0.85, 0.9, 1.0, 0.55)
	var flake := QuadMesh.new()
	flake.size = Vector2(0.035, 0.035)
	flake.material = flake_material

	_snow = GPUParticles3D.new()
	_snow.name = "Snow"
	_snow.top_level = true
	_snow.local_coords = false
	_snow.amount = SNOW_AMOUNT
	_snow.lifetime = 3.0
	_snow.preprocess = 3.0
	_snow.process_material = _snow_material
	_snow.draw_pass_1 = flake
	_snow.visibility_aabb = AABB(-SNOW_BOX, SNOW_BOX * 2.0)
	add_child(_snow)

	# Flakes vanish when they reach the crawler, so it never snows in the cabin.
	if crawler != null:
		# One shield per section of the two-section model.
		var boxes: Array[AABB] = CrawlerLayout.exterior_boxes()
		for i: int in boxes.size():
			var shield := GPUParticlesCollisionBox3D.new()
			shield.name = "SnowShield" if i == 0 else "SnowShield%d" % (i + 1)
			shield.size = boxes[i].size + Vector3(0.2, 0.2, 0.2)
			shield.position = boxes[i].get_center()
			crawler.add_child(shield)


func _build_wind_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_wind_sound = AudioStreamPlayer.new()
	_wind_sound.name = "WindSound"
	_wind_sound.stream = ProceduralSounds.wind_loop()
	_wind_sound.autoplay = true
	add_child(_wind_sound)
