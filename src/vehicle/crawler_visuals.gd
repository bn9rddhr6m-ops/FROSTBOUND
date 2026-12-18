class_name CrawlerVisuals
extends Node3D
## Exterior look of the KV-4 "Mammoth": the baked model, its interior shell, and
## everything that moves without affecting physics. Runs on every peer from
## replicated state only (crawler velocity, engine on/off), so clients animate
## exactly like the host.
##
## Animated here:
## - track belts: every link is a MultiMesh instance walked along the belt path,
##   each side at its own speed (skid steering makes them differ);
## - road wheels, return rollers, sprockets and idlers spin with their belt;
## - exhaust smoke follows engine load;
## - amber beacons pulse; head/work lights and the roof searchlights.
##
## The model comes from tools/blender/kv4_mammoth (see its README). Node names
## in the .glb are part of the contract: *_RoadWheel_*, *_Roller_*, *_Sprocket,
## *_Idler, Front_Track_Link, *_LightSpot_NN, *_LightOmni_NN, *_ExhaustTop_N.

const MODEL_PATH: String = "res://assets/vehicles/kv4_mammoth/kv4_mammoth.glb"
## Belt links further than this are not drawn (the model's LODs carry the rest).
const TRACK_VISIBILITY_RANGE: float = 160.0
## Spot markers at or above this power (W, from the model) are roof searchlights.
const SEARCHLIGHT_MIN_W: float = 2000.0
const WORKLIGHT_MIN_W: float = 300.0
## Light markers come from Blender empties whose -Z pointed along the beam; after
## the Y-up conversion that axis is the node's -Y. A light shines along its -Z.
const BEAM_BASIS: Basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))

var crawler: Crawler
var model: Node3D
## The main roof searchlight; VehicleSystems drives its power (kept at Visuals/Searchlight).
var searchlight: SpotLight3D
## Belt travel per track (metres), for tests and debugging.
var belt_travel: Dictionary = {}
## Model glass materials made see-through (tests).
var glass_materials: int = 0

var _belts: Array[Dictionary] = []
var _spinners: Array[Dictionary] = []
var _smoke: Array[GPUParticles3D] = []
var _beacons: Array[OmniLight3D] = []
var _time: float = 0.0
var _root: Node3D
## The living module's half of the model, bent about the hitch (Crawler.articulation).
var _rear_body: Node3D
var _rear_body_rest: Transform3D
## Bends with the living module (crawler-local rest coordinates inside).
## Anything drawn in the module hangs here, see Crawler.attach_visual.
var rear_anchor: Node3D
## Shell and furniture of the interior (CrawlerInterior).
var furnishing: CrawlerInterior


func build(p_crawler: Crawler) -> void:
	crawler = p_crawler
	_root = Node3D.new()
	_root.name = "ModelRoot"
	add_child(_root)
	_build_model()
	_build_interior()
	if searchlight == null:  # model missing: keep the crew's searchlight working
		searchlight = SpotLight3D.new()
		searchlight.name = "Searchlight"
		searchlight.position = CrawlerLayout.beacon_point() + Vector3(1.7, 0.4, -0.6)
		searchlight.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
		searchlight.spot_range = 90.0
		searchlight.spot_angle = 18.0
		searchlight.shadow_enabled = true
		add_child(searchlight)


## One-line state for test logs: model loaded, belts, spinners, mean belt travel.
func summary() -> String:
	var travel: float = 0.0
	for key: String in belt_travel:
		travel += absf(float(belt_travel[key]))
	if not belt_travel.is_empty():
		travel /= belt_travel.size()
	return "model=%s belts=%d spinners=%d lights=%d props=%d glass=%d dressing=%d travel=%.1f hitch_yaw=%.1f hitch_pitch=%.1f" % [
		model != null, _belts.size(), _spinners.size(), _beacons.size(),
		furnishing.placed if furnishing != null else 0, glass_materials,
		furnishing.dressing.parts if furnishing != null and furnishing.dressing != null else 0, travel,
		rad_to_deg(crawler.articulation.yaw), rad_to_deg(crawler.articulation.pitch)]


# --- building ---------------------------------------------------------------

