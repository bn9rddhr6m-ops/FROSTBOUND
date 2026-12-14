extends SceneTree
## Step 3 of tools/terrain/bake.sh: packs the baker's raw output into a
## RegionTerrain resource next to the region.
## godot --headless --path . -s res://tools/terrain/import_bake.gd -- REGION_ID BAKE_DIR

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[1]
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/meta.json"))
	var w: int = int(meta["width"])
	var d: int = int(meta["depth"])
	var terrain := RegionTerrain.new()
	terrain.height = Image.create_from_data(w, d, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes(dir + "/height.f32"))
	terrain.mask = Image.create_from_data(w, d, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(dir + "/mask.rgba"))
	terrain.cell = float(meta["cell"])
	terrain.layout_hash = int(meta["layout_hash"])
	var path: String = "res://resources/regions/%s_terrain.res" % args[0]
	var err: Error = ResourceSaver.save(terrain, path, ResourceSaver.FLAG_COMPRESS)
	print("terrain %dx%d cell %.1f m -> %s (%s)" % [w, d, terrain.cell, path, error_string(err)])
	quit(0 if err == OK else 1)
