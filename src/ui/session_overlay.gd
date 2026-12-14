class_name SessionOverlay
extends CanvasLayer
## Temporary on-screen text for the match phases: briefing countdown and the
## result screen. Diegetic gauges replace most of this later (milestone M2).

var session: GameSession
var _top: Label
var _result: Label


func setup(p_session: GameSession) -> void:
	session = p_session
	layer = 5
	_top = Label.new()
	_top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top.offset_top = 24.0
	_top.add_theme_font_size_override(&"font_size", 20)
	add_child(_top)

	_result = Label.new()
	_result.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result.grow_vertical = Control.GROW_DIRECTION_BOTH
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.add_theme_font_size_override(&"font_size", 24)
	add_child(_result)


func _process(_delta: float) -> void:
	if session == null:
		return
	var host: bool = multiplayer.is_server()
	match session.phase:
		GameSession.Phase.BRIEFING:
			var left: int = ceili(maxf(session.config.briefing_seconds - session.phase_time, 0.0))
			_top.text = "Брифінг: двигун запуститься через %s%s" % [
				_clock(left), "   (Enter — почати зараз)" if host else ""]
			_result.text = ""
		GameSession.Phase.PLAYING:
			_top.text = _clock(int(session.phase_time))
			_result.text = ""
		GameSession.Phase.RESULT:
			_top.text = ""
			_result.text = "%s\n%s\nЧас: %s\n%s%s" % [
				"ЕВАКУАЦІЯ" if session.victory else "ПОРАЗКА",
				session.result_reason,
				_clock(int(session.match_time)),
				session.result_details,
				"\n\nEnter — нова гра" if host else "\n\nЧекаємо на хоста",
			]


static func _clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]
