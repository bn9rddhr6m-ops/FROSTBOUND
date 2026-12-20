class_name Weather
extends Node3D
## The night's weather on every peer: fog, falling snow, wind sound, and the
## numbers the simulation needs (outside temperature, wind for players outside).
##
## Nothing is replicated: each peer samples WeatherTimeline at the session clock,
## which GameSession already sends. The host feeds the result into the heat model.

## Depth fog starts this far from the camera, so the cabin stays clear.
const FOG_BEGIN: float = 4.0
const SNOW_AMOUNT: int = 12000
## Blowing snow: big soft puffs streaming low over the ground in the wind.
const DRIFT_AMOUNT: int = 900
const DRIFT_BOX: Vector3 = Vector3(50.0, 2.0, 50.0)
## Volumetric fog density in calm air and in a full blizzard: lamps and the
## searchlight cut visible beams through the snow.
const VOLUMETRIC_CALM: float = 0.002
const VOLUMETRIC_STORM: float = 0.035
## Extra volumetric density and the fog's colour at the height of a white-out.
const VOLUMETRIC_WHITEOUT: float = 0.06
const WHITEOUT_FOG: Color = Color(0.2, 0.215, 0.24)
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
var _drift: GPUParticles3D
var _drift_material: ParticleProcessMaterial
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
		_environment.volumetric_fog_enabled = true
		_environment.volumetric_fog_albedo = Color(0.85, 0.88, 0.95)
		_environment.volumetric_fog_length = 48.0
		_environment.volumetric_fog_anisotropy = 0.35
		_environment.volumetric_fog_ambient_inject = 0.15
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
		_environment.fog_light_color = Color(0.05, 0.065, 0.09).lerp(Color(0.12, 0.135, 0.165), state.wind)
		# Thick snow hides the stars; a clear night keeps them.
		var storm: float = clampf(1.0 - state.visibility / timeline.base_visibility, 0.0, 1.0)
		_environment.fog_sky_affect = lerpf(0.25, 1.0, storm)
		_environment.volumetric_fog_density = lerpf(VOLUMETRIC_CALM, VOLUMETRIC_STORM, storm) \
				+ VOLUMETRIC_WHITEOUT * state.whiteout
		# White-out: the snow is so thick the lamps' light comes back off it.
		_environment.fog_light_color = _environment.fog_light_color.lerp(WHITEOUT_FOG, state.whiteout)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_snow.global_position = camera.global_position + state.wind_direction * -6.0
	_snow.amount_ratio = 0.08 + 0.92 * state.wind
	if camera != null:
		_drift.global_position = camera.global_position * Vector3(1.0, 0.0, 1.0) \
				+ Vector3(0.0, _ground_under(camera.global_position), 0.0) - state.wind_direction * 20.0
	_drift.amount_ratio = clampf((state.wind - 0.25) / 0.75, 0.0, 1.0)
	_drift_material.direction = state.wind_direction
	_drift_material.initial_velocity_min = state.wind * WIND_SPEED_AT_FULL * 0.7
	_drift_material.initial_velocity_max = state.wind * WIND_SPEED_AT_FULL * 1.1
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
	flake_material.albedo_color = Color(0.85, 0.9, 1.0, 0.7)
	# Round soft flakes, not square pixels, when one drifts past the lens.
	flake_material.albedo_texture = _soft_dot()
	var flake := QuadMesh.new()
	flake.size = Vector2(0.045, 0.045)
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

	_build_drift()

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


func _build_drift() -> void:
	_drift_material = ParticleProcessMaterial.new()
	_drift_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_drift_material.emission_box_extents = DRIFT_BOX * 0.5
	_drift_material.spread = 6.0
	_drift_material.gravity = Vector3.ZERO
	_drift_material.turbulence_enabled = true
	_drift_material.turbulence_noise_strength = 1.2
	_drift_material.turbulence_noise_scale = 6.0
	_drift_material.scale_min = 0.6
	_drift_material.scale_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color(1, 1, 1, 1))
	fade.add_point(0.7, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	_drift_material.color_ramp = ramp
	_drift_material.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT

	var puff_material := StandardMaterial3D.new()
	puff_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_material.vertex_color_use_as_albedo = true
	puff_material.albedo_color = Color(0.7, 0.75, 0.85, 0.12)
	puff_material.albedo_texture = _soft_dot()
	puff_material.proximity_fade_enabled = true
	puff_material.proximity_fade_distance = 0.8
	var puff := QuadMesh.new()
	puff.size = Vector2(2.4, 0.9)
	puff.material = puff_material

	_drift = GPUParticles3D.new()
	_drift.name = "Drift"
	_drift.top_level = true
	_drift.local_coords = false
	_drift.amount = DRIFT_AMOUNT
	_drift.lifetime = 4.0
	_drift.preprocess = 4.0
	_drift.process_material = _drift_material
	_drift.draw_pass_1 = puff
	_drift.visibility_aabb = AABB(-DRIFT_BOX * 2.0, DRIFT_BOX * 4.0)
	add_child(_drift)


## A soft round spot (radial gradient), generated, nothing to license.
static func _soft_dot() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


## Ground height under a point (world layer), or the point's own height.
func _ground_under(at: Vector3) -> float:
	var from := Vector3(at.x, at.y + 20.0, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, Crawler.WORLD_LAYER)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else at.y - 1.6


func _build_wind_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_wind_sound = AudioStreamPlayer.new()
	_wind_sound.name = "WindSound"
	_wind_sound.stream = ProceduralSounds.wind_loop()
	_wind_sound.autoplay = true
	add_child(_wind_sound)
