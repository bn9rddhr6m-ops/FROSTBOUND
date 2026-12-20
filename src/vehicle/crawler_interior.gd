class_name CrawlerInterior
extends RefCounted
## Builds the drawn interior of the KV-4 from CrawlerLayout: wall, floor and
## ceiling shells with tiled PBR materials, and the furniture props of
## kv4_interior.glb (tools/blender/kv4_mammoth/interior.py) placed on their
## layout boxes. Collision lives elsewhere (Crawler interior proxy); this is
## only what the crew sees. Front pieces go under `front`, living-module
## pieces under `rear` (which bends with the hitch).

const PROPS_PATH: String = "res://assets/vehicles/kv4_mammoth/interior/kv4_interior.glb"
const TEX_DIR: String = "res://assets/vehicles/kv4_mammoth/interior/"
## Tile sizes of the textures, metres.
const FLOOR_TILE: float = 0.5
const PANEL_TILE: float = 1.0
const FABRIC_TILE: float = 0.5

var front: Node3D
var rear: Node3D
## Prop scenes by name (Stove, Bunk, Workbench, MapTable, CargoBay, Seat, Dashboard, CeilingLamp).
var _props: Dictionary = {}
## How many props were placed (tests).
var placed: int = 0
var _materials: Dictionary = {}
## Ribs, pipes, window linings and small kit (built after the props).
var dressing: InteriorDressing


func _init(p_front: Node3D, p_rear: Node3D) -> void:
	front = p_front
	rear = p_rear


## True when the prop file loaded: other systems then skip their placeholder boxes.
func has_props() -> bool:
	return not _props.is_empty()


func build() -> void:
	_load_props()
	_build_shell()
	if not has_props():
		return
	var floor_y: float = CrawlerLayout.floor_top()
	_place("Stove", _bottom_centre(CrawlerLayout.stove_box()))
	for i: int in CrawlerLayout.BUNK_COUNT:
		# Ladder and curtains face the aisle (+x): turn the bunk around.
		_place("Bunk", _bottom_centre(CrawlerLayout.bunk_box(i)), PI)
	_place("Workbench", _bottom_centre(CrawlerLayout.workbench_box()))
	_place("MapTable", _bottom_centre(CrawlerLayout.map_table_box()))
	for i: int in CrawlerLayout.CARGO_SLOT_COUNT:
		var bay: AABB = CrawlerLayout.cargo_slot_box(Vector3.ZERO, i)
		_place("CargoBay", Vector3(bay.get_center().x, floor_y, bay.get_center().z))
	_place("Seat", _bottom_centre(CrawlerLayout.driver_seat_box()))
	_place("Seat", _bottom_centre(CrawlerLayout.navigator_seat_box()))
	_place("Dashboard", _bottom_centre(CrawlerLayout.dashboard_box()))
	for p: Vector3 in CrawlerLayout.ceiling_lamp_points():
		_place("CeilingLamp", p)
	_add_map_sheet()
	dressing = InteriorDressing.new(self)
	dressing.build()


# --- props ------------------------------------------------------------------

func _load_props() -> void:
	var scene := load(PROPS_PATH) as PackedScene
	if scene == null:
		push_warning("Interior props missing: %s" % PROPS_PATH)
		return
	var root: Node = scene.instantiate()
	for child: Node in root.get_children():
		var mesh_instance := child as MeshInstance3D
		if mesh_instance == null or not mesh_instance.name.begins_with("Prop_"):
			continue
		var key: String = mesh_instance.name.trim_prefix("Prop_")
		_props[key] = mesh_instance.mesh
	root.free()


## Puts prop `key` with its floor-centre at `local` (crawler-local), turned by `yaw`.
func _place(key: String, local: Vector3, yaw: float = 0.0) -> MeshInstance3D:
	var mesh: Mesh = _props.get(key)
	if mesh == null:
		return null
	var instance := MeshInstance3D.new()
	instance.name = key
	instance.mesh = mesh
	instance.transform = Transform3D(Basis(Vector3.UP, yaw), local)
	for s: int in mesh.get_surface_count():
		var source: Material = mesh.surface_get_material(s)
		var name: String = source.resource_name if source != null else ""
		instance.set_surface_override_material(s, _material_for(name.trim_prefix("INT_")))
	_parent_for(local).add_child(instance)
	placed += 1
	return instance


func _parent_for(local: Vector3) -> Node3D:
	return rear if CrawlerLayout.in_rear_section(local) else front


static func _bottom_centre(box: AABB) -> Vector3:
	return Vector3(box.get_center().x, box.position.y, box.get_center().z)


## The navigator's chart on the map table.
func _add_map_sheet() -> void:
	var table: AABB = CrawlerLayout.map_table_box()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 1.1)
	quad.orientation = PlaneMesh.FACE_Y
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = _texture("map_sheet.png")
	paper.roughness = 0.9
	quad.material = paper
	var sheet := MeshInstance3D.new()
	sheet.name = "MapSheet"
	sheet.mesh = quad
	sheet.position = Vector3(table.get_center().x - 0.15, table.end.y + 0.003, table.get_center().z)
	_parent_for(sheet.position).add_child(sheet)


# --- shell --------------------------------------------------------------------

