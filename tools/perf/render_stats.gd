extends SceneTree
## Render cost of the real game at fixed viewpoints (station, crawler).
##   godot --path . --script res://tools/perf/render_stats.gd -- --host [game flags] -- VIEWS
## Each view is "name:px,py,pz:tx,ty,tz" in world metres. Prints one [render] line per view
## with draw calls, objects, primitives and the scene's light/shadow/probe counts. Needs a
## real renderer (lavapipe under xvfb works); FPS here means nothing, the counts do.
const SETTLE_FRAMES: int = 40
var frame: int = 0
var views: Array = []
var view: int = -1
var cam: Camera3D


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = a.find("--")
	if i >= 0:
		for v: String in a.slice(i + 1):
			views.append(v)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _process(_d: float) -> bool:
	frame += 1
	if frame == SETTLE_FRAMES:
		_summary()
		_next()
	elif frame > SETTLE_FRAMES and (frame - SETTLE_FRAMES) % 4 == 0:
		_report()
		_next()
	return false


func _next() -> void:
	view += 1
	if view >= views.size():
		quit()
		return
	var parts: PackedStringArray = (views[view] as String).split(":")
	var p: PackedStringArray = parts[1].split(",")
	var t: PackedStringArray = parts[2].split(",")
	if cam == null:
		cam = Camera3D.new()
		cam.far = 20000.0
		cam.fov = 70.0
		root.add_child(cam)
	cam.make_current()
	cam.look_at_from_position(Vector3(float(p[0]), float(p[1]), float(p[2])), Vector3(float(t[0]), float(t[1]), float(t[2])))


func _report() -> void:
	var rs := RenderingServer
	print("[render] view=%s draws=%d objects=%d primitives=%d" % [
		(views[view] as String).split(":")[0],
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	])


func _summary() -> void:
	var lights: int = 0
	var shadowed: int = 0
	var omni_shadow: int = 0
	for l: Light3D in root.find_children("*", "Light3D", true, false):
		if not l.is_visible_in_tree():
			continue
		lights += 1
		if l.shadow_enabled:
			shadowed += 1
			if l is OmniLight3D:
				omni_shadow += 1
			print("[shadow-light] %s" % l.get_path())
	var all_meshes: Array = root.find_children("*", "GeometryInstance3D", true, false)
	var meshes: int = all_meshes.size()
	var by_owner: Dictionary = {}
	for g: GeometryInstance3D in all_meshes:
		var path: String = str(g.get_path())
		var key: String = "/".join(path.split("/").slice(0, 6))
		by_owner[key] = int(by_owner.get(key, 0)) + 1
	var keys: Array = by_owner.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return by_owner[a] > by_owner[b])
	for k: String in keys.slice(0, 12):
		print("[meshes] %5d %s" % [by_owner[k], k])
	var probes: int = root.find_children("*", "ReflectionProbe", true, false).size()
	var particles: int = root.find_children("*", "GPUParticles3D", true, false).size()
	var fogvol: int = root.find_children("*", "FogVolume", true, false).size()
	var decals: int = root.find_children("*", "Decal", true, false).size()
	var env: Environment = root.get_viewport().world_3d.environment
	var we: Array = root.find_children("*", "WorldEnvironment", true, false)
	if we.size() > 0:
		env = (we[0] as WorldEnvironment).environment
	print("[scene] lights=%d shadowed=%d omni_shadow=%d meshes=%d probes=%d particles=%d fog_volumes=%d decals=%d vol_fog=%s ssao=%s ssil=%s sdfgi=%s" % [
		lights, shadowed, omni_shadow, meshes, probes, particles, fogvol, decals,
		env.volumetric_fog_enabled if env else "?", env.ssao_enabled if env else "?",
		env.ssil_enabled if env else "?", env.sdfgi_enabled if env else "?"])
