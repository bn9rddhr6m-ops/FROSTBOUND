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

	_build_bezel()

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


## Dark housing, brass bezel, tick marks, centre cap and a glass cover over the face.
func _build_bezel() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.06, 0.06)
	dark.roughness = 0.5
	dark.metallic = 0.6
	var housing := CylinderMesh.new()
	housing.top_radius = RADIUS * 1.12
	housing.bottom_radius = RADIUS * 1.18
	housing.height = 0.05
	housing.radial_segments = 32
	housing.material = dark
	var body := MeshInstance3D.new()
	body.mesh = housing
	body.rotation.x = PI * 0.5
	body.position.z = -0.02
	add_child(body)

	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.62, 0.46, 0.2)
	brass.metallic = 1.0
	brass.roughness = 0.3
	var ring := TorusMesh.new()
	ring.inner_radius = RADIUS * 0.98
	ring.outer_radius = RADIUS * 1.14
	ring.rings = 32
	ring.ring_segments = 8
	ring.material = brass
	var bezel := MeshInstance3D.new()
	bezel.mesh = ring
	bezel.rotation.x = PI * 0.5
	bezel.position.z = 0.012
	add_child(bezel)

	# Tick marks over the needle's sweep, a long one every third.
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.05, 0.05, 0.05)
	ink.roughness = 0.8
	var ticks: int = 13
	for i: int in ticks:
		var a: float = SWEEP * 0.5 - SWEEP * float(i) / float(ticks - 1)
		var long: bool = i % 3 == 0
		var tick := BoxMesh.new()
		tick.size = Vector3(0.004 if long else 0.0025, RADIUS * (0.2 if long else 0.12), 0.002)
		tick.material = ink
		var mark := MeshInstance3D.new()
		mark.mesh = tick
		var r: float = RADIUS * (0.8 if long else 0.84)
		mark.position = Vector3(-sin(a) * r, cos(a) * r, 0.0105)
		mark.rotation.z = a
		add_child(mark)

	var cap := CylinderMesh.new()
	cap.top_radius = 0.012
	cap.bottom_radius = 0.012
	cap.height = 0.01
	cap.material = brass
	var hub := MeshInstance3D.new()
	hub.mesh = cap
	hub.rotation.x = PI * 0.5
	hub.position.z = 0.02
	add_child(hub)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.8, 0.85, 0.85, 0.12)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	var lens := CylinderMesh.new()
	lens.top_radius = RADIUS
	lens.bottom_radius = RADIUS
	lens.height = 0.002
	lens.radial_segments = 32
	lens.material = glass
	var cover := MeshInstance3D.new()
	cover.mesh = lens
	cover.rotation.x = PI * 0.5
	cover.position.z = 0.03
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cover)


func set_value(value: float, readout: String) -> void:
	var t: float = inverse_lerp(min_value, max_value, clampf(value, min_value, max_value))
	_needle_pivot.rotation.z = SWEEP * 0.5 - t * SWEEP
	_readout.text = readout
