class_name StationKit
extends RefCounted
## Building blocks for hand-placed structures (the polar station): boxes,
## beams, cylinders with photo-scanned PBR materials mapped in world space,
## scanned props, snow drifts, decals, lights and painted text.
##
## Materials and props are Poly Haven assets (CC0), fetched by
## tools/assets/fetch_polyhaven.py into assets/polyhaven/ and listed in
## THIRD_PARTY_LICENSES.md. Everything is added under `root`; colliders go to
## one StaticBody3D on the world layer.

const TEXTURES: String = "res://assets/polyhaven/textures/%s/%s_%s_%s.jpg"
const MODELS: String = "res://assets/polyhaven/models/%s/%s_1k.gltf"
const SNOW_COLOR: Color = Color(0.9, 0.93, 0.98)

## Surface presets: texture set, resolution, tile size in metres, tint.
const SURFACES: Dictionary = {
	"red_panel": ["box_profile_metal_sheet", "2k", 2.0, Color(1.0, 1.0, 1.0)],
	"concrete": ["hangar_concrete_floor", "2k", 3.0, Color(1.35, 1.32, 1.28)],
	"snow": ["snow_02", "2k", 3.0, Color(1.18, 1.22, 1.3)],
	"corrugated": ["worn_corrugated_iron", "1k", 2.0, Color(0.95, 0.95, 0.95)],
	"roof": ["corrugated_iron_02", "1k", 2.0, Color(0.85, 0.85, 0.85)],
	"painted_metal": ["rusty_painted_metal", "1k", 1.5, Color(1.0, 1.0, 1.0)],
	"green_metal": ["green_metal_rust", "1k", 1.5, Color(1.0, 1.0, 1.0)],
	"floor_boards": ["old_wooden_floor_02", "1k", 2.0, Color(1.0, 1.0, 1.0)],
	"linoleum": ["old_linoleum_flooring_01", "1k", 1.6, Color(0.85, 0.8, 0.75)],
	"wall_paint": ["peeling_painted_wall", "1k", 2.0, Color(0.75, 0.95, 0.85)],
	"plaster": ["painted_plaster_wall", "1k", 2.0, Color(0.95, 0.92, 0.85)],
	"grate": ["metal_grate_rusty", "1k", 1.0, Color(1.0, 1.0, 1.0)],
	"tread_plate": ["metal_plate", "1k", 1.0, Color(1.0, 1.0, 1.0)],
	"planks": ["weathered_planks", "1k", 2.0, Color(1.0, 1.0, 1.0)],
	"blue_planks": ["blue_painted_planks", "1k", 2.0, Color(1.0, 1.0, 1.0)],
	"tiles": ["long_white_tiles", "1k", 1.2, Color(0.92, 0.95, 0.95)],
	"ceiling": ["ceiling_interior", "1k", 2.0, Color(0.95, 0.93, 0.88)],
	"linoleum_brown": ["linoleum_brown", "1k", 2.0, Color(1.0, 1.0, 1.0)],
}