func _build_shell() -> void:
	var floor_y: float = CrawlerLayout.floor_top()
	var dash: AABB = CrawlerLayout.dashboard_box()
	var holes: Array[AABB] = []
	for o: CrawlerLayout.Opening in CrawlerLayout.window_openings():
		holes.append(o.box)
	for piece: CrawlerLayout.Piece in CrawlerLayout.pieces():
		if piece.glass:
			continue  # the model's own windshield is visible from inside
		if has_props() and piece.box.is_equal_approx(dash):
			continue
		var key: String = "panel"
		if absf(piece.box.end.y - floor_y) < 0.01:
			key = "floor"
		# Window holes: the crew sees out through the model's own glass.
		var boxes: Array[AABB] = [piece.box]
		for hole: AABB in holes:
			var cut: Array[AABB] = []
			for box: AABB in boxes:
				cut.append_array(CrawlerLayout.subtract_box(box, hole))
			boxes = cut
		for box: AABB in boxes:
			var mesh := BoxMesh.new()
			mesh.size = box.size
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			# Placed by the whole piece's centre, so a cut wall stays in one section.
			instance.position = box.get_center()
			instance.material_override = _material_for(key)
			_parent_for(piece.box.get_center()).add_child(instance)


# --- materials ----------------------------------------------------------------

## Shared interior material by key (see _material_for), for InteriorDressing.
func material_for(key: String) -> Material:
	return _material_for(key)


func _material_for(key: String) -> Material:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	match key:
		"floor":
			_tiled(m, "checker_plate", FLOOR_TILE)
		"panel":
			_tiled(m, "painted_panel", PANEL_TILE)
		"panel_2s":  # flat trims seen from either side
			_tiled(m, "painted_panel", PANEL_TILE)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"paint":
			_tiled(m, "dark_steel", PANEL_TILE)
			m.albedo_texture = null
			m.albedo_color = Color(0.33, 0.42, 0.36)
			m.metallic = 0.2
		"steel":
			_tiled(m, "dark_steel", PANEL_TILE)
		"blackened":
			_tiled(m, "dark_steel", PANEL_TILE)
			m.albedo_color = Color(0.35, 0.33, 0.32)
		"wood":
			_tiled(m, "wood", PANEL_TILE)
		"fabric":
			_tiled(m, "wool", FABRIC_TILE)
		"mattress", "canvas":
			_tiled(m, "canvas", FABRIC_TILE)
		"brass":
			m.albedo_color = Color(0.62, 0.46, 0.2)
			m.metallic = 1.0
			m.roughness = 0.35
		"rubber":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.roughness = 0.85
		"glass":
			m.albedo_color = Color(0.7, 0.78, 0.75, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
		"fire":
			m.albedo_color = Color.BLACK
			m.emission_enabled = true
			m.emission = Color(1.0, 0.38, 0.08)
			m.emission_energy_multiplier = 4.0
		"bulb":
			m.albedo_color = Color(1.0, 0.85, 0.6)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.72, 0.4)
			m.emission_energy_multiplier = 3.0
		"red":
			m.albedo_color = Color(0.5, 0.06, 0.04)
			m.roughness = 0.5
		"liner":  # window linings: seen from either side
			_tiled(m, "dark_steel", PANEL_TILE)
			m.albedo_color = Color(0.5, 0.52, 0.5)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"paint_red":
			_tiled(m, "dark_steel", PANEL_TILE)
			m.albedo_texture = null
			m.albedo_color = Color(0.55, 0.07, 0.05)
			m.metallic = 0.3
		"copper":
			m.albedo_color = Color(0.72, 0.4, 0.24)
			m.metallic = 1.0
			m.roughness = 0.45
		"runner":
			_tiled(m, "canvas", FABRIC_TILE)
			m.albedo_color = Color(0.16, 0.15, 0.14)
			m.metallic = 0.0
		"tin":
			m.albedo_color = Color(0.7, 0.72, 0.74)
			m.metallic = 0.9
			m.roughness = 0.35
		"jar":
			m.albedo_color = Color(0.75, 0.55, 0.25, 0.75)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.1
		"rope":
			_tiled(m, "canvas", 0.15)
			m.albedo_color = Color(0.7, 0.6, 0.42)
			m.metallic = 0.0
		"white":
			m.albedo_color = Color(0.82, 0.82, 0.78)
			m.roughness = 0.5
		"parka":
			_tiled(m, "canvas", FABRIC_TILE)
			m.albedo_color = Color(0.32, 0.36, 0.22)
			m.metallic = 0.0
		"fur":
			_tiled(m, "wool", 0.2)
			m.albedo_color = Color(0.55, 0.45, 0.35)
			m.metallic = 0.0
		"paper":
			m.albedo_color = Color(0.78, 0.72, 0.58)
			m.roughness = 0.9
		_:
			m.albedo_color = Color(0.3, 0.3, 0.3)
			m.roughness = 0.7
	_materials[key] = m
	return m


## Tiled PBR set `<name>_albedo/_normal/_orm` with object-space triplanar
## mapping (no UVs needed; does not swim while the crawler moves).
func _tiled(m: StandardMaterial3D, name: String, tile: float) -> void:
	m.albedo_texture = _texture(name + "_albedo.png")
	m.normal_enabled = true
	m.normal_texture = _texture(name + "_normal.png")
	var orm: Texture2D = _texture(name + "_orm.png")
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = 1.0
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE / tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func _texture(file: String) -> Texture2D:
	return load(TEX_DIR + file) as Texture2D
