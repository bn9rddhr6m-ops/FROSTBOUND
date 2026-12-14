class_name Flare
extends Node3D
## A burning red hand flare stuck in the snow. Світлоїди will not come within
## ThreatConfig.flare_radius of it while it burns. Spawned by ThreatDirector.

var net_id: int = 0
## Seconds of burn left (the host counts down and removes it).
var burn_left: float = 30.0

var _light: OmniLight3D
var _t: float = 0.0


func setup(p_id: int, at: Vector3, seconds: float) -> void:
	net_id = p_id
	name = "F%d" % p_id
	position = at
	burn_left = seconds


func _ready() -> void:
	var stick := CylinderMesh.new()
	stick.top_radius = 0.025
	stick.bottom_radius = 0.025
	stick.height = 0.35
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.7, 0.1, 0.05)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.25, 0.1)
	material.emission_energy_multiplier = 3.0
	stick.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = stick
	mesh.position.y = 0.17
	mesh.rotation.x = 0.25
	add_child(mesh)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.25, 0.12)
	_light.omni_range = 12.0
	_light.light_energy = 3.0
	_light.position.y = 0.45
	_light.shadow_enabled = true
	add_child(_light)


func _process(delta: float) -> void:
	_t += delta
	_light.light_energy = 2.6 + 0.5 * sin(_t * 23.0) + 0.3 * sin(_t * 37.0)
