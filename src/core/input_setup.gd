class_name InputSetup
extends RefCounted
## Registers default keyboard bindings at startup, so project.godot stays readable.
## Players can still rebind later through a settings menu (not built yet).

const KEY_ACTIONS: Dictionary = {
	&"move_forward": [KEY_W, KEY_UP],
	&"move_back": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"jump": [KEY_SPACE],
	&"sprint": [KEY_SHIFT],
	&"interact": [KEY_E],
	&"horn": [KEY_H],
	&"flare": [KEY_F],
	# Host: start the match from the briefing, or a new match from the result screen.
	&"session_advance": [KEY_ENTER, KEY_KP_ENTER],
}


static func ensure_actions() -> void:
	for action: StringName in KEY_ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode: int in KEY_ACTIONS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode as Key
			InputMap.action_add_event(action, event)
