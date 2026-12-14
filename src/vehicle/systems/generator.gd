class_name Generator
extends RefCounted
## Engine-driven generator: a few divisions of power split across lines
## (DataTypes.PowerLine) by switches on the breaker panel. Asking for more
## than the capacity trips the fuse: everything goes dark for a while and the
## switch that caused it drops back to zero. Pure logic.

var config: GeneratorConfig
## Switch positions, same order as config.lines.
var levels: PackedInt32Array
## Seconds until the fuse resets; > 0 means no power.
var fuse_time_left: float = 0.0
var trips: int = 0
var running: bool = true


func _init(p_config: GeneratorConfig) -> void:
	config = p_config
	levels = config.start_levels.duplicate()
	levels.resize(config.lines.size())


func line_count() -> int:
	return config.lines.size()


func index_of(line: DataTypes.PowerLine) -> int:
	return config.lines.find(line)


## True when the lines actually get power.
func is_powered() -> bool:
	return running and fuse_time_left <= 0.0


func is_fuse_tripped() -> bool:
	return fuse_time_left > 0.0


func requested_total() -> int:
	var total: int = 0
	for level: int in levels:
		total += level
	return total


## Divisions a line really receives right now.
func output(line: DataTypes.PowerLine) -> int:
	var i: int = index_of(line)
	if i < 0 or not is_powered():
		return 0
	return levels[i]


## Divisions in use (for fuel burn).
func divisions_in_use() -> int:
	return requested_total() if is_powered() else 0


## Next switch position for line `index` (0 -> 1 -> 2 -> 0). Trips the fuse on overload.
func cycle(index: int) -> void:
	set_level(index, (levels[index] + 1) % (config.max_per_line + 1))


func set_level(index: int, level: int) -> void:
	if index < 0 or index >= levels.size():
		return
	levels[index] = clampi(level, 0, config.max_per_line)
	if requested_total() > config.capacity:
		levels[index] = 0
		fuse_time_left = config.fuse_seconds
		trips += 1


func step(delta: float, engine_running: bool) -> void:
	running = engine_running
	fuse_time_left = maxf(fuse_time_left - delta, 0.0)
