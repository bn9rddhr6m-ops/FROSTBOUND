class_name Depot
extends Node3D
## «Депо-7»: the start station at a region's entry. A two-bay hangar the
## Mammoth starts in, a tambour and the duty room with the stove and the map,
## a yard with the fuel tank and a radio tower with a red light.
## Design: https://claude.ai/artifact/XAPZfjZjP3kN2L5ZjDjNU3
##
## Built in code from simple shapes with one procedural surface shader, so it
## needs no third-party assets. Local frame: origin = the region's entry node
## on the ground, the road leaves towards -Z, the crawler starts at the origin.
## This step is the building only; levers, the gate and spawning in the duty
## room come next.

## Hangar inside, metres (x across, z along the crawler, y up).
const HANGAR_X: Vector2 = Vector2(-7.0, 19.0)
const HANGAR_Z: Vector2 = Vector2(-14.0, 20.0)
const EAVE: float = 9.0
const RIDGE: float = 11.5
const RIDGE_X: float = 6.0
const WALL_T: float = 0.2
const COLUMN_STEP: float = 6.0
## Gate of bay 1 (the Mammoth's bay).
const GATE_HALF_WIDTH: float = 4.0
const GATE_HEIGHT: float = 8.0
## Inspection pit under the crawler.
const PIT: Rect2 = Rect2(-0.6, -9.0, 1.2, 18.0)
const PIT_DEPTH: float = 1.4
## Tambour and duty room east of the hangar.
const TAMBOUR: Rect2 = Rect2(19.0, 3.0, 3.0, 4.0)
const ROOM: Rect2 = Rect2(22.0, 1.5, 6.5, 6.0)
const ROOM_HEIGHT: float = 3.0
## Yard.
const TANK_POS: Vector3 = Vector3(31.0, 0.0, -9.0)
const YARD_LAMP_POS: Vector3 = Vector3(26.5, 0.0, -13.0)
const TOWER_POS: Vector3 = Vector3(-13.0, 0.0, -19.0)
const TOWER_HEIGHT: float = 20.0
## Station lights switch off beyond this distance from the camera.
const LIGHT_FADE: float = 220.0

const SURFACE: Shader = preload("res://src/world/shaders/surface.gdshader")
const SODIUM: Color = Color(1.0, 0.62, 0.3)
const WARM: Color = Color(1.0, 0.72, 0.45)

var _body: StaticBody3D
var _materials: Dictionary = {}
var _noise: NoiseTexture2D
var _stove_light: OmniLight3D
var _tower_light: OmniLight3D
var _tower_bulb: MeshInstance3D
var _time: float = 0.0
var _world: RegionWorld


## Builds the depot at `at` (ground point of the entry node) under parent.
static func build(parent: Node3D, at: Vector3, world: RegionWorld) -> Depot:
	var depot := Depot.new()
	depot.name = "Depot7"
	depot.position = at
	depot._world = world
	parent.add_child(depot)
	depot._build()
	print("[depot] built at %s lights=%d colliders=%d" % [at.snapped(Vector3.ONE * 0.1), depot.find_children("*", "Light3D", true, false).size(), depot._body.get_child_count()])
	return depot


func _process(delta: float) -> void:
	_time += delta
	if _stove_light != null:
		# Firelight: a few out-of-step sines read as a living flame.
		var f: float = 0.82 + 0.1 * sin(_time * 7.3) + 0.06 * sin(_time * 13.1 + 1.7) + 0.05 * sin(_time * 2.3)
		_stove_light.light_energy = 2.2 * f
	if _tower_light != null:
		var on: bool = fmod(_time, 1.6) < 0.25
		_tower_light.light_energy = 6.0 if on else 0.0
		_tower_bulb.visible = on


func _build() -> void:
	_noise = NoiseTexture2D.new()
	_noise.width = 512
	_noise.height = 512
	_noise.seamless = true
	_noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.012
	fn.fractal_octaves = 5
	fn.seed = 7
	_noise.noise = fn
	_body = StaticBody3D.new()
	_body.name = "Collision"
	_body.collision_layer = Crawler.WORLD_LAYER
	_body.collision_mask = 0
	add_child(_body)
	_build_hangar_shell()
	_build_hangar_frame()
	_build_hangar_floor()
	_build_gates()
	_build_hangar_fittings()
	_build_hangar_lights()
	_build_tambour()
	_build_room()
	_build_yard()
	_build_tower()
	_build_snow_drifts()
	_build_signs()
	_build_interior_ambient()


# --- Materials ----------------------------------------------------------------

func _mat(key: String) -> Material:
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter(&"noise_tex", _noise)
	var p: Dictionary = {}
	match key:
		"frame":
			p = {"base_color": Color(0.17, 0.21, 0.25), "roughness": 0.55, "metallic": 0.5, "wear": 0.35, "rust": 0.35}
		"sheet_out":
			p = {"base_color": Color(0.36, 0.33, 0.3), "roughness": 0.6, "metallic": 0.55, "rust": 0.5, "corrugation": 0.2, "snow_cover": 1.0}
		"sheet_in":
			p = {"base_color": Color(0.47, 0.48, 0.48), "roughness": 0.5, "metallic": 0.65, "rust": 0.3, "corrugation": 0.2, "grime_height": 1.4}
		"roof_out":
			p = {"base_color": Color(0.3, 0.28, 0.26), "roughness": 0.6, "metallic": 0.5, "rust": 0.6, "corrugation": 0.2, "corrugation_axis": 2, "snow_cover": 1.0}
		"roof_in":
			p = {"base_color": Color(0.38, 0.38, 0.39), "roughness": 0.55, "metallic": 0.6, "rust": 0.35, "corrugation": 0.2, "corrugation_axis": 2}
		"concrete":
			p = {"base_color": Color(0.46, 0.45, 0.43), "roughness": 0.92, "speckle": 1.0, "grime_height": 0.0}
		"concrete_out":
			p = {"base_color": Color(0.42, 0.41, 0.4), "roughness": 0.92, "speckle": 1.0, "snow_cover": 1.0}
		"yellow":
			p = {"base_color": Color(0.78, 0.6, 0.08), "roughness": 0.6, "wear": 0.55}
		"black":
			p = {"base_color": Color(0.05, 0.05, 0.05), "roughness": 0.6, "wear": 0.3}
		"red":
			p = {"base_color": Color(0.58, 0.07, 0.05), "roughness": 0.45, "wear": 0.25}
		"green_paint":
			p = {"base_color": Color(0.17, 0.3, 0.24), "roughness": 0.6, "wear": 0.35, "grime_height": 0.5}
		"cream":
			p = {"base_color": Color(0.76, 0.72, 0.6), "roughness": 0.8, "wear": 0.1}
		"wood":
			p = {"base_color": Color(0.4, 0.27, 0.16), "roughness": 0.75, "wood_axis": 1}
		"wood_z":
			p = {"base_color": Color(0.36, 0.24, 0.14), "roughness": 0.75, "wood_axis": 3}
		"iron":
			p = {"base_color": Color(0.07, 0.07, 0.07), "roughness": 0.5, "metallic": 0.8, "rust": 0.3}
		"steel":
			p = {"base_color": Color(0.55, 0.56, 0.57), "roughness": 0.35, "metallic": 0.9, "rust": 0.1}
		"tank":
			p = {"base_color": Color(0.24, 0.3, 0.22), "roughness": 0.55, "metallic": 0.4, "wear": 0.4, "rust": 0.55, "snow_cover": 1.0}
		"drum_blue":
			p = {"base_color": Color(0.12, 0.2, 0.35), "roughness": 0.5, "metallic": 0.4, "wear": 0.5, "rust": 0.4}
		"drum_red":
			p = {"base_color": Color(0.45, 0.09, 0.06), "roughness": 0.5, "metallic": 0.4, "wear": 0.5, "rust": 0.4}
		"rubber":
			p = {"base_color": Color(0.04, 0.04, 0.04), "roughness": 0.85}
		"snow":
			p = {"base_color": Color(0.9, 0.93, 0.98), "roughness": 0.8, "snow_cover": 1.0}
		"paper":
			p = {"base_color": Color(0.83, 0.8, 0.7), "roughness": 0.9}
		"board":
			p = {"base_color": Color(0.1, 0.16, 0.13), "roughness": 0.85}
		"fabric":
			p = {"base_color": Color(0.25, 0.22, 0.18), "roughness": 0.95}
		"mitten":
			p = {"base_color": Color(0.5, 0.12, 0.08), "roughness": 0.95}
		_:
			p = {"base_color": Color(0.5, 0.5, 0.5)}
	for k: String in p:
		m.set_shader_parameter(StringName(k), p[k])
	_materials[key] = m
	return m


func _emissive(key: String, color: Color, energy: float) -> Material:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	_materials[key] = m
	return m


# --- Shapes -------------------------------------------------------------------

