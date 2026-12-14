class_name DialGauge
extends Node3D
## A round dial with a needle and a small engraved label, placed in the cab.
## Grey-box stand-in for a modelled gauge; `value` drives the needle.

const SWEEP: float = deg_to_rad(240.0)
const RADIUS: float = 0.11

var min_value: float = 0.0
var max_value: float = 1.0
var _needle_pivot: Node3D
var _readout: Label3D


## `title` shows under the dial until the first `set_value`.
func build(title: String, p_min: float, p_max: float, face_color: Color) -> void:
	min_value = p_min
	max_value = p_max
	var face := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = 0.02
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = face_color
	face_material.roughness = 0.6
	disc.material = face_material
	face.mesh = disc
	face.rotation.x = PI * 0.5  # face the driver (+Z)
	add_child(face)

	_needle_pivot = Node3D.new()
	_needle_pivot.position.z = 0.015
	add_child(_needle_pivot)
	var needle := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.008, RADIUS * 0.85, 0.004)
	var needle_material := StandardMaterial3D.new()
	needle_material.albedo_color = Color(0.85, 0.12, 0.08)
	needle_material.emission_enabled = true
	needle_material.emission = Color(0.6, 0.05, 0.02)
	bar.material = needle_material
	needle.mesh = bar
	needle.position.y = RADIUS * 0.42
	_needle_pivot.add_child(needle)

	_readout = Label3D.new()
	_readout.font_size = 20
	_readout.pixel_size = 0.0012
	_readout.position = Vector3(0.0, -RADIUS - 0.03, 0.012)
	_readout.modulate = Color(0.95, 0.9, 0.75)
	_readout.text = title
	add_child(_readout)


func set_value(value: float, readout: String) -> void:
	var t: float = inverse_lerp(min_value, max_value, clampf(value, min_value, max_value))
	_needle_pivot.rotation.z = SWEEP * 0.5 - t * SWEEP
	_readout.text = readout
