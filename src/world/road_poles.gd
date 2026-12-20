class_name RoadPoles
extends Node3D
## Marker poles along the main road, like on a real winter road: striped
## wooden posts with a retro-reflector on top. In a white-out the posts vanish
## in the fog like everything else, but a reflector caught by the roof
## searchlight flashes back through it, so the navigator can lead the driver
## from pole to pole. Reflectors ignore the fog and glow only inside the beam.

## Distance between poles on the same side of the road, m.
const SPACING: float = 50.0
## Poles stand this far from the road's centre line (road core is ±9 m).
const OFFSET: float = 7.5
## Keep this far from the start station and from the outpost/exit pads, m.
const STATION_CLEAR: float = 90.0
const PAD_CLEAR: float = 50.0
const POLE_HEIGHT: float = 2.2
const POLE_RADIUS: float = 0.05
## Height of the reflector plate's centre above the ground, m.
const REFLECTOR_HEIGHT: float = 1.75
const REFLECTOR_SHADER: Shader = preload("res://src/world/shaders/road_reflector.gdshader")

static var instance: RoadPoles

## Pole bases in world space (tests and bots).
var points: PackedVector3Array = PackedVector3Array()
## Road heading at each pole (yaw, rad), so the plate faces along the road.
var _yaws: PackedFloat32Array = PackedFloat32Array()
var _reflector_material: ShaderMaterial
var _crawler: Crawler


## Plant poles along every main road of the region on `terrain`.
func build(region: RegionData, terrain: RegionWorld, crawler: Crawler) -> RoadPoles:
	_crawler = crawler
	instance = self
	for road: RegionRoad in region.roads:
		if road.kind != DataTypes.RoadKind.MAIN:
			continue
		_plant_along(road.polyline(region), terrain, region, [region.node_position(road.from), region.node_position(road.to)])
	print("[poles] %d along the main road" % points.size())
	if DisplayServer.get_name() != "headless":
		_build_meshes()
	return self


## Plant poles along a polyline (region-local == world here), staggered:
## left side, then right side SPACING/2 later.
func _plant_along(line: PackedVector3Array, terrain: RegionWorld, region: RegionData, pads: Array[Vector3]) -> void:
	var carry: float = 0.0
	var side: float = 1.0
	for i: int in line.size() - 1:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var length: float = a.distance_to(b)
		if length < 0.01:
			continue
		var dir: Vector3 = (b - a) / length
		var right: Vector3 = dir.cross(Vector3.UP).normalized()
		var t: float = carry
		while t < length:
			var p: Vector3 = a + dir * t + right * OFFSET * side
			if _clear_of_pads(p, region, pads):
				p.y = terrain.height_at(p) if terrain != null else 0.0
				points.append(p)
				_yaws.append(atan2(-dir.x, -dir.z))
			side = -side
			t += SPACING * 0.5
		carry = t - length


## No poles on the station grounds or across the flat pads at the road's ends
## (outpost, exit, the locations on the slots).
func _clear_of_pads(p: Vector3, region: RegionData, pads: Array[Vector3]) -> bool:
	var flat := Vector3(p.x, 0.0, p.z)
	var entry: Vector3 = region.entry_position
	if flat.distance_to(Vector3(entry.x, 0.0, entry.z)) < STATION_CLEAR:
		return false
	for node: Vector3 in pads:
		if flat.distance_to(Vector3(node.x, 0.0, node.z)) < PAD_CLEAR:
			return false
	return true


func _build_meshes() -> void:
	var post := CylinderMesh.new()
	post.top_radius = POLE_RADIUS
	post.bottom_radius = POLE_RADIUS * 1.2
	post.height = POLE_HEIGHT
	post.radial_segments = 8
	post.rings = 1
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.12, 0.1, 0.09)
	wood.roughness = 0.9
	post.material = wood
	var reflector := BoxMesh.new()
	reflector.size = Vector3(0.14, 0.22, 0.02)
	_reflector_material = ShaderMaterial.new()
	_reflector_material.shader = REFLECTOR_SHADER
	reflector.material = _reflector_material

	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	posts.mesh = post
	posts.instance_count = points.size()
	var plates := MultiMesh.new()
	plates.transform_format = MultiMesh.TRANSFORM_3D
	plates.mesh = reflector
	plates.instance_count = points.size()
	for i: int in points.size():
		var base: Vector3 = points[i]
		posts.set_instance_transform(i, Transform3D(Basis.IDENTITY, base + Vector3.UP * (POLE_HEIGHT * 0.5 - 0.3)))
		# A flat plate, double-sided in the shader: it catches the beam from either way.
		plates.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _yaws[i]), base + Vector3.UP * REFLECTOR_HEIGHT))
	for mm: MultiMesh in [posts, plates]:
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Nearest pole ahead of `xf` (forward -Z) between min and max distance, or INF.
func nearest_ahead(xf: Transform3D, min_distance: float, max_distance: float) -> Vector3:
	var best: Vector3 = Vector3.INF
	var best_d: float = INF
	var forward: Vector3 = -xf.basis.z
	for p: Vector3 in points:
		var to: Vector3 = p - xf.origin
		var d: float = to.length()
		if d >= min_distance and d <= max_distance and to.normalized().dot(forward) > 0.3 and d < best_d:
			best = p
			best_d = d
	return best


## How many reflectors the searchlight catches right now (host report, tests).
func lit_count() -> int:
	if _crawler == null or _crawler.searchlight == null:
		return 0
	var n: int = 0
	for p: Vector3 in points:
		if _crawler.searchlight.lights(p + Vector3.UP * REFLECTOR_HEIGHT):
			n += 1
	return n


func _process(_delta: float) -> void:
	if _reflector_material == null or _crawler == null or _crawler.searchlight == null:
		return
	var beam: SpotLight3D = _crawler.searchlight.light()
	var on: bool = beam != null and _crawler.searchlight.is_on()
	_reflector_material.set_shader_parameter(&"beam_on", 1.0 if on else 0.0)
	if on:
		var xf: Transform3D = beam.global_transform
		_reflector_material.set_shader_parameter(&"beam_origin", xf.origin)
		_reflector_material.set_shader_parameter(&"beam_forward", -xf.basis.z)
		_reflector_material.set_shader_parameter(&"beam_cos", cos(deg_to_rad(beam.spot_angle)))
		_reflector_material.set_shader_parameter(&"beam_range", beam.spot_range)


## Debug/tests: a point `metres` along the main road from the entry, on the
## ground, facing along the road (forward = -Z).
static func main_road_transform(region: RegionData, terrain: RegionWorld, metres: float) -> Transform3D:
	var line: PackedVector3Array = PackedVector3Array()
	var node: StringName = RegionData.ENTRY
	var guard: int = 0
	while guard < 16:
		guard += 1
		var next: RegionRoad = null
		for road: RegionRoad in region.roads:
			if road.kind == DataTypes.RoadKind.MAIN and road.from == node:
				next = road
		if next == null:
			break
		var part: PackedVector3Array = next.polyline(region)
		if not line.is_empty():
			part.remove_at(0)
		line.append_array(part)
		node = next.to
	var left: float = metres
	for i: int in line.size() - 1:
		var length: float = line[i].distance_to(line[i + 1])
		if left <= length or i == line.size() - 2:
			var dir: Vector3 = (line[i + 1] - line[i]).normalized()
			var p: Vector3 = line[i] + dir * minf(left, length)
			p.y = terrain.height_at(p)
			return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), p)
		left -= length
	return Transform3D(Basis.IDENTITY, region.entry_position)