func _build_model() -> void:
	var scene := load(MODEL_PATH) as PackedScene
	if scene == null:
		push_warning("Crawler model missing: %s" % MODEL_PATH)
		return
	model = scene.instantiate() as Node3D
	model.name = "Model"
	model.position = CrawlerLayout.MODEL_OFFSET
	_root.add_child(model)
	var link_mesh: Mesh = null
	var markers: Array[Node3D] = []
	for node: Node in model.find_children("*", "Node3D", true, false):
		var n: String = node.name
		if n.contains("Track_Link") and node is MeshInstance3D:
			link_mesh = (node as MeshInstance3D).mesh
			(node as MeshInstance3D).visible = false
		elif n.contains("RoadWheel") or n.contains("Roller") or n.contains("Sprocket") or n.contains("Idler"):
			if node is MeshInstance3D or node.get_child_count() > 0:
				_add_spinner(node as Node3D)
		elif n.contains("_Light") or n.contains("_ExhaustTop"):
			markers.append(node as Node3D)
	_fix_model_materials()
	_rear_body = model.find_child("Rear_Body", true, false) as Node3D
	if _rear_body != null:
		_rear_body_rest = _rear_body.transform
	if link_mesh != null:
		_build_belts(link_mesh)
	for marker: Node3D in markers:
		_build_from_marker(marker)


## The model's materials come double-sided from Blender, so from inside the
## cab its own body box hid the windshield and side windows. Single-sided
## hull materials let the crew see out through the glass; the glass gets
## clearer; the porthole discs (warm glow stand-ins) become real glass, with
## the lit interior behind them.
func _fix_model_materials() -> void:
	var done: Dictionary = {}
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s: int in mesh.get_surface_count():
			var material := mesh.surface_get_material(s) as BaseMaterial3D
			if material == null or done.has(material):
				continue
			done[material] = true
			var n: String = material.resource_name
			if n.begins_with("KV4_"):
				material.cull_mode = BaseMaterial3D.CULL_BACK
			elif n == "Glass_Cab" or n == "Window_Warm":
				material.cull_mode = BaseMaterial3D.CULL_DISABLED
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				material.albedo_texture = null
				material.albedo_color = Color(0.62, 0.7, 0.74, 0.14) if n == "Glass_Cab" else Color(0.85, 0.7, 0.5, 0.18)
				# Portholes keep a faint warm glow so the module reads as lived-in at night.
				material.emission_enabled = n == "Window_Warm"
				material.emission = Color(1.0, 0.6, 0.3)
				material.emission_energy_multiplier = 0.35
				material.metallic = 0.0
				material.metallic_specular = 0.9
				material.roughness = 0.04
				glass_materials += 1


func _add_spinner(node: Node3D) -> void:
	var n: String = node.name
	var radius: float = 0.32
	if n.contains("Roller"):
		radius = 0.12
	elif n.contains("Sprocket"):
		radius = 0.42
	elif n.contains("Idler"):
		radius = 0.40
	var track: String = ("Front" if n.begins_with("Front") else "Rear") + ("_L" if n.contains("_L_") else "_R")
	_spinners.append({"node": node, "radius": radius, "track": track, "rest": node.basis})


func _build_belts(link_mesh: Mesh) -> void:
	for unit: String in KV4TrackPaths.UNITS:
		var data: Dictionary = KV4TrackPaths.UNITS[unit]
		var hull: Array = data["hull"]
		# Polyline in the model's side plane: (y forward, z up) -> cumulative length.
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Array in hull:
			pts.append(Vector2(p[0], p[1]))
		var lengths: PackedFloat32Array = PackedFloat32Array([0.0])
		for i: int in pts.size():
			lengths.append(lengths[i] + pts[i].distance_to(pts[(i + 1) % pts.size()]))
		for side: float in [-1.0, 1.0]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = link_mesh
			mm.instance_count = int(data["links"])
			var inst := MultiMeshInstance3D.new()
			inst.name = "%s_Belt_%s" % [unit, "L" if side < 0.0 else "R"]
			inst.multimesh = mm
			inst.visibility_range_end = TRACK_VISIBILITY_RANGE
			if unit == "Rear" and _rear_body != null:
				# Belt links are laid out in model space; under the bending body
				# undo its rest offset so they still land on its wheels.
				_rear_body.add_child(inst)
				inst.transform = _rear_body_rest.affine_inverse()
			else:
				model.add_child(inst)
			var key: String = unit + ("_L" if side < 0.0 else "_R")
			belt_travel[key] = 0.0
			_belts.append({"mm": mm, "pts": pts, "len": lengths, "x": side * float(data["x"]),
					"pitch": lengths[pts.size()] / float(data["links"]), "key": key})
	_update_belts()