## Plain painted or simple surfaces: colour, roughness, metallic.
const FLAT: Dictionary = {
	"steel": [Color(0.42, 0.43, 0.44), 0.45, 0.85],
	"dark_steel": [Color(0.1, 0.1, 0.1), 0.6, 0.7],
	"white_trim": [Color(0.8, 0.8, 0.76), 0.55, 0.0],
	"yellow": [Color(0.85, 0.62, 0.05), 0.5, 0.0],
	"black": [Color(0.03, 0.03, 0.03), 0.6, 0.0],
	"red": [Color(0.6, 0.06, 0.04), 0.45, 0.0],
	"rubber": [Color(0.03, 0.03, 0.03), 0.9, 0.0],
	"cable": [Color(0.02, 0.02, 0.02), 0.7, 0.0],
	"paper": [Color(0.83, 0.8, 0.7), 0.9, 0.0],
	"fabric": [Color(0.22, 0.24, 0.2), 0.95, 0.0],
	"parka": [Color(0.12, 0.16, 0.24), 0.9, 0.0],
	"blanket": [Color(0.35, 0.12, 0.08), 0.95, 0.0],
	"blanket_grey": [Color(0.28, 0.28, 0.27), 0.95, 0.0],
	"pillow": [Color(0.78, 0.76, 0.7), 0.95, 0.0],
	"towel": [Color(0.7, 0.66, 0.55), 0.95, 0.0],
	"sack": [Color(0.5, 0.42, 0.3), 0.95, 0.0],
	"cork": [Color(0.55, 0.38, 0.22), 0.9, 0.0],
	"blackboard": [Color(0.06, 0.1, 0.08), 0.85, 0.0],
	"firewood": [Color(0.45, 0.33, 0.22), 0.9, 0.0],
	"oilcloth": [Color(0.55, 0.62, 0.58), 0.35, 0.0],
	"dark_paint": [Color(0.18, 0.15, 0.12), 0.5, 0.0],
	"door_paint": [Color(0.62, 0.6, 0.52), 0.5, 0.0],
	"enamel": [Color(0.85, 0.85, 0.82), 0.2, 0.0],
	"mirror": [Color(0.9, 0.92, 0.95), 0.03, 1.0],
	"ice": [Color(0.75, 0.85, 0.95), 0.08, 0.0],
	"night_glass": [Color(0.03, 0.05, 0.08), 0.05, 0.3],
}

var root: Node3D
var body: StaticBody3D
## Ground height (local y) at a local x/z; the station sits on uneven snow.
var ground: Callable
var _materials: Dictionary = {}
var _scenes: Dictionary = {}


func _init(p_root: Node3D, layer: int, p_ground: Callable) -> void:
	root = p_root
	ground = p_ground
	body = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = layer
	body.collision_mask = 0
	root.add_child(body)


# --- Materials ----------------------------------------------------------------

## A photo-scanned surface mapped in world space (triplanar), so boxes of any
## size get the right texel density with no UV work.
func mat(key: String) -> Material:
	if _materials.has(key):
		return _materials[key]
	var m: BaseMaterial3D
	if SURFACES.has(key):
		var s: Array = SURFACES[key]
		var orm := ORMMaterial3D.new()
		orm.albedo_texture = load(TEXTURES % [s[0], s[0], "diff", s[1]])
		orm.normal_enabled = true
		orm.normal_texture = load(TEXTURES % [s[0], s[0], "nor_gl", s[1]])
		orm.orm_texture = load(TEXTURES % [s[0], s[0], "arm", s[1]])
		orm.albedo_color = s[3]
		orm.uv1_triplanar = true
		orm.uv1_world_triplanar = true
		orm.uv1_triplanar_sharpness = 4.0
		orm.uv1_scale = Vector3.ONE / float(s[2])
		orm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if key == "snow":
			# Match the terrain's bright procedural snow: keep only the scan's
			# relief, not its grey albedo and occlusion.
			orm.albedo_texture = null
			orm.orm_texture = null
			orm.albedo_color = SNOW_COLOR
			orm.roughness = 0.75
			orm.normal_scale = 0.6
			orm.subsurf_scatter_enabled = true
			orm.subsurf_scatter_strength = 0.3
		m = orm
	else:
		var flat := StandardMaterial3D.new()
		var f: Array = FLAT.get(key, [Color(0.5, 0.5, 0.5), 0.6, 0.0])
		flat.albedo_color = f[0]
		flat.roughness = f[1]
		flat.metallic = f[2]
		if key == "ice":
			flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			flat.albedo_color.a = 0.7
		if key == "frost_glass":
			flat.albedo_color = Color(0.75, 0.82, 0.9, 0.8)
			flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m = flat
	_materials[key] = m
	return m


func emissive(key: String, color: Color, energy: float) -> Material:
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

