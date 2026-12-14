extends SceneTree
## Loads all content and checks it. Exit code 1 on any problem.
##   godot --headless --path . --script res://tests/test_content.gd


func _init() -> void:
	var errors: PackedStringArray = ContentLibrary.load_all()

	# Cross-file checks that a single resource cannot do on its own.
	for module: ModuleData in ContentLibrary.all_modules():
		if module.tier > 1 and module.requires == null:
			errors.append("module %s: tier %d without 'requires'" % [module.id, module.tier])
		if module.requires != null and module.requires.tier >= module.tier:
			errors.append("module %s: requires a module of the same or higher tier" % module.id)
	for slot: int in DataTypes.ModuleSlot.values():
		var starters: int = ContentLibrary.modules_for_slot(slot).filter(
			func(m: ModuleData) -> bool: return m.has_tag(&"starter")).size()
		if starters == 0:
			errors.append("slot %s has no starter module" % DataTypes.ModuleSlot.keys()[slot])
	for region: int in DataTypes.Region.values():
		if ContentLibrary.sectors_in_region(region).is_empty():
			errors.append("region %s has no sectors" % DataTypes.Region.keys()[region])

	# StatModifier math.
	var mods: Array[StatModifier] = []
	for pair: Array in [[StatModifier.Op.MULTIPLY, 1.5], [StatModifier.Op.ADD, 10.0]]:
		var m: StatModifier = StatModifier.new()
		m.stat = DataTypes.Stat.MAX_SPEED
		m.op = pair[0]
		m.value = pair[1]
		mods.append(m)
	var speed: float = StatModifier.apply_all(10.0, DataTypes.Stat.MAX_SPEED, mods)
	if not is_equal_approx(speed, 30.0):
		errors.append("StatModifier.apply_all: expected 30, got %s" % speed)

	print("Content: %d modules, %d cargo, %d sectors" % [
		ContentLibrary.all_modules().size(),
		ContentLibrary.all_cargo().size(),
		ContentLibrary.all_sectors().size(),
	])
	for error: String in errors:
		printerr("  FAIL " + error)
	print("OK" if errors.is_empty() else "%d problem(s)" % errors.size())
	quit(0 if errors.is_empty() else 1)
