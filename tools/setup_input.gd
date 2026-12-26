extends SceneTree
## One-shot tool: writes the keyboard/joypad input actions into project.godot.
## Run with:
##   godot --headless --path . --script tools/setup_input.gd
## Keeping this in a script is safer than hand-editing the Object(...) syntax.

const ACTIONS: Dictionary = {
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"move_forward": [KEY_W, KEY_UP],
	&"move_back": [KEY_S, KEY_DOWN],
	&"accelerate": [KEY_W, KEY_UP],
	&"brake": [KEY_S, KEY_DOWN],
	&"handbrake": [KEY_SPACE],
	&"interact": [KEY_E, KEY_ENTER],
	&"sprint": [KEY_SHIFT],
	&"jump": [KEY_SPACE],
	&"horn": [KEY_H],
}


func _init() -> void:
	for action: StringName in ACTIONS:
		var events: Array[InputEvent] = []
		for key: Key in ACTIONS[action]:
			var event := InputEventKey.new()
			event.device = -1
			event.physical_keycode = key
			events.append(event)
		ProjectSettings.set_setting("input/%s" % action, {"deadzone": 0.2, "events": events})
	var error := ProjectSettings.save()
	if error != OK:
		push_error("Could not save project.godot: %s" % error_string(error))
		quit(1)
		return
	print("setup_input: %d actions written" % ACTIONS.size())
	quit()
