class_name PanelLamp
extends MeshInstance3D
## A small indicator lamp: glows when on, dull when off.

var _material: StandardMaterial3D


func build(color: Color, radius: float = 0.035) -> void:
	var bulb := SphereMesh.new()
	bulb.radius = radius
	bulb.height = radius * 2.0
	_material = StandardMaterial3D.new()
	_material.albedo_color = color.darkened(0.6)
	_material.emission_enabled = true
	_material.emission = color
	bulb.material = _material
	mesh = bulb
	set_on(false)


func set_on(on: bool) -> void:
	_material.emission_energy_multiplier = 3.0 if on else 0.0
