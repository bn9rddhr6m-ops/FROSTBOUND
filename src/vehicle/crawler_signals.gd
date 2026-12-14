class_name CrawlerSignals
extends Node3D
## Landmarks that help crew find the crawler in the dark: an amber flashing
## beacon on the roof and the horn. Presentation only; the host decides when
## the horn sounds (Crawler.request_horn).

const BEACON_COLOR: Color = Color(1.0, 0.55, 0.12)
## Flash period and how long the light stays on in each period, s.
const FLASH_PERIOD: float = 1.2
const FLASH_ON: float = 0.25
const BEACON_RANGE: float = 35.0
const BEACON_ENERGY: float = 3.0

var _beacon_light: OmniLight3D
var _beacon_material: StandardMaterial3D
var _horn: AudioStreamPlayer3D
var _time: float = 0.0


func build(hull: Vector3) -> void:
	var hy: float = hull.y * 0.5
	var hz: float = hull.z * 0.5
	var roof_point: Vector3 = CrawlerLayout.beacon_point(hull)

	_beacon_material = StandardMaterial3D.new()
	_beacon_material.albedo_color = BEACON_COLOR
	_beacon_material.emission_enabled = true
	_beacon_material.emission = BEACON_COLOR
	var lamp_mesh := CylinderMesh.new()
	lamp_mesh.top_radius = 0.14
	lamp_mesh.bottom_radius = 0.18
	lamp_mesh.height = 0.3
	lamp_mesh.material = _beacon_material
	var lamp := MeshInstance3D.new()
	lamp.name = "BeaconLamp"
	lamp.mesh = lamp_mesh
	lamp.position = roof_point
	add_child(lamp)

	_beacon_light = OmniLight3D.new()
	_beacon_light.name = "BeaconLight"
	_beacon_light.light_color = BEACON_COLOR
	_beacon_light.omni_range = BEACON_RANGE
	_beacon_light.position = roof_point + Vector3(0.0, 0.3, 0.0)
	add_child(_beacon_light)

	_horn = AudioStreamPlayer3D.new()
	_horn.name = "Horn"
	_horn.stream = ProceduralSounds.horn()
	_horn.position = Vector3(0.0, hy, -hz + 1.0)
	_horn.unit_size = 25.0
	_horn.max_distance = 400.0
	_horn.max_db = 6.0
	add_child(_horn)


func sound_horn() -> void:
	_horn.play()


func is_horn_playing() -> bool:
	return _horn.playing


func _process(delta: float) -> void:
	_time = fmod(_time + delta, FLASH_PERIOD)
	# Quick rise, softer fall: a hard on/off reads as the picture flickering.
	# Never exactly 0, so the light stays in the per-mesh light lists.
	var flash: float = smoothstep(0.0, 0.06, _time) * (1.0 - smoothstep(FLASH_ON * 0.5, FLASH_ON + 0.25, _time))
	_beacon_light.light_energy = maxf(BEACON_ENERGY * flash, 0.02)
	_beacon_material.emission_energy_multiplier = lerpf(0.2, 4.0, flash)