## A box by centre and size. collide adds the same box to the depot collision.
func _box(size: Vector3, center: Vector3, material: Material, collide: bool = false, rot_deg: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	mi.rotation_degrees = rot_deg
	(parent if parent != null else self).add_child(mi)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = (parent.transform if parent != null else Transform3D.IDENTITY) * mi.transform
		_body.add_child(cs)
	return mi


## Box spanning [a, b] on every axis.
func _span(a: Vector3, b: Vector3, material: Material, collide: bool = false) -> MeshInstance3D:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	return _box(hi - lo, (lo + hi) * 0.5, material, collide)


## A straight member from a to b with a w x h cross-section.
func _beam(a: Vector3, b: Vector3, w: float, h: float, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, h, a.distance_to(b))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	var up: Vector3 = Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT
	mi.look_at_from_position((a + b) * 0.5, b, up)
	return mi


## An I-beam column from the floor up: web and two flanges.
func _column(x: float, z: float, height: float, along_z: bool) -> void:
	var m: Material = _mat("frame")
	var d: float = 0.36
	var fw: float = 0.24
	if along_z:
		_box(Vector3(0.02 + 0.01, height, d), Vector3(x, height * 0.5, z), m)
		_box(Vector3(fw, height, 0.025), Vector3(x, height * 0.5, z - d * 0.5), m, true)
		_box(Vector3(fw, height, 0.025), Vector3(x, height * 0.5, z + d * 0.5), m, true)
	else:
		_box(Vector3(d, height, 0.03), Vector3(x, height * 0.5, z), m)
		_box(Vector3(0.025, height, fw), Vector3(x - d * 0.5, height * 0.5, z), m, true)
		_box(Vector3(0.025, height, fw), Vector3(x + d * 0.5, height * 0.5, z), m, true)
	# Base plate and anchor bolts.
	_box(Vector3(0.5, 0.03, 0.5), Vector3(x, 0.035, z), m)


func _cylinder(radius: float, height: float, center: Vector3, material: Material, axis: Vector3 = Vector3.UP, collide: bool = false, top_radius: float = -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = 20 if radius > 0.3 else 12
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	if axis == Vector3.RIGHT:
		mi.rotation_degrees = Vector3(0, 0, 90)
	elif axis == Vector3.BACK:
		mi.rotation_degrees = Vector3(90, 0, 0)
	add_child(mi)
	if collide:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = mi.transform
		_body.add_child(cs)
	return mi


func _sphere(radius: float, center: Vector3, material: Material, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	mi.scale = scale_v
	add_child(mi)
	return mi


## A soft dark patch on the floor (oil, soot, tracks) projected as a decal.
func _stain(at: Vector3, size: Vector2, strength: float) -> Decal:
	if not _materials.has("stain_tex"):
		var g := Gradient.new()
		g.set_color(0, Color(0.03, 0.025, 0.02, 0.9))
		g.set_color(1, Color(0.03, 0.025, 0.02, 0.0))
		g.add_point(0.55, Color(0.04, 0.035, 0.03, 0.55))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 128
		tex.height = 128
		_materials["stain_tex"] = tex
	var d := Decal.new()
	d.texture_albedo = _materials["stain_tex"]
	d.size = Vector3(size.x, 0.3, size.y)
	d.position = at
	d.rotation.y = fmod(at.x * 1.7 + at.z * 0.9, TAU)
	d.albedo_mix = strength
	d.modulate = Color(1, 1, 1, strength)
	d.cull_mask = 1
	add_child(d)
	return d


## A snow drift as a smooth mesh that meets the ground with no seam.
## Runs `length` m from `start` along `along`; `out` points away from the
## wall. A wall drift is tallest at the wall and tapers out over `width`;
## a free bank (wall = false) rises from both sides.
func _drift(start: Vector3, along: Vector3, out: Vector3, length: float, height: float, width: float, wall: bool, seed_value: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ns: int = maxi(4, int(length / 0.5))
	var nd: int = 12
	var f: float = float(seed_value) * 1.37
	for i: int in ns + 1:
		var s: float = float(i) / ns
		var along_m: float = s * length
		# Ends taper in; the crest wanders.
		var end_taper: float = smoothstep(0.0, 0.12, s) * smoothstep(1.0, 0.88, s)
		var h: float = height * end_taper * (0.75 + 0.15 * sin(along_m * 0.9 + f) + 0.1 * sin(along_m * 2.3 + f * 2.0))
		var w: float = width * (0.8 + 0.2 * sin(along_m * 0.6 + f * 3.0))
		for j: int in nd + 1:
			var t: float = float(j) / nd
			var d: float
			var y: float
			if wall:
				d = t * w
				y = h * pow(1.0 - t, 1.6)
			else:
				d = (t * 2.0 - 1.0) * w
				y = h * pow(maxf(0.0, 1.0 - (t * 2.0 - 1.0) * (t * 2.0 - 1.0)), 1.3)
			st.set_uv(Vector2(s, t))
			st.add_vertex(start + along * along_m + out * d + Vector3.UP * (y - 0.06))
	for i: int in ns:
		for j: int in nd:
			var a: int = i * (nd + 1) + j
			var b: int = a + nd + 1
			# Wind so the surface faces up whichever way `out` points.
			if along.cross(out).y < 0.0:
				st.add_index(a); st.add_index(b); st.add_index(a + 1)
				st.add_index(a + 1); st.add_index(b); st.add_index(b + 1)
			else:
				st.add_index(a); st.add_index(a + 1); st.add_index(b)
				st.add_index(a + 1); st.add_index(b + 1); st.add_index(b)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat("snow")
	add_child(mi)


## Flat painted text (stencils, signs). yaw: 0 faces +Z, 180 faces -Z.
func _stencil(text: String, center: Vector3, yaw_deg: float, size: int, color: Color, pitch_deg: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position = center
	l.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
	add_child(l)
	return l


func _omni(pos: Vector3, color: Color, energy: float, light_range: float, shadow: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadow
	l.distance_fade_enabled = true
	l.distance_fade_begin = LIGHT_FADE
	l.distance_fade_length = 40.0
	add_child(l)
	return l


# --- Hangar -------------------------------------------------------------------

func _build_hangar_shell() -> void:
	var x0: float = HANGAR_X.x
	var x1: float = HANGAR_X.y
	var z0: float = HANGAR_Z.x
	var z1: float = HANGAR_Z.y
	var t: float = WALL_T
	# Side walls: outer sheet, inner sheet, collision once.
	for x: float in [x0 - t * 0.5, x1 + t * 0.5]:
		var out_x: float = x + (-t * 0.5 if x < 0.0 else t * 0.5)
		var door_side: bool = x > 0.0
		if door_side:
			# Openings: yard door near the front, tambour door further back.
			_wall_x(x, z0, -10.6, out_x)
			_wall_x(x, -9.4, TAMBOUR.position.y + 1.4, out_x)
			_wall_x(x, TAMBOUR.position.y + 2.6, z1, out_x)
			_span(Vector3(x - t * 0.5, 2.2, -10.6), Vector3(x + t * 0.5, EAVE, -9.4), _mat("sheet_in"), true)
			_span(Vector3(x - t * 0.5, 2.2, TAMBOUR.position.y + 1.4), Vector3(x + t * 0.5, EAVE, TAMBOUR.position.y + 2.6), _mat("sheet_in"), true)
		else:
			_wall_x(x, z0, z1, out_x)
	# Back wall with its gable.
	_span(Vector3(x0, 0.0, z1), Vector3(x1, EAVE, z1 + t), _mat("sheet_in"), true)
	_span(Vector3(x0 - t, 0.0, z1 + t), Vector3(x1 + t, EAVE, z1 + t + 0.02), _mat("sheet_out"))
	_gable(z1 + t * 0.5, _mat("sheet_in"))
	# Front wall: bay 1 gate opening, bay 2 closed (its gate rusted shut).
	_span(Vector3(x0, 0.0, z0 - t), Vector3(-GATE_HALF_WIDTH, EAVE, z0), _mat("sheet_in"), true)
	_span(Vector3(GATE_HALF_WIDTH, 0.0, z0 - t), Vector3(x1, EAVE, z0), _mat("sheet_in"), true)
	_span(Vector3(-GATE_HALF_WIDTH, GATE_HEIGHT, z0 - t), Vector3(GATE_HALF_WIDTH, EAVE, z0), _mat("sheet_in"), true)
	_span(Vector3(x0 - t, 0.0, z0 - t - 0.02), Vector3(-GATE_HALF_WIDTH, EAVE, z0 - t), _mat("sheet_out"))
	_span(Vector3(GATE_HALF_WIDTH, 0.0, z0 - t - 0.02), Vector3(x1 + t, EAVE, z0 - t), _mat("sheet_out"))
	_span(Vector3(-GATE_HALF_WIDTH, GATE_HEIGHT, z0 - t - 0.02), Vector3(GATE_HALF_WIDTH, EAVE, z0 - t), _mat("sheet_out"))
	_gable(z0 - t * 0.5, _mat("sheet_out"))
	# Roof: two sloped planes of sheeting, snow on the outside.
	var half_span_l: float = RIDGE_X - x0 + 0.6
	var half_span_r: float = x1 - RIDGE_X + 0.6
	var slope_l: float = rad_to_deg(atan2(RIDGE - EAVE, RIDGE_X - x0))
	var slope_r: float = rad_to_deg(atan2(RIDGE - EAVE, x1 - RIDGE_X))
	var len_l: float = Vector2(RIDGE_X - x0, RIDGE - EAVE).length() + 0.6
	var len_r: float = Vector2(x1 - RIDGE_X, RIDGE - EAVE).length() + 0.6
	var depth: float = z1 - z0 + 1.0
	var cz: float = (z0 + z1) * 0.5
	_box(Vector3(len_l, 0.06, depth), Vector3((x0 + RIDGE_X) * 0.5 - 0.25, (EAVE + RIDGE) * 0.5 + 0.12, cz), _mat("roof_out"), false, Vector3(0, 0, slope_l))
	_box(Vector3(len_l, 0.02, depth), Vector3((x0 + RIDGE_X) * 0.5 - 0.25, (EAVE + RIDGE) * 0.5 + 0.06, cz), _mat("roof_in"), false, Vector3(0, 0, slope_l))
	_box(Vector3(len_r, 0.06, depth), Vector3((x1 + RIDGE_X) * 0.5 + 0.25, (EAVE + RIDGE) * 0.5 + 0.12, cz), _mat("roof_out"), false, Vector3(0, 0, -slope_r))
	_box(Vector3(len_r, 0.02, depth), Vector3((x1 + RIDGE_X) * 0.5 + 0.25, (EAVE + RIDGE) * 0.5 + 0.06, cz), _mat("roof_in"), false, Vector3(0, 0, -slope_r))
	# Snow load on the roof: thick soft layer.
	_box(Vector3(len_l - 0.3, 0.35, depth - 0.2), Vector3((x0 + RIDGE_X) * 0.5 - 0.25, (EAVE + RIDGE) * 0.5 + 0.33, cz), _mat("snow"), false, Vector3(0, 0, slope_l))
	_box(Vector3(len_r - 0.3, 0.35, depth - 0.2), Vector3((x1 + RIDGE_X) * 0.5 + 0.25, (EAVE + RIDGE) * 0.5 + 0.33, cz), _mat("snow"), false, Vector3(0, 0, -slope_r))
	# Ridge cap and gutters.
	_box(Vector3(0.5, 0.12, depth), Vector3(RIDGE_X, RIDGE + 0.25, cz), _mat("frame"))
	for gx: float in [x0 - 0.5, x1 + 0.5]:
		_box(Vector3(0.2, 0.15, depth), Vector3(gx, EAVE - 0.05, cz), _mat("frame"))
	# Icicles along the eaves.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var ice := _emissive("icicle", Color(0.75, 0.85, 0.95), 0.0)
	(ice as StandardMaterial3D).roughness = 0.1
	(ice as StandardMaterial3D).emission_enabled = false
	for gx: float in [x0 - 0.5, x1 + 0.5]:
		var z: float = z0
		while z < z1:
			z += rng.randf_range(0.3, 1.4)
			var length: float = rng.randf_range(0.15, 0.9)
			_cylinder(0.035, length, Vector3(gx, EAVE - 0.12 - length * 0.5, z), ice, Vector3.UP, false, 0.002)
	# A ventilator on the ridge and the stove chimney of the hangar heater.
	for vz: float in [-4.0, 10.0]:
		_cylinder(0.35, 0.9, Vector3(RIDGE_X, RIDGE + 0.7, vz), _mat("frame"))
		_cylinder(0.5, 0.15, Vector3(RIDGE_X, RIDGE + 1.2, vz), _mat("frame"))


## Side wall at x between z0 and z1: inner and outer sheeting, collision.
func _wall_x(x: float, z0: float, z1: float, out_x: float) -> void:
	var t: float = WALL_T
	_span(Vector3(x - t * 0.5, 0.0, z0), Vector3(x + t * 0.5, EAVE, z1), _mat("sheet_in"), true)
	var sx: float = out_x + (0.01 if out_x > x else -0.01)
	_span(Vector3(sx - 0.01, 0.0, z0), Vector3(sx + 0.01, EAVE, z1), _mat("sheet_out"))
	# Concrete plinth outside, 60 cm.
	_span(Vector3(sx - 0.12 * signf(x), 0.0, z0), Vector3(sx, 0.6, z1), _mat("concrete_out"))


## Triangular gable between the eaves and the ridge, as stacked strips.
func _gable(z: float, material: Material) -> void:
	var steps: int = 10
	for i: int in steps:
		var y0: float = EAVE + (RIDGE - EAVE) * float(i) / steps
		var y1: float = EAVE + (RIDGE - EAVE) * float(i + 1) / steps
		var k: float = float(i + 1) / steps
		var xa: float = lerpf(HANGAR_X.x, RIDGE_X, k)
		var xb: float = lerpf(HANGAR_X.y, RIDGE_X, k)
		_span(Vector3(xa, y0, z - WALL_T * 0.5), Vector3(xb, y1, z + WALL_T * 0.5), material)


func _build_hangar_frame() -> void:
	var m: Material = _mat("frame")
	var z: float = HANGAR_Z.x
	var lines: Array[float] = []
	while z <= HANGAR_Z.y + 0.01:
		lines.append(z)
		z += COLUMN_STEP
	if lines[-1] < HANGAR_Z.y - 0.5:
		lines.append(HANGAR_Z.y)
	for lz: float in lines:
		var cz: float = clampf(lz, HANGAR_Z.x + 0.25, HANGAR_Z.y - 0.25)
		_column(HANGAR_X.x + 0.25, cz, EAVE, false)
		_column(HANGAR_X.y - 0.25, cz, EAVE, false)
		if lz > HANGAR_Z.x + 0.1 and lz < HANGAR_Z.y - 0.1:
			_column(RIDGE_X, cz, EAVE - 0.4, true)
		# Truss: top chords, bottom chord, verticals and diagonals.
		var a := Vector3(HANGAR_X.x, EAVE, cz)
		var r := Vector3(RIDGE_X, RIDGE, cz)
		var b := Vector3(HANGAR_X.y, EAVE, cz)
		_beam(a, r, 0.18, 0.3, m)
		_beam(r, b, 0.18, 0.3, m)
		_beam(Vector3(HANGAR_X.x, EAVE - 0.4, cz), Vector3(HANGAR_X.y, EAVE - 0.4, cz), 0.16, 0.22, m)
		var panels: int = 8
		for i: int in range(1, panels):
			var x: float = lerpf(HANGAR_X.x, HANGAR_X.y, float(i) / panels)
			var top_y: float = EAVE + (RIDGE - EAVE) * (1.0 - absf(x - RIDGE_X) / ((HANGAR_X.y - HANGAR_X.x) * 0.5))
			_beam(Vector3(x, EAVE - 0.4, cz), Vector3(x, top_y, cz), 0.08, 0.1, m)
			var xn: float = lerpf(HANGAR_X.x, HANGAR_X.y, float(i + (1 if x < RIDGE_X else -1)) / panels)
			var top_n: float = EAVE + (RIDGE - EAVE) * (1.0 - absf(xn - RIDGE_X) / ((HANGAR_X.y - HANGAR_X.x) * 0.5))
			_beam(Vector3(x, EAVE - 0.4, cz), Vector3(xn, top_n, cz), 0.07, 0.07, m)
	# Purlins along the roof and girts along the walls.
	for k: float in [0.15, 0.4, 0.65, 0.9]:
		var xl: float = lerpf(HANGAR_X.x, RIDGE_X, k)
		var xr: float = lerpf(HANGAR_X.y, RIDGE_X, k)
		var y: float = lerpf(EAVE, RIDGE, k) - 0.15
		_beam(Vector3(xl, y, HANGAR_Z.x), Vector3(xl, y, HANGAR_Z.y), 0.12, 0.18, m)
		_beam(Vector3(xr, y, HANGAR_Z.x), Vector3(xr, y, HANGAR_Z.y), 0.12, 0.18, m)
	for gy: float in [3.0, 6.0]:
		_beam(Vector3(HANGAR_X.x + 0.15, gy, HANGAR_Z.x), Vector3(HANGAR_X.x + 0.15, gy, HANGAR_Z.y), 0.1, 0.16, m)
		_beam(Vector3(HANGAR_X.y - 0.15, gy, HANGAR_Z.x), Vector3(HANGAR_X.y - 0.15, gy, HANGAR_Z.y), 0.1, 0.16, m)
	# Crane rail over bay 1 with a trolley and a chain hoist.
	_beam(Vector3(0.0, 8.3, HANGAR_Z.x + 0.5), Vector3(0.0, 8.3, HANGAR_Z.y - 0.5), 0.25, 0.4, _mat("yellow"))
	_box(Vector3(0.6, 0.35, 0.8), Vector3(0.0, 7.95, 13.0), _mat("yellow"))
	_cylinder(0.02, 3.2, Vector3(0.12, 6.2, 13.0), _mat("steel"))
	_cylinder(0.02, 3.6, Vector3(-0.12, 6.0, 13.0), _mat("steel"))
	_box(Vector3(0.25, 0.3, 0.2), Vector3(0.0, 4.4, 13.0), _mat("yellow"))
	_cylinder(0.05, 0.25, Vector3(0.0, 4.1, 13.0), _mat("steel"), Vector3.BACK)


func _build_hangar_floor() -> void:
	var c: Material = _mat("concrete")
	var top: float = 0.02
	var bottom: float = -0.4
	var x0: float = HANGAR_X.x
	var x1: float = HANGAR_X.y
	var z0: float = HANGAR_Z.x
	var z1: float = HANGAR_Z.y
	var px0: float = PIT.position.x
	var px1: float = PIT.end.x
	var pz0: float = PIT.position.y
	var pz1: float = PIT.end.y
	# Slab around the pit.
	_span(Vector3(x0, bottom, z0), Vector3(px0, top, z1), c, true)
	_span(Vector3(px1, bottom, z0), Vector3(x1, top, z1), c, true)
	_span(Vector3(px0, bottom, z0), Vector3(px1, top, pz0), c, true)
	_span(Vector3(px0, bottom, pz1), Vector3(px1, top, z1), c, true)
	# The pit: walls, floor, steps, edge stripes.
	var d: float = -PIT_DEPTH
	_span(Vector3(px0, d - 0.2, pz0), Vector3(px1, d, pz1), c, true)
	_span(Vector3(px0 - 0.15, d, pz0), Vector3(px0, top, pz1), c, true)
	_span(Vector3(px1, d, pz0), Vector3(px1 + 0.15, top, pz1), c, true)
	for i: int in 5:
		var y: float = d + (i + 1) * PIT_DEPTH / 6.0
		_span(Vector3(px0, d, pz1 - 0.3 * (i + 1)), Vector3(px1, y, pz1 - 0.3 * i), c, true)
	for i: int in 24:
		var zz: float = pz0 + (pz1 - pz0) * (i + 0.5) / 24.0
		var m: Material = _mat("yellow") if i % 2 == 0 else _mat("black")
		_box(Vector3(0.12, 0.012, (pz1 - pz0) / 24.0), Vector3(px0 - 0.08, top + 0.006, zz), m)
		_box(Vector3(0.12, 0.012, (pz1 - pz0) / 24.0), Vector3(px1 + 0.08, top + 0.006, zz), m)
	_omni(Vector3(0.0, d + 0.4, 0.0), Color(1.0, 0.85, 0.6), 0.6, 6.0)
	# Bay markings: painted lines and numbers.
	for bay_x: float in [0.0, 12.0]:
		for side: float in [-1.0, 1.0]:
			_box(Vector3(0.12, 0.01, z1 - z0 - 2.0), Vector3(bay_x + side * 3.6, top + 0.005, (z0 + z1) * 0.5), _mat("yellow"))
	_stencil("1", Vector3(-2.6, top + 0.01, z0 + 3.0), 180.0, 900, Color(0.78, 0.6, 0.1), -90.0)
	_stencil("2", Vector3(12.0, top + 0.01, z0 + 3.0), 180.0, 900, Color(0.78, 0.6, 0.1), -90.0)
	# Bay 2 is empty: an oil stain, wheel chocks, a chain left on the floor.
	_stain(Vector3(12.0, top, 4.0), Vector2(3.0, 2.2), 0.75)
	_stain(Vector3(11.0, top, 7.5), Vector2(1.6, 1.2), 0.6)
	_stain(Vector3(0.0, top, -6.0), Vector2(2.4, 4.0), 0.5)
	_stain(Vector3(1.8, top, 9.0), Vector2(1.4, 2.0), 0.45)
	# Track marks from the gate: the Mammoth has come and gone many times.
	for side: float in [-1.0, 1.0]:
		_stain(Vector3(side * 2.2, top, z0 + 5.0), Vector2(1.0, 9.0), 0.35)
	for cz: float in [-4.0, 9.0]:
		_box(Vector3(0.4, 0.25, 0.35), Vector3(9.6, top + 0.12, cz), _mat("yellow"), true, Vector3(0, 0, 0))
	for i: int in 14:
		_cylinder(0.04, 0.12, Vector3(13.0 + i * 0.09, top + 0.04, 1.0 + sin(i * 0.7) * 0.3), _mat("steel"), Vector3.RIGHT)
	# A threshold outside the gate, so the floor and the pad meet cleanly.
	_span(Vector3(-GATE_HALF_WIDTH - 1.0, -0.4, z0 - 4.0), Vector3(GATE_HALF_WIDTH + 1.0, top, z0), _mat("concrete_out"), true)


func _build_gates() -> void:
	var z: float = HANGAR_Z.x - WALL_T - 0.25
	var m: Material = _mat("sheet_out")
	var f: Material = _mat("frame")
	# Rail over the gate, longer than both leaves.
	_beam(Vector3(-13.0, GATE_HEIGHT + 0.3, z), Vector3(13.0, GATE_HEIGHT + 0.3, z), 0.18, 0.22, f)
	# Bay 1 leaves, slid open to both sides.
	for side: float in [-1.0, 1.0]:
		var cx: float = side * (GATE_HALF_WIDTH + GATE_HALF_WIDTH * 0.5 + 0.1)
		_box(Vector3(GATE_HALF_WIDTH + 0.1, GATE_HEIGHT, 0.12), Vector3(cx, GATE_HEIGHT * 0.5, z), m, true)
		for k: int in 4:
			_box(Vector3(GATE_HALF_WIDTH + 0.15, 0.12, 0.08), Vector3(cx, 0.4 + k * 2.4, z - 0.1), f)
		_beam(Vector3(cx - GATE_HALF_WIDTH * 0.5, 0.4, z - 0.1), Vector3(cx + GATE_HALF_WIDTH * 0.5, GATE_HEIGHT - 0.4, z - 0.1), 0.1, 0.06, f)
		for wx: float in [-1.2, 1.2]:
			_cylinder(0.12, 0.08, Vector3(cx + wx, GATE_HEIGHT + 0.15, z + 0.05), f, Vector3.BACK)
	# Bay 2: the gate stays shut, rusted, snow up to the handles.
	_box(Vector3(8.0, GATE_HEIGHT, 0.12), Vector3(12.0, GATE_HEIGHT * 0.5, z + 0.12), m, true)
	_box(Vector3(0.08, GATE_HEIGHT, 0.14), Vector3(12.0, GATE_HEIGHT * 0.5, z), f)
	# Gate jambs: posts with yellow-black hazard stripes.
	for side: float in [-1.0, 1.0]:
		var jx: float = side * (GATE_HALF_WIDTH + 0.15)
		_box(Vector3(0.3, GATE_HEIGHT, 0.4), Vector3(jx, GATE_HEIGHT * 0.5, HANGAR_Z.x - 0.1), f, true)
		for k: int in 8:
			var mm: Material = _mat("yellow") if k % 2 == 0 else _mat("black")
			_box(Vector3(0.32, 0.25, 0.42), Vector3(jx, 0.125 + k * 0.25, HANGAR_Z.x - 0.1), mm)
	# Rubber strip curtain remains above the opening.
	for i: int in 16:
		var sx: float = -GATE_HALF_WIDTH + 0.25 + i * 0.5
		_box(Vector3(0.45, 0.9, 0.02), Vector3(sx, GATE_HEIGHT - 0.45, HANGAR_Z.x + 0.05), _mat("rubber"))


func _build_hangar_fittings() -> void:
	var x0: float = HANGAR_X.x
	var x1: float = HANGAR_X.y
	var z1: float = HANGAR_Z.y
	# Heating pipes along the west wall, on brackets, with a radiator bank.
	for py: float in [0.5, 0.75]:
		_beam(Vector3(x0 + 0.35, py, HANGAR_Z.x + 1.0), Vector3(x0 + 0.35, py, z1 - 1.0), 0.11, 0.11, _mat("iron"))
	for bz: float in range(-12, 19, 3):
		_box(Vector3(0.3, 0.4, 0.04), Vector3(x0 + 0.25, 0.62, bz), _mat("frame"))
	for i: int in 14:
		_box(Vector3(0.08, 0.7, 0.4), Vector3(x0 + 0.3, 1.25, 2.0 + i * 0.12), _mat("iron"))
	# Cable tray and conduits on the east wall, electrical cabinets.
	_beam(Vector3(x1 - 0.3, 4.5, HANGAR_Z.x + 0.5), Vector3(x1 - 0.3, 4.5, z1 - 0.5), 0.3, 0.06, _mat("steel"))
	for k: int in 3:
		_beam(Vector3(x1 - 0.32 + k * 0.05, 4.55, HANGAR_Z.x + 0.5), Vector3(x1 - 0.32 + k * 0.05, 4.55, z1 - 0.5), 0.03, 0.03, _mat("rubber"))
	for i: int in 3:
		var cz: float = 12.0 + i * 1.1
		_box(Vector3(0.35, 1.6, 0.9), Vector3(x1 - 0.3, 1.6, cz), _mat("green_paint"), true)
		_box(Vector3(0.02, 0.25, 0.2), Vector3(x1 - 0.48, 1.9, cz), _mat("yellow"))
		_beam(Vector3(x1 - 0.3, 2.4, cz), Vector3(x1 - 0.3, 4.5, cz), 0.05, 0.05, _mat("steel"))
	_box(Vector3(0.05, 0.05, 0.05), Vector3(x1 - 0.5, 2.1, 12.0), _emissive("panel_led", Color(0.2, 1.0, 0.3), 4.0))
	# Workbench with a vise, a tool wall behind it (bay 2, back wall).
	var bz: float = z1 - 0.6
	_span(Vector3(8.0, 0.95, bz - 0.45), Vector3(14.0, 1.0, bz + 0.45), _mat("wood"), true)
	for lx: float in [8.2, 13.8]:
		for lz: float in [bz - 0.35, bz + 0.35]:
			_box(Vector3(0.08, 0.95, 0.08), Vector3(lx, 0.475, lz), _mat("frame"))
	_span(Vector3(8.0, 0.3, bz - 0.45), Vector3(14.0, 0.34, bz + 0.45), _mat("wood"))
	_box(Vector3(0.25, 0.2, 0.2), Vector3(9.0, 1.12, bz - 0.3), _mat("drum_blue"))
	_box(Vector3(0.3, 0.05, 0.08), Vector3(9.0, 1.25, bz - 0.42), _mat("steel"))
	_span(Vector3(8.0, 1.3, z1 - 0.05), Vector3(14.0, 3.0, z1), _mat("wood_z"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i: int in 26:
		var tx: float = 8.3 + (i % 13) * 0.44
		var ty: float = 1.6 + (i / 13) * 0.8
		var tl: float = rng.randf_range(0.2, 0.55)
		_box(Vector3(0.04, tl, 0.03), Vector3(tx, ty + tl * 0.5 - 0.1, z1 - 0.08), _mat("steel"), false, Vector3(0, 0, rng.randf_range(-12, 12)))
	# A red tool chest and a welding cart.
	_span(Vector3(14.5, 0.0, z1 - 0.8), Vector3(15.6, 1.1, z1 - 0.1), _mat("red"), true)
	for k: int in 5:
		_box(Vector3(1.0, 0.02, 0.02), Vector3(15.05, 0.2 + k * 0.2, z1 - 0.81), _mat("steel"))
	_box(Vector3(0.6, 0.8, 0.5), Vector3(16.6, 0.5, z1 - 1.2), _mat("frame"), true)
	_cylinder(0.12, 1.3, Vector3(16.45, 1.55, z1 - 1.2), _mat("drum_blue"))
	_cylinder(0.12, 1.3, Vector3(16.75, 1.55, z1 - 1.2), _mat("red"))
	# Oil drums in groups, some lying.
	for p: Vector3 in [Vector3(-5.6, 0.45, 17.6), Vector3(-4.9, 0.45, 17.8), Vector3(-5.3, 0.45, 18.6), Vector3(17.6, 0.45, -12.6), Vector3(16.9, 0.45, -12.8)]:
		_cylinder(0.3, 0.88, p, _mat("drum_blue" if int(p.x) % 2 == 0 else "drum_red"), Vector3.UP, true)
	_cylinder(0.3, 0.88, Vector3(-4.2, 0.3, 18.6), _mat("drum_red"), Vector3.RIGHT, true)
	# Spare track links stacked on a pallet.
	_span(Vector3(-6.4, 0.0, 9.0), Vector3(-4.6, 0.14, 11.0), _mat("wood"), true)
	for i: int in 6:
		for j: int in 3:
			_box(Vector3(1.6, 0.09, 0.28), Vector3(-5.5, 0.19 + j * 0.1, 9.2 + i * 0.3), _mat("iron"), j == 2)
	# Shelving with boxes and canisters along the back wall, bay 1.
	for level: int in 4:
		_span(Vector3(-6.5, 0.3 + level * 0.7, z1 - 0.7), Vector3(-1.5, 0.34 + level * 0.7, z1 - 0.1), _mat("frame"), level == 0)
		for i: int in 6:
			if rng.randf() < 0.75:
				var s := Vector3(rng.randf_range(0.35, 0.7), rng.randf_range(0.2, 0.45), rng.randf_range(0.3, 0.5))
				_box(s, Vector3(-6.1 + i * 0.8, 0.34 + level * 0.7 + s.y * 0.5, z1 - 0.4), _mat("fabric" if rng.randf() < 0.5 else "drum_blue"))
	for ux: float in [-6.5, -4.0, -1.5]:
		_span(Vector3(ux - 0.03, 0.0, z1 - 0.72), Vector3(ux + 0.03, 2.8, z1 - 0.66), _mat("frame"))
	# Fire extinguishers on the columns.
	for p: Vector3 in [Vector3(-6.55, 1.1, -7.6), Vector3(18.55, 1.1, -1.6), Vector3(-6.55, 1.1, 10.4)]:
		_cylinder(0.09, 0.55, p, _mat("red"))
		_cylinder(0.03, 0.08, p + Vector3(0, 0.3, 0), _mat("black"))
	# A compressor, its hose coiled on the floor.
	_span(Vector3(15.0, 0.0, -6.0), Vector3(16.4, 0.9, -5.2), _mat("drum_blue"), true)
	_cylinder(0.3, 1.2, Vector3(15.7, 0.55, -5.6), _mat("drum_blue"), Vector3.RIGHT)
	for i: int in 3:
		var hose := _cylinder(0.5 - i * 0.04, 0.05, Vector3(14.2, 0.03 + i * 0.05, -4.7), _mat("rubber"))
		hose.scale = Vector3(1.0, 1.0, 1.0)


func _build_hangar_lights() -> void:
	# Sodium lamps under the trusses. Few shadow casters: they are expensive.
	var shade: Material = _mat("frame")
	var bulb: Material = _emissive("sodium_bulb", SODIUM, 12.0)
	var spots: Array[Vector3] = [Vector3(0, 7.6, -8), Vector3(0, 7.6, 4), Vector3(0, 7.6, 16), Vector3(12, 7.6, -8), Vector3(12, 7.6, 4), Vector3(12, 7.6, 16)]
	for i: int in spots.size():
		var p: Vector3 = spots[i]
		_cylinder(0.45, 0.35, p + Vector3(0, 0.2, 0), shade, Vector3.UP, false, 0.12)
		_sphere(0.14, p, bulb)
		_beam(p + Vector3(0, 0.35, 0), Vector3(p.x, EAVE - 0.4, p.z), 0.02, 0.02, _mat("steel"))
		var l := _omni(p - Vector3(0, 0.3, 0), SODIUM, 4.0, 15.0, i == 1 or i == 4)
		l.light_size = 0.15
	# Haze in the hangar: the lamps draw cones through exhaust and steam.
	var fog := FogVolume.new()
	fog.size = Vector3(HANGAR_X.y - HANGAR_X.x, EAVE + 1.0, HANGAR_Z.y - HANGAR_Z.x)
	fog.position = Vector3((HANGAR_X.x + HANGAR_X.y) * 0.5, EAVE * 0.5, (HANGAR_Z.x + HANGAR_Z.y) * 0.5)
	var fm := FogMaterial.new()
	fm.density = 0.025
	fm.albedo = Color(0.95, 0.85, 0.75)
	fm.height_falloff = 0.08
	fog.material = fm
	add_child(fog)
	# Steam from a leaking valve on the heating pipe.
	var steam := GPUParticles3D.new()
	steam.amount = 40
	steam.lifetime = 3.0
	steam.position = Vector3(HANGAR_X.x + 0.5, 0.8, 6.5)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.4, 1.0, 0.0)
	pm.spread = 15.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.6
	pm.gravity = Vector3(0, 0.15, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.8
	steam.process_material = pm
	var puff := QuadMesh.new()
	puff.size = Vector2(0.5, 0.5)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.albedo_color = Color(0.9, 0.9, 0.9, 0.12)
	puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	puff.material = puff_mat
	steam.draw_pass_1 = puff
	add_child(steam)


## The sky's cold ambient would light the rooms as if they had no roof:
## reflection probes swap it for a dim warm bounce inside each room.
func _build_interior_ambient() -> void:
	var hangar_size := Vector3(HANGAR_X.y - HANGAR_X.x, RIDGE, HANGAR_Z.y - HANGAR_Z.x)
	var hangar_center := Vector3((HANGAR_X.x + HANGAR_X.y) * 0.5, RIDGE * 0.5, (HANGAR_Z.x + HANGAR_Z.y) * 0.5)
	_ambient_probe(hangar_center, hangar_size, Color(0.42, 0.33, 0.24), 0.35)
	_ambient_probe(Vector3(TAMBOUR.get_center().x, ROOM_HEIGHT * 0.5, TAMBOUR.get_center().y), Vector3(TAMBOUR.size.x, ROOM_HEIGHT, TAMBOUR.size.y), Color(0.3, 0.27, 0.24), 0.25)
	_ambient_probe(Vector3(ROOM.get_center().x, ROOM_HEIGHT * 0.5, ROOM.get_center().y), Vector3(ROOM.size.x, ROOM_HEIGHT, ROOM.size.y), Color(0.5, 0.38, 0.27), 0.35)
	# Falling snow (Weather) stops at the roofs: flakes vanish in these boxes.
	_snow_shield(hangar_center, hangar_size + Vector3(0.6, 0.6, 0.0))
	_snow_shield(Vector3((TAMBOUR.position.x + ROOM.end.x) * 0.5, ROOM_HEIGHT * 0.5 + 0.2, ROOM.get_center().y), Vector3(ROOM.end.x - TAMBOUR.position.x + 0.6, ROOM_HEIGHT + 0.6, ROOM.size.y + 0.6))


func _snow_shield(center: Vector3, size: Vector3) -> void:
	var shield := GPUParticlesCollisionBox3D.new()
	shield.position = center
	shield.size = size
	add_child(shield)


func _ambient_probe(center: Vector3, size: Vector3, color: Color, energy: float) -> void:
	var probe := ReflectionProbe.new()
	probe.position = center
	probe.size = size
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = color
	probe.ambient_color_energy = energy
	probe.blend_distance = 0.5
	add_child(probe)


# --- Tambour and duty room ------------------------------------------------------

func _build_tambour() -> void:
	var r: Rect2 = TAMBOUR
	var h: float = ROOM_HEIGHT
	var c: Material = _mat("green_paint")
	_span(Vector3(r.position.x, -0.2, r.position.y), Vector3(r.end.x, 0.02, r.end.y), _mat("concrete"), true)
	_span(Vector3(r.position.x, h, r.position.y), Vector3(r.end.x, h + 0.2, r.end.y), _mat("sheet_in"), true)
	_span(Vector3(r.position.x, 0.0, r.position.y - 0.15), Vector3(r.end.x, h, r.position.y), c, true)
	_span(Vector3(r.position.x, 0.0, r.end.y), Vector3(r.end.x, h, r.end.y + 0.15), c, true)
	_span(Vector3(r.position.x - 0.2, h, r.position.y - 0.3), Vector3(r.end.x + 0.2, h + 0.3, r.end.y + 0.3), _mat("roof_out"))
	_span(Vector3(r.position.x, h + 0.3, r.position.y - 0.25), Vector3(r.end.x, h + 0.6, r.end.y + 0.25), _mat("snow"))
	# Inner door (to the room) half open; outer door to the hangar shut.
	var dz: float = r.position.y + 1.4
	_box(Vector3(0.06, 2.1, 1.2), Vector3(r.position.x + 0.12, 1.05, dz + 0.6), _mat("wood_z"), true)
	_box(Vector3(0.06, 2.1, 1.2), Vector3(r.end.x - 0.2 - 0.45, 1.05, dz + 0.1), _mat("wood_z"), true, Vector3(0, 60, 0))
	# Door springs and handles.
	_box(Vector3(0.05, 0.03, 0.15), Vector3(r.position.x + 0.2, 1.0, dz + 1.05), _mat("steel"))
	_beam(Vector3(r.position.x + 0.15, 2.0, dz + 0.2), Vector3(r.position.x + 0.15, 1.9, dz + 0.9), 0.02, 0.02, _mat("steel"))
	# The thermometer between the doors and the bare bulb.
	_cylinder(0.11, 0.03, Vector3(r.position.x + 1.5, 1.6, r.end.y - 0.02), _mat("paper"), Vector3.BACK)
	_box(Vector3(0.01, 0.09, 0.01), Vector3(r.position.x + 1.5, 1.6, r.end.y - 0.04), _mat("red"), false, Vector3(0, 0, 35))
	_sphere(0.06, Vector3(r.position.x + 1.5, h - 0.25, r.position.y + 2.0), _emissive("bare_bulb", Color(1.0, 0.8, 0.55), 8.0))
	_omni(Vector3(r.position.x + 1.5, h - 0.4, r.position.y + 2.0), Color(1.0, 0.8, 0.55), 1.2, 5.0)
	# Frost creeping in from the hangar side.
	_span(Vector3(r.position.x + 0.01, 0.0, r.position.y), Vector3(r.position.x + 0.03, 0.4, r.end.y), _mat("snow"))


func _build_room() -> void:
	var r: Rect2 = ROOM
	var h: float = ROOM_HEIGHT
	var x0: float = r.position.x
	var x1: float = r.end.x
	var z0: float = r.position.y
	var z1: float = r.end.y
	# Floor boards, ceiling, walls: green below, cream above (as in every
	# northern service room), corrugated sheeting outside.
	_span(Vector3(x0, -0.2, z0), Vector3(x1, 0.04, z1), _mat("wood"), true)
	for i: int in int((z1 - z0) / 0.18):
		_box(Vector3(x1 - x0, 0.004, 0.005), Vector3((x0 + x1) * 0.5, 0.042, z0 + i * 0.18), _mat("rubber"))
	_span(Vector3(x0, h, z0), Vector3(x1, h + 0.15, z1), _mat("cream"), true)
	var window_x0: float = x0 + 2.2
	var window_x1: float = x0 + 3.6
	# Front wall (z0) with the window to the yard.
	for seg: Array in [[x0, window_x0, 0.0, h], [window_x1, x1, 0.0, h], [window_x0, window_x1, 0.0, 1.0], [window_x0, window_x1, 2.1, h]]:
		_room_wall(Vector3(seg[0], seg[2], z0 - 0.2), Vector3(seg[1], seg[3], z0))
	# Back wall, east wall, west wall (shared with the tambour: door gap).
	_room_wall(Vector3(x0, 0.0, z1), Vector3(x1, h, z1 + 0.2))
	_room_wall(Vector3(x1, 0.0, z0 - 0.2), Vector3(x1 + 0.2, h, z1 + 0.2))
	var dz0: float = TAMBOUR.position.y + 1.4
	_room_wall(Vector3(x0 - 0.2, 0.0, z0 - 0.2), Vector3(x0, h, dz0))
	_room_wall(Vector3(x0 - 0.2, 0.0, dz0 + 1.2), Vector3(x0, h, z1 + 0.2))
	_span(Vector3(x0 - 0.2, 2.1, dz0), Vector3(x0, h, dz0 + 1.2), _mat("cream"), true)
	# Outside skin and roof with snow.
	_span(Vector3(x0 - 0.22, 0.0, z0 - 0.24), Vector3(x1 + 0.24, h + 0.2, z0 - 0.22), _mat("sheet_out"))
	_span(Vector3(x1 + 0.22, 0.0, z0 - 0.22), Vector3(x1 + 0.24, h + 0.2, z1 + 0.22), _mat("sheet_out"))
	_span(Vector3(x0 - 0.22, 0.0, z1 + 0.22), Vector3(x1 + 0.24, h + 0.2, z1 + 0.24), _mat("sheet_out"))
	_span(Vector3(x0 - 0.4, h + 0.15, z0 - 0.5), Vector3(x1 + 0.5, h + 0.3, z1 + 0.5), _mat("roof_out"))
	_span(Vector3(x0 - 0.3, h + 0.3, z0 - 0.4), Vector3(x1 + 0.4, h + 0.75, z1 + 0.4), _mat("snow"))
	# Window: frame, cross bars, frosted glass glowing faintly with the yard lamp.
	var wz: float = z0 - 0.1
	var frost := StandardMaterial3D.new()
	frost.albedo_color = Color(0.75, 0.85, 0.95, 0.55)
	frost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	frost.roughness = 0.2
	frost.emission_enabled = true
	frost.emission = Color(0.35, 0.45, 0.6)
	frost.emission_energy_multiplier = 0.4
	_box(Vector3(window_x1 - window_x0, 1.1, 0.02), Vector3((window_x0 + window_x1) * 0.5, 1.55, wz), frost)
	_box(Vector3(window_x1 - window_x0, 0.05, 0.12), Vector3((window_x0 + window_x1) * 0.5, 1.55, wz), _mat("wood"))
	_box(Vector3(0.05, 1.1, 0.12), Vector3((window_x0 + window_x1) * 0.5, 1.55, wz), _mat("wood"))
	_box(Vector3(window_x1 - window_x0 + 0.2, 0.06, 0.3), Vector3((window_x0 + window_x1) * 0.5, 0.97, z0 + 0.05), _mat("wood"))
	# The stove (burzhuika) in the back corner with its pipe through the roof.
	var sx: float = x1 - 0.7
	var sz: float = z1 - 0.7
	_span(Vector3(sx - 0.55, 0.04, sz - 0.55), Vector3(sx + 0.55, 0.08, sz + 0.55), _mat("steel"), true)
	_span(Vector3(sx - 0.35, 0.08, sz - 0.3), Vector3(sx + 0.35, 0.78, sz + 0.3), _mat("iron"), true)
	_box(Vector3(0.36, 0.22, 0.02), Vector3(sx, 0.4, sz - 0.31), _mat("iron"))
	_box(Vector3(0.3, 0.04, 0.01), Vector3(sx, 0.36, sz - 0.325), _emissive("fire", Color(1.0, 0.42, 0.1), 18.0))
	_box(Vector3(0.3, 0.02, 0.01), Vector3(sx, 0.44, sz - 0.325), _emissive("fire", Color(1.0, 0.42, 0.1), 18.0))
	_cylinder(0.075, h - 0.78 + 0.8, Vector3(sx, 0.78 + (h - 0.78 + 0.8) * 0.5, sz + 0.1), _mat("iron"))
	_cylinder(0.11, 0.4, Vector3(sx, h + 0.9, sz + 0.1), _mat("iron"))
	_cylinder(0.12, 0.2, Vector3(sx - 0.12, 0.88, sz - 0.05), _mat("steel"))
	_cylinder(0.02, 0.12, Vector3(sx - 0.25, 0.92, sz - 0.05), _mat("steel"), Vector3.RIGHT)
	_stove_light = _omni(Vector3(sx, 0.45, sz - 0.6), Color(1.0, 0.5, 0.2), 2.2, 6.0, true)
	# Drying line with mittens and felt boots by the stove.
	_beam(Vector3(sx - 1.6, 2.1, sz - 0.9), Vector3(x1 - 0.05, 2.1, sz - 0.9), 0.01, 0.01, _mat("fabric"))
	for i: int in 4:
		_box(Vector3(0.12, 0.25, 0.04), Vector3(sx - 1.4 + i * 0.35, 1.92, sz - 0.9), _mat("mitten" if i % 2 == 0 else "fabric"))
	for i: int in 2:
		_box(Vector3(0.12, 0.42, 0.3), Vector3(sx - 1.0 + i * 0.18, 0.25, sz - 0.1), _mat("fabric"))
	# Firewood stack.
	for i: int in 9:
		_cylinder(0.06, 0.45, Vector3(sx - 0.8 + (i % 3) * 0.13, 0.11 + (i / 3) * 0.11, sz + 0.25), _mat("wood"), Vector3.RIGHT)
	# The table with the map of this region, the radio and the desk lamp.
	var tx: float = x0 + 3.0
	var tz: float = (z0 + z1) * 0.5
	_span(Vector3(tx - 1.0, 0.76, tz - 0.6), Vector3(tx + 1.0, 0.8, tz + 0.6), _mat("wood"), true)
	for lx: float in [tx - 0.9, tx + 0.9]:
		for lz: float in [tz - 0.5, tz + 0.5]:
			_box(Vector3(0.06, 0.76, 0.06), Vector3(lx, 0.38, lz), _mat("wood"))
	var map_mesh := _box(Vector3(1.1, 0.004, 0.75), Vector3(tx - 0.25, 0.803, tz), _map_material())
	map_mesh.name = "RegionMap"
	_box(Vector3(0.35, 0.003, 0.25), Vector3(tx + 0.55, 0.803, tz - 0.25), _mat("paper"), false, Vector3(0, 12, 0))
	_cylinder(0.04, 0.09, Vector3(tx + 0.6, 0.85, tz + 0.3), _mat("cream"))
	# Radio set.
	_span(Vector3(tx + 0.45, 0.8, tz + 0.05), Vector3(tx + 0.95, 1.05, tz + 0.45), _mat("green_paint"))
	_box(Vector3(0.12, 0.05, 0.01), Vector3(tx + 0.6, 0.98, tz + 0.04), _emissive("radio_dial", Color(1.0, 0.7, 0.3), 3.0))
	for k: int in 3:
		_cylinder(0.02, 0.02, Vector3(tx + 0.8 + (k - 1) * 0.06, 0.9, tz + 0.04), _mat("black"), Vector3.BACK)
	_cylinder(0.006, 0.8, Vector3(tx + 0.9, 1.45, tz + 0.4), _mat("steel"))
	_box(Vector3(0.1, 0.16, 0.06), Vector3(tx + 0.35, 0.88, tz + 0.35), _mat("black"))
	# Desk lamp.
	_cylinder(0.07, 0.02, Vector3(tx - 0.85, 0.81, tz + 0.45), _mat("black"))
	_beam(Vector3(tx - 0.85, 0.82, tz + 0.45), Vector3(tx - 0.7, 1.2, tz + 0.35), 0.015, 0.015, _mat("black"))
	_cylinder(0.08, 0.12, Vector3(tx - 0.62, 1.15, tz + 0.3), _mat("green_paint"), Vector3.UP, false, 0.03)
	var desk := SpotLight3D.new()
	desk.position = Vector3(tx - 0.62, 1.12, tz + 0.3)
	desk.rotation_degrees = Vector3(-80, 20, 0)
	desk.light_color = WARM
	desk.light_energy = 2.5
	desk.spot_range = 3.0
	desk.spot_angle = 40.0
	add_child(desk)
	# Chairs.
	for p: Vector3 in [Vector3(tx - 0.4, 0.0, tz - 0.9), Vector3(tx + 0.5, 0.0, tz + 0.95), Vector3(tx - 1.3, 0.0, tz + 0.2)]:
		_span(p + Vector3(-0.22, 0.44, -0.22), p + Vector3(0.22, 0.48, 0.22), _mat("wood"))
		for lx: float in [-0.18, 0.18]:
			for lz: float in [-0.18, 0.18]:
				_box(Vector3(0.04, 0.44, 0.04), p + Vector3(lx, 0.22, lz), _mat("wood"))
		_span(p + Vector3(-0.22, 0.48, 0.18), p + Vector3(0.22, 0.95, 0.22), _mat("wood"))
	# Bunk bed by the west wall, blankets.
	for level: float in [0.4, 1.5]:
		_span(Vector3(x0 + 0.05, level, z1 - 2.0), Vector3(x0 + 0.95, level + 0.08, z1 - 0.05), _mat("frame"), level < 1.0)
		_span(Vector3(x0 + 0.08, level + 0.08, z1 - 1.95), Vector3(x0 + 0.92, level + 0.22, z1 - 0.1), _mat("fabric"))
		_span(Vector3(x0 + 0.15, level + 0.22, z1 - 0.5), Vector3(x0 + 0.85, level + 0.32, z1 - 0.15), _mat("cream"))
	for p: float in [z1 - 2.0, z1 - 0.05]:
		_span(Vector3(x0 + 0.05, 0.0, p - 0.04), Vector3(x0 + 0.1, 1.9, p), _mat("frame"))
		_span(Vector3(x0 + 0.9, 0.0, p - 0.04), Vector3(x0 + 0.95, 1.9, p), _mat("frame"))
	# Convoy board: half the crews crossed out. Calendar stopped at the Shift.
	_span(Vector3(x0 + 1.6, 1.3, z1 - 0.03), Vector3(x0 + 3.4, 2.4, z1), _mat("board"))
	var crews: Array[String] = ["КОНВОЙ 12 — Мороз", "КОНВОЙ 14 — Ткач", "КОНВОЙ 15 — Левченко", "КОНВОЙ 19 — Бондар", "КОНВОЙ 21 — ?"]
	for i: int in crews.size():
		_stencil(crews[i], Vector3(x0 + 2.5, 2.25 - i * 0.18, z1 - 0.035), 180.0, 22, Color(0.9, 0.9, 0.85))
		if i == 0 or i == 2 or i == 3:
			_box(Vector3(1.2, 0.012, 0.005), Vector3(x0 + 2.5, 2.25 - i * 0.18, z1 - 0.04), _emissive("chalk", Color(0.9, 0.9, 0.85), 0.0))
	_stencil("ДЕПО-7 · ВИЇЗДИ", Vector3(x0 + 2.5, 2.48, z1 - 0.035), 180.0, 26, Color(0.85, 0.8, 0.6))
	_span(Vector3(x0 + 3.8, 1.4, z1 - 0.02), Vector3(x0 + 4.3, 2.0, z1), _mat("paper"))
	_stencil("ЛИСТОПАД\n17", Vector3(x0 + 4.05, 1.75, z1 - 0.025), 180.0, 30, Color(0.4, 0.1, 0.08))
	# Clock (stopped), shelf with jars.
	_cylinder(0.16, 0.04, Vector3(x1 - 0.02, 2.3, z0 + 1.2), _mat("cream"), Vector3.RIGHT)
	_span(Vector3(x1 - 0.3, 1.6, z0 + 2.2), Vector3(x1, 1.63, z0 + 3.4), _mat("wood"))
	for i: int in 5:
		_cylinder(0.05, 0.14, Vector3(x1 - 0.15, 1.7, z0 + 2.35 + i * 0.24), _mat("cream" if i % 2 == 0 else "drum_red"))
	# Ceiling lamp, 2700 K.
	# The shade throws no hard shadow on the ceiling (an open shade lets light up).
	_cylinder(0.25, 0.12, Vector3(tx, h - 0.35, tz), _mat("green_paint"), Vector3.UP, false, 0.08).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sphere(0.07, Vector3(tx, h - 0.42, tz), _emissive("warm_bulb", WARM, 10.0))
	_beam(Vector3(tx, h - 0.29, tz), Vector3(tx, h, tz), 0.01, 0.01, _mat("black"))
	_omni(Vector3(tx, h - 0.55, tz), WARM, 1.6, 8.0, true)
	# Frost-free sign over the door, the plaque of days without frostbite.
	_stencil("ЗАЧИНЯЙ — ТЕПЛО НЕ КУПИШ", Vector3(TAMBOUR.position.x + 1.5, 2.45, TAMBOUR.end.y - 0.02), 180.0, 30, Color(0.85, 0.82, 0.7))
	_span(Vector3(TAMBOUR.position.x + 0.6, 2.0, TAMBOUR.position.y + 0.01), Vector3(TAMBOUR.position.x + 2.4, 2.35, TAMBOUR.position.y + 0.03), _mat("paper"))
	_stencil("ДНІВ БЕЗ ОБМОРОЖЕНЬ: 0", Vector3(TAMBOUR.position.x + 1.5, 2.175, TAMBOUR.position.y + 0.035), 0.0, 28, Color(0.5, 0.08, 0.05))


func _room_wall(a: Vector3, b: Vector3) -> void:
	# Lower green panel up to 1.4 m, cream above.
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var split: float = clampf(1.4, lo.y, hi.y)
	if split > lo.y:
		_span(lo, Vector3(hi.x, split, hi.z), _mat("green_paint"), true)
	if hi.y > split:
		_span(Vector3(lo.x, split, lo.z), hi, _mat("cream"), true)


## Paper map of this region on the table: shaded relief, roads in pencil.
func _map_material() -> Material:
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	if _world == null or DisplayServer.get_name() == "headless":
		m.albedo_color = Color(0.83, 0.8, 0.7)
		return m
	var w: int = 160
	var d: int = 240
	var img := Image.create(w, d, false, Image.FORMAT_RGB8)
	var size_x: float = (_world.width - 1) * _world.cell
	var size_z: float = (_world.depth - 1) * _world.cell
	var mask: Image = _world.terrain.mask
	var paper := Color(0.86, 0.82, 0.7)
	for py: int in d:
		for px: int in w:
			# Map north = the exit (-Z) at the top of the sheet.
			var wx: float = _world.origin.x + (float(px) + 0.5) / w * size_x
			var wz: float = _world.origin.z + (1.0 - (float(py) + 0.5) / d) * size_z
			var h0: float = _world.height_at(Vector3(wx, 0, wz))
			var hx: float = _world.height_at(Vector3(wx + 40.0, 0, wz))
			var hz: float = _world.height_at(Vector3(wx, 0, wz - 40.0))
			var shade: float = clampf(0.75 + (h0 - hx) * 0.012 + (h0 - hz) * 0.008, 0.45, 1.05)
			var c: Color = paper * shade
			var mx: int = clampi(int((wx - _world.origin.x) / _world.cell), 0, mask.get_width() - 1)
			var mz: int = clampi(int((wz - _world.origin.z) / _world.cell), 0, mask.get_height() - 1)
			var mk: Color = mask.get_pixel(mx, mz)
			if mk.g > 0.5:
				c = c.lerp(Color(0.55, 0.65, 0.75), 0.5)
			if mk.r > 0.3:
				c = Color(0.25, 0.22, 0.2)
			img.set_pixel(px, py, c)
	img.generate_mipmaps()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_scale = Vector3(3.0, 2.0, 1.0)
	return m


# --- Yard, tower, snow ---------------------------------------------------------

func _build_yard() -> void:
	var p: Vector3 = TANK_POS
	# Fuel tank: horizontal cylinder on two saddles, ladder, tap and hose.
	_cylinder(1.35, 7.0, p + Vector3(0, 2.0, 0), _mat("tank"), Vector3.BACK, true)
	for cap: float in [-3.5, 3.5]:
		_cylinder(1.36, 0.08, p + Vector3(0, 2.0, cap), _mat("tank"), Vector3.BACK)
	for sz: float in [-2.2, 2.2]:
		_span(p + Vector3(-1.1, 0.0, sz - 0.25), p + Vector3(1.1, 1.0, sz + 0.25), _mat("concrete_out"), true)
	_cylinder(0.35, 0.3, p + Vector3(0, 3.45, 1.0), _mat("tank"))
	for i: int in 7:
		_box(Vector3(0.45, 0.04, 0.04), p + Vector3(-1.55, 0.4 + i * 0.4, -1.0), _mat("steel"))
	for lx: float in [-0.22, 0.22]:
		_box(Vector3(0.04, 3.2, 0.04), p + Vector3(-1.55 + lx, 1.6, -1.0), _mat("steel"))
	_beam(p + Vector3(-1.2, 1.0, -3.0), p + Vector3(-1.9, 1.0, -3.6), 0.08, 0.08, _mat("iron"))
	_box(Vector3(0.18, 0.18, 0.18), p + Vector3(-1.95, 1.0, -3.65), _mat("red"))
	_beam(p + Vector3(-1.95, 0.9, -3.65), p + Vector3(-1.95, 0.4, -3.65), 0.05, 0.05, _mat("rubber"))
	_stencil("ДП", p + Vector3(-1.37, 2.4, 0.5), -90.0, 160, Color(0.85, 0.82, 0.7))
	_stencil("ВОГНЕНЕБЕЗПЕЧНО", p + Vector3(-1.37, 1.8, 0.5), -90.0, 40, Color(0.7, 0.1, 0.06))
	# Drip tray under the tap.
	_span(p + Vector3(-2.4, 0.0, -4.1), p + Vector3(-1.5, 0.12, -3.2), _mat("iron"), true)
	# Yard lamp: a post with a sodium head over the tank path.
	var lp: Vector3 = YARD_LAMP_POS
	_cylinder(0.09, 6.5, lp + Vector3(0, 3.25, 0), _mat("frame"), Vector3.UP, true)
	_beam(lp + Vector3(0, 6.3, 0), lp + Vector3(1.2, 6.5, 0), 0.06, 0.06, _mat("frame"))
	_cylinder(0.3, 0.2, lp + Vector3(1.3, 6.4, 0), _mat("frame"), Vector3.UP, false, 0.1)
	_sphere(0.1, lp + Vector3(1.3, 6.28, 0), _emissive("sodium_bulb", SODIUM, 12.0))
	var yard := SpotLight3D.new()
	yard.position = lp + Vector3(1.3, 6.2, 0)
	yard.rotation_degrees = Vector3(-90, 0, 0)
	yard.light_color = SODIUM
	yard.light_energy = 6.0
	yard.spot_range = 22.0
	yard.spot_angle = 55.0
	yard.shadow_enabled = true
	yard.distance_fade_enabled = true
	yard.distance_fade_begin = LIGHT_FADE
	add_child(yard)
	# A door from the hangar to the yard, with a snow ramp.
	var dz: float = -10.0
	_box(Vector3(0.06, 2.1, 1.2), Vector3(HANGAR_X.y + WALL_T + 0.5, 1.05, dz - 0.45), _mat("wood_z"), true, Vector3(0, -70, 0))
	_sphere(1.4, Vector3(HANGAR_X.y + 1.6, -0.6, dz), _mat("snow"), Vector3(1.0, 0.5, 1.6))
	# Barrels half buried by the fence; a broken sledge.
	for q: Vector3 in [Vector3(33.5, 0.3, -4.5), Vector3(34.2, 0.3, -3.8), Vector3(33.4, 0.2, -3.6)]:
		_cylinder(0.3, 0.88, q, _mat("drum_red"), Vector3.UP, true)
		_sphere(0.55, q + Vector3(0.2, -0.1, 0.25), _mat("snow"), Vector3(1.2, 0.7, 1.0))
	for i: int in 9:
		_cylinder(0.05, 1.6, Vector3(35.5, 0.8, -15.0 + i * 2.0), _mat("wood"), Vector3.UP, true)
	_beam(Vector3(35.5, 1.3, -15.0), Vector3(35.5, 1.3, 1.0), 0.04, 0.08, _mat("wood"))
	_beam(Vector3(35.5, 0.5, -15.0), Vector3(35.5, 0.5, 1.0), 0.04, 0.08, _mat("wood"))


func _build_tower() -> void:
	var p: Vector3 = TOWER_POS
	var m: Material = _mat("frame")
	var base: float = 1.4
	var top: float = 0.45
	var legs: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for leg: Vector2 in legs:
		_beam(p + Vector3(leg.x * base, 0.0, leg.y * base), p + Vector3(leg.x * top, TOWER_HEIGHT, leg.y * top), 0.12, 0.12, m)
		_span(p + Vector3(leg.x * base - 0.4, -0.2, leg.y * base - 0.4), p + Vector3(leg.x * base + 0.4, 0.3, leg.y * base + 0.4), _mat("concrete_out"), true)
	var sections: int = 7
	for s: int in sections:
		var y0: float = TOWER_HEIGHT * s / sections
		var y1: float = TOWER_HEIGHT * (s + 1) / sections
		var w0: float = lerpf(base, top, float(s) / sections)
		var w1: float = lerpf(base, top, float(s + 1) / sections)
		for i: int in 4:
			var a: Vector2 = legs[i]
			var b: Vector2 = legs[(i + 1) % 4]
			_beam(p + Vector3(a.x * w0, y0, a.y * w0), p + Vector3(b.x * w1, y1, b.y * w1), 0.05, 0.05, m)
			_beam(p + Vector3(b.x * w0, y0, b.y * w0), p + Vector3(a.x * w1, y1, a.y * w1), 0.05, 0.05, m)
			_beam(p + Vector3(a.x * w1, y1, a.y * w1), p + Vector3(b.x * w1, y1, b.y * w1), 0.06, 0.06, m)
	# Platform, antenna mast, the red light.
	_span(p + Vector3(-0.8, TOWER_HEIGHT, -0.8), p + Vector3(0.8, TOWER_HEIGHT + 0.06, 0.8), m)
	_span(p + Vector3(-0.75, TOWER_HEIGHT + 0.06, -0.75), p + Vector3(0.75, TOWER_HEIGHT + 0.16, 0.75), _mat("snow"))
	_cylinder(0.04, 5.0, p + Vector3(0, TOWER_HEIGHT + 2.5, 0), _mat("steel"))
	for k: int in 3:
		_beam(p + Vector3(0, TOWER_HEIGHT + 3.0 + k, 0), p + Vector3(0.9, TOWER_HEIGHT + 3.0 + k, 0), 0.02, 0.02, _mat("steel"))
	var light_pos: Vector3 = p + Vector3(0, TOWER_HEIGHT + 5.2, 0)
	_cylinder(0.12, 0.25, light_pos - Vector3(0, 0.15, 0), _mat("black"))
	_tower_bulb = _sphere(0.16, light_pos, _emissive("tower_red", Color(1.0, 0.08, 0.04), 30.0))
	_tower_light = _omni(light_pos, Color(1.0, 0.1, 0.05), 6.0, 40.0)
	_tower_light.distance_fade_enabled = false
	# A cable from the tower to the hangar.
	_beam(p + Vector3(0.4, 6.0, 0.4), Vector3(HANGAR_X.x, 7.0, HANGAR_Z.x + 1.0), 0.02, 0.02, _mat("rubber"))


func _build_snow_drifts() -> void:
	# Drifts piled by the wind against the west and north walls.
	var w: float = WALL_T + 0.02
	_drift(Vector3(HANGAR_X.x - w, 0.0, HANGAR_Z.y + 1.0), Vector3.FORWARD, Vector3.LEFT, HANGAR_Z.y - HANGAR_Z.x + 2.0, 1.6, 5.0, true, 1)
	_drift(Vector3(HANGAR_X.x - 1.0, 0.0, HANGAR_Z.y + w), Vector3.RIGHT, Vector3.BACK, HANGAR_X.y - HANGAR_X.x + 2.0, 1.4, 4.5, true, 2)
	_drift(Vector3(TAMBOUR.position.x, 0.0, ROOM.end.y + w), Vector3.RIGHT, Vector3.BACK, ROOM.end.x - TAMBOUR.position.x + 0.5, 0.9, 3.0, true, 3)
	# Bay 2 gate: snow up to the handles, nobody has opened it this winter.
	_drift(Vector3(9.0, 0.0, HANGAR_Z.x - w), Vector3.RIGHT, Vector3.FORWARD, HANGAR_X.y - 8.5, 1.3, 3.5, true, 4)
	# Bay 1: ploughed aside, banks along the way out.
	# Broken into uneven heaps, as a blade leaves them.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for side: float in [-1.0, 1.0]:
		var z: float = HANGAR_Z.x - 3.0
		while z > HANGAR_Z.x - 40.0:
			var length: float = rng.randf_range(4.0, 9.0)
			var x: float = side * rng.randf_range(8.0, 9.5)
			_drift(Vector3(x, 0.0, z), Vector3(side * rng.randf_range(-0.08, 0.08), 0.0, -1.0).normalized(), Vector3.RIGHT, length, rng.randf_range(0.6, 1.1), rng.randf_range(2.0, 3.2), false, rng.randi_range(1, 99))
			z -= length - rng.randf_range(0.5, 1.5)


func _build_signs() -> void:
	# Name over the gate, bay numbers, a road sign at the exit.
	_stencil("ДЕПО-7", Vector3(3.0, EAVE + 0.55, HANGAR_Z.x - WALL_T - 0.05), 180.0, 340, Color(0.85, 0.8, 0.68))
	_stencil("ПІВНІЧНА МАГІСТРАЛЬ · РЕМОНТНА СТАНЦІЯ", Vector3(0.0, EAVE - 0.4, HANGAR_Z.x - WALL_T - 0.05), 180.0, 90, Color(0.75, 0.7, 0.6))
	_stencil("БОКС 1", Vector3(-5.5, 6.0, HANGAR_Z.x + 0.02), 0.0, 160, Color(0.8, 0.62, 0.12))
	_stencil("БОКС 2", Vector3(12.0, 6.0, HANGAR_Z.x + 0.02), 0.0, 160, Color(0.8, 0.62, 0.12))
	_stencil("НЕ КУРИТИ", Vector3(HANGAR_X.y - 0.12, 2.6, 16.0), -90.0, 90, Color(0.7, 0.1, 0.06))
	_stencil("ОГЛЯДОВА ЯМА", Vector3(HANGAR_X.x + 0.12, 2.4, 0.0), 90.0, 80, Color(0.8, 0.62, 0.12))
	# Road sign on a post at the start of the road.
	var sp := Vector3(-6.5, 0.0, HANGAR_Z.x - 12.0)
	_cylinder(0.05, 2.6, sp + Vector3(0, 1.3, 0), _mat("steel"), Vector3.UP, true)
	_span(sp + Vector3(-0.9, 2.2, -0.03), sp + Vector3(0.9, 2.8, 0.0), _mat("cream"))
	_stencil("ПОЛЮС-0  ·  ∞ км", sp + Vector3(0, 2.5, -0.035), 180.0, 60, Color(0.1, 0.1, 0.1))
