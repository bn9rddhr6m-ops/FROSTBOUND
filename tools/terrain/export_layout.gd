extends SceneTree
## Step 1 of tools/terrain/bake.sh: writes the region layout as JSON.
## godot --headless --path . -s res://tools/terrain/export_layout.gd -- REGION_ID OUT.json

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var region: RegionData = ContentLibrary.region_map(StringName(args[0]))
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify(region.layout_dict()))
	file.close()
	print("layout %s -> %s" % [args[0], args[1]])
	quit()
