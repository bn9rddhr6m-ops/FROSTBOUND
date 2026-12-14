extends SceneTree
## Landscape previews: godot --path . --script res://tools/terrain/preview.gd -- PREFIX px py pz tx ty tz [px py pz tx ty tz ...]
## Heights are above the ground under each point.
var frame := 0
var view := 0
var args: PackedStringArray
var cam: Camera3D
var t: RegionWorld
func _process(_d: float) -> bool:
	frame += 1
	if frame == 1:
		args = OS.get_cmdline_user_args()
		var w := Node3D.new()
		root.add_child(w)
		t = RegionWorld.new(ContentLibrary.region_map(&"coastal_shelf")).build(w)
		cam = Camera3D.new()
		cam.far = 20000
		cam.fov = 60
		w.add_child(cam)
		cam.make_current()
		_aim()
	if frame % 30 == 0:
		root.get_viewport().get_texture().get_image().save_png("%s%d.png" % [args[0], view])
		view += 1
		if 1 + view * 6 >= args.size():
			quit()
		else:
			_aim()
	return false
func _aim() -> void:
	var i := 1 + view * 6
	var p := Vector3(float(args[i]), float(args[i + 1]), float(args[i + 2]))
	var target := Vector3(float(args[i + 3]), float(args[i + 4]), float(args[i + 5]))
	p.y += t.height_at(p)
	target.y += t.height_at(target)
	cam.look_at_from_position(p, target)