func box(size: Vector3, center: Vector3, material: Material, collide: bool = false, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	mi.rotation_degrees = rot_deg
	root.add_child(mi)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = mi.transform
		body.add_child(cs)
	return mi


## Axis-aligned box between two corners.
func span(a: Vector3, b: Vector3, material: Material, collide: bool = false) -> MeshInstance3D:
	var lo: Vector3 = a.min(b)
	var hi: Vector3 = a.max(b)
	return box(hi - lo, (lo + hi) * 0.5, material, collide)


## A rectangular bar from a to b (w across, h up-ish).
func beam(a: Vector3, b: Vector3, w: float, h: float, material: Material) -> MeshInstance3D:
	var d: Vector3 = b - a
	var length: float = d.length()
	var mi := box(Vector3(w, h, length), (a + b) * 0.5, material)
	var up: Vector3 = Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	mi.basis = Basis.looking_at(d.normalized(), up)
	return mi


func cylinder(radius: float, height: float, center: Vector3, material: Material, axis: Vector3 = Vector3.UP, collide: bool = false, top_radius: float = -1.0, segments: int = 0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = segments if segments > 0 else (32 if radius > 0.4 else 16)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	if axis == Vector3.RIGHT:
		mi.rotation_degrees = Vector3(0, 0, 90)
	elif axis == Vector3.BACK:
		mi.rotation_degrees = Vector3(90, 0, 0)
	root.add_child(mi)
	if collide:
		var shape := CylinderShape3D.new()
		shape.radius = maxf(radius, mesh.top_radius)
		shape.height = height
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = mi.transform
		body.add_child(cs)
	return mi


## A round bar between two points (pipes, cables, guy wires).
func rod(a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var d: Vector3 = b - a
	var mi := cylinder(radius, d.length(), (a + b) * 0.5, material, Vector3.UP, false, -1.0, 8)
	var y: Vector3 = d.normalized()
	var x: Vector3 = y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.basis = Basis(x, y, x.cross(y))
	return mi


## A sagging cable from a to b as a chain of rods.
func cable(a: Vector3, b: Vector3, sag: float, radius: float = 0.012) -> void:
	var n: int = 10
	var prev: Vector3 = a
	for i: int in range(1, n + 1):
		var t: float = float(i) / n
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		rod(prev, p, radius, mat("cable"))
		prev = p


# --- Props --------------------------------------------------------------------

## A scanned prop (Poly Haven glTF) at `at`, turned by yaw degrees.
## collide adds a box around its meshes.
## By default the prop stands on `at` (its bounds' bottom centre); raw keeps
## the model's own origin (lamps hung by their top, wall-mounted things).
func prop(id: String, at: Vector3, yaw_deg: float = 0.0, collide: bool = false, scale_f: float = 1.0, raw: bool = false) -> Node3D:
	if not _scenes.has(id):
		_scenes[id] = load(MODELS % [id, id])
	var scene: PackedScene = _scenes[id]
	var node: Node3D = scene.instantiate()
	node.position = at
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	node.scale = Vector3.ONE * scale_f
	var aabb: AABB = _local_aabb(node)
	if not raw:
		var foot := Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
		node.position = at - node.basis * (foot * scale_f)
	root.add_child(node)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = aabb.size * scale_f
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = Transform3D(node.basis, node.position + node.basis * (aabb.get_center() * scale_f))
		body.add_child(cs)
	return node


func _local_aabb(node: Node3D) -> AABB:
	var out := AABB()
	var first: bool = true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = Transform3D.IDENTITY
		var n: Node = mi
		while n != node:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box_aabb: AABB = xf * mi.get_aabb()
		out = box_aabb if first else out.merge(box_aabb)
		first = false
	return out


# --- Snow, stains, text, lights -------------------------------------------------

## A snow drift: a smooth mesh that meets the ground with no seam. Runs
## `length` m from `start` along `along`; `out` points away from the wall.
## A wall drift is tallest at the wall; a free bank rises from both sides.
func drift(start: Vector3, along: Vector3, out: Vector3, length: float, height: float, width: float, wall: bool, seed_value: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ns: int = maxi(4, int(length / 0.4))
	var nd: int = 14
	var f: float = float(seed_value) * 1.37
	for i: int in ns + 1:
		var s: float = float(i) / ns
		var along_m: float = s * length
		var end_taper: float = smoothstep(0.0, 0.15, s) * smoothstep(1.0, 0.85, s)
		var h: float = height * end_taper * (0.75 + 0.15 * sin(along_m * 0.9 + f) + 0.1 * sin(along_m * 2.3 + f * 2.0))
		var w: float = width * (0.8 + 0.2 * sin(along_m * 0.6 + f * 3.0))
		for j: int in nd + 1:
			var t: float = float(j) / nd
			var d: float
			var y: float
			if wall:
				d = t * w
				# Wind-scoured hollow right at the wall, then the crest.
				y = h * pow(1.0 - t, 1.6) * smoothstep(0.0, 0.08, t + 0.04)
			else:
				d = (t * 2.0 - 1.0) * w
				y = h * pow(maxf(0.0, 1.0 - (t * 2.0 - 1.0) * (t * 2.0 - 1.0)), 1.3)
			var p: Vector3 = start + along * along_m + out * d
			st.add_vertex(Vector3(p.x, ground.call(p.x, p.z) + y - 0.06, p.z))
	for i: int in ns:
		for j: int in nd:
			var a: int = i * (nd + 1) + j
			var b: int = a + nd + 1
			if along.cross(out).y < 0.0:
				st.add_index(a); st.add_index(b); st.add_index(a + 1)
				st.add_index(a + 1); st.add_index(b); st.add_index(b + 1)
			else:
				st.add_index(a); st.add_index(a + 1); st.add_index(b)
				st.add_index(a + 1); st.add_index(b + 1); st.add_index(b)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat("snow")
	root.add_child(mi)


## Snow lying on a flat top (roof, tank, crate): a slab with soft edges.
func snow_cap(center: Vector3, size: Vector2, depth: float, yaw_deg: float = 0.0) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = depth
	mesh.height = maxf(size.x, depth * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat("snow")
	mi.position = center
	mi.rotation_degrees = Vector3(0.0, yaw_deg, 90.0)
	mi.scale = Vector3(0.5, 1.0, size.y / (depth * 2.0))
	root.add_child(mi)
	return mi


## A soft dark patch on the floor (oil, soot, tracks) projected as a decal.
func stain(at: Vector3, size: Vector2, strength: float) -> Decal:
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
	root.add_child(d)
	return d


## Flat painted text. yaw: 0 faces +Z, 180 faces -Z, 90 faces +X.
func stencil(text: String, center: Vector3, yaw_deg: float, size: int, color: Color, pitch_deg: float = 0.0) -> Label3D:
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
	root.add_child(l)
	return l


func omni(pos: Vector3, color: Color, energy: float, light_range: float, shadow: bool = false, fade: float = 220.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	l.distance_fade_enabled = true
	l.distance_fade_begin = fade
	l.distance_fade_length = 40.0
	root.add_child(l)
	return l


func spot(pos: Vector3, target: Vector3, color: Color, energy: float, light_range: float, angle: float, shadow: bool = false) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_range = light_range
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.8
	l.shadow_enabled = shadow
	l.distance_fade_enabled = true
	l.distance_fade_begin = 300.0
	l.distance_fade_length = 60.0
	root.add_child(l)
	l.look_at_from_position(pos, target, Vector3.UP if absf((target - pos).normalized().y) < 0.99 else Vector3.FORWARD)
	return l


## Reflection probe that swaps the sky's cold ambient for a dim room bounce
## and a box where falling snow (Weather) vanishes.
func room_volume(center: Vector3, size: Vector3, ambient: Color, energy: float) -> void:
	var probe := ReflectionProbe.new()
	probe.position = center
	probe.size = size
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = ambient
	probe.ambient_color_energy = energy
	probe.blend_distance = 0.5
	root.add_child(probe)
	var shield := GPUParticlesCollisionBox3D.new()
	shield.position = center
	shield.size = size + Vector3(0.4, 0.4, 0.4)
	root.add_child(shield)