func _build_from_marker(marker: Node3D) -> void:
	var extras: Dictionary = marker.get_meta("extras", {})
	var n: String = marker.name
	var watts: float = float(extras.get("light_energy_w", 0.0))
	var color_arr: Array = extras.get("light_color", [1.0, 0.93, 0.82])
	var color := Color(float(color_arr[0]), float(color_arr[1]), float(color_arr[2]))
	if n.contains("_ExhaustTop"):
		_add_smoke(marker)
	elif n.contains("_LightSpot"):
		if watts >= SEARCHLIGHT_MIN_W:
			var spot := SpotLight3D.new()
			spot.light_color = Color(1.0, 0.97, 0.9)
			spot.light_energy = 8.0
			spot.spot_range = 90.0
			spot.spot_angle = float(extras.get("spot_angle_deg", 12.0)) * 0.6
			spot.light_volumetric_fog_energy = 2.0
			# Front right roof searchlight is the one the crew powers (VehicleSystems
			# finds it at Visuals/Searchlight).
			if searchlight == null and n.begins_with("Front") and (model.global_transform.affine_inverse() * marker.global_position).x > 0.0:
				spot.name = "Searchlight"
				spot.shadow_enabled = true
				add_child(spot)
				spot.global_transform = marker.global_transform * Transform3D(BEAM_BASIS, Vector3.ZERO)
				searchlight = spot
			else:
				spot.basis = BEAM_BASIS
				marker.add_child(spot)
		elif watts >= WORKLIGHT_MIN_W:
			var lamp := SpotLight3D.new()
			lamp.light_color = color
			lamp.light_energy = 2.5
			lamp.spot_range = 40.0
			lamp.spot_angle = clampf(float(extras.get("spot_angle_deg", 40.0)) * 0.6, 15.0, 45.0)
			lamp.basis = BEAM_BASIS
			marker.add_child(lamp)
	elif n.contains("_LightOmni"):
		if color.r > 0.9 and color.g > 0.3 and color.g < 0.6 and color.b < 0.2:  # amber beacon
			var beacon := OmniLight3D.new()
			beacon.light_color = color
			beacon.omni_range = 7.0
			beacon.light_energy = 0.0
			marker.add_child(beacon)
			_beacons.append(beacon)
		elif color.g < 0.1:  # tail light
			var tail := OmniLight3D.new()
			tail.light_color = color
			tail.omni_range = 3.0
			tail.light_energy = 0.6
			marker.add_child(tail)


func _add_smoke(marker: Node3D) -> void:
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 12.0
	process.initial_velocity_min = 2.0
	process.initial_velocity_max = 3.5
	process.gravity = Vector3(0.4, 0.6, 0.0)
	process.damping_min = 0.6
	process.damping_max = 1.0
	process.scale_min = 0.6
	process.scale_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	process.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(0.06, 0.06, 0.06, 0.75))
	fade.set_color(1, Color(0.25, 0.26, 0.28, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	var puff_material := StandardMaterial3D.new()
	puff_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_material.vertex_color_use_as_albedo = true
	puff_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff_material.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	var soft := Gradient.new()  # round, soft-edged puff instead of a hard square
	soft.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	soft.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var puff_tex := GradientTexture2D.new()
	puff_tex.gradient = soft
	puff_tex.fill = GradientTexture2D.FILL_RADIAL
	puff_tex.fill_from = Vector2(0.5, 0.5)
	puff_tex.fill_to = Vector2(1.0, 0.5)
	puff_tex.width = 64
	puff_tex.height = 64
	puff_material.albedo_texture = puff_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	quad.material = puff_material
	var smoke := GPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.amount = 48
	smoke.lifetime = 4.0
	smoke.local_coords = false
	smoke.process_material = process
	smoke.draw_pass_1 = quad
	smoke.visibility_aabb = AABB(Vector3(-15.0, -2.0, -15.0), Vector3(30.0, 20.0, 30.0))
	smoke.amount_ratio = 0.3
	marker.add_child(smoke)
	_smoke.append(smoke)


func _build_interior() -> void:
	var interior := Node3D.new()
	interior.name = "Interior"
	_root.add_child(interior)
	rear_anchor = Node3D.new()
	rear_anchor.name = "InteriorRear"
	_root.add_child(rear_anchor)
	furnishing = CrawlerInterior.new(interior, rear_anchor)
	furnishing.build()
	if not furnishing.has_props():
		var seat_material := _material(Color(0.35, 0.12, 0.08), 0.9, 0.0)
		interior.add_child(_box_mesh(CrawlerLayout.driver_seat_box(), seat_material))
		interior.add_child(_box_mesh(CrawlerLayout.navigator_seat_box(), seat_material))
	rear_anchor.add_child(_box_mesh(CrawlerLayout.hatch_box(), _material(Color(0.3, 0.33, 0.3), 0.6, 0.6)))
	for i: int in CrawlerLayout.cabin_light_points().size():
		var light := OmniLight3D.new()
		light.name = "CabinLight" if i == 0 else "CabinLight%d" % i
		light.position = CrawlerLayout.cabin_light_points()[i]
		light.light_color = Color(1.0, 0.68, 0.35)
		light.light_energy = 1.4
		light.omni_range = 6.5
		# The first one is the main cabin light other systems look up (Visuals/CabinLight).
		if i == 0:
			add_child(light)
		elif CrawlerLayout.in_rear_section(light.position):
			rear_anchor.add_child(light)
		else:
			interior.add_child(light)


# --- animation --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	# Runs on physics ticks: the hull is physics-interpolated, so its child
	# transforms (wheels) must also change on ticks or they stutter on screen.
	if crawler == null:
		return
	_time += delta
	var engine_on: bool = crawler.systems == null or crawler.systems.engine_on
	var basis_inv: Basis = crawler.global_basis.inverse()
	var v_local: Vector3 = basis_inv * crawler.current_velocity()
	var w_local: Vector3 = basis_inv * crawler.current_angular_velocity()
	var forward: float = -v_local.z
	# Ground under each track moves back relative to the hull; the yaw rate adds
	# +-w*x (skid steering), so left and right belts run at different speeds.
	var speeds: Dictionary = {}
	for unit: String in KV4TrackPaths.UNITS:
		var x: float = float(KV4TrackPaths.UNITS[unit]["x"])
		speeds[unit + "_L"] = forward - w_local.y * x
		speeds[unit + "_R"] = forward + w_local.y * x
	for key: String in belt_travel:
		belt_travel[key] = float(belt_travel[key]) + float(speeds.get(key, forward)) * delta
	_update_belts()
	_bend_rear()
	for s: Dictionary in _spinners:
		var node: Node3D = s["node"]
		var angle: float = -float(belt_travel.get(s["track"], 0.0)) / float(s["radius"])
		node.basis = Basis(Vector3.RIGHT, angle) * (s["rest"] as Basis)
	# Exhaust: idle puffs, thick black smoke under load.
	var load: float = clampf(absf(forward) / 6.0 + absf(w_local.y) * 0.8, 0.0, 1.0)
	for smoke: GPUParticles3D in _smoke:
		smoke.emitting = engine_on
		smoke.amount_ratio = lerpf(0.25, 1.0, load)
	# Rotating amber beacons read as a pulse from any side.
	for i: int in _beacons.size():
		# Never fully off while running: a light that switches on and off changes
		# the set of lights per mesh, and the snow around flashes as a whole.
		var pulse: float = pow(0.5 + 0.5 * sin(_time * 7.0 + float(i) * 1.7), 4.0)
		_beacons[i].light_energy = (0.1 + 0.9 * pulse) if engine_on else 0.0


## Living module follows the hitch angles the crawler simulates (or replays).
func _bend_rear() -> void:
	var bend: Basis = crawler.articulation.basis()
	if _rear_body != null:
		_rear_body.transform = Transform3D(bend * _rear_body_rest.basis, _rear_body_rest.origin)
	rear_anchor.transform = crawler.rear_section_transform()


func _update_belts() -> void:
	for belt: Dictionary in _belts:
		var mm: MultiMesh = belt["mm"]
		var pts: PackedVector2Array = belt["pts"]
		var lengths: PackedFloat32Array = belt["len"]
		var total: float = lengths[pts.size()]
		var pitch: float = belt["pitch"]
		# Moving forward the bottom run goes backwards along the hull: s -= travel.
		var start: float = fposmod(-float(belt_travel[belt["key"]]), total)
		var seg: int = 0
		var x: float = belt["x"]
		for i: int in mm.instance_count:
			var s: float = fposmod(start + float(i) * pitch, total)
			if s < lengths[seg]:
				seg = 0
			while seg < pts.size() - 1 and lengths[seg + 1] <= s:
				seg += 1
			var a: Vector2 = pts[seg]
			var b: Vector2 = pts[(seg + 1) % pts.size()]
			var seg_len: float = maxf(lengths[seg + 1] - lengths[seg], 0.0001)
			var p: Vector2 = a.lerp(b, (s - lengths[seg]) / seg_len)
			var t: Vector2 = (b - a) / seg_len
			# Model frame (y fwd, z up) -> glTF/Godot (x, z, -y). Link mesh axes:
			# x across, -Z along the belt, +Y towards the wheels.
			var inward := Vector3(0.0, t.x, t.y)
			var back := Vector3(0.0, -t.y, t.x)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, inward, back), Vector3(x, p.y, -p.x)))


static func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


static func _box_mesh(box: AABB, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = box.get_center()
	return instance
