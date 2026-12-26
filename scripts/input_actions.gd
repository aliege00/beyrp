class_name InputActions
extends RefCounted
## Every gameplay action name in one place, so the HUD, the player and the car
## cannot drift apart. The names must also exist in the `InputMap` in
## `project.godot`; `test/test_touch_hud.gd` checks that.

const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const MOVE_FORWARD: StringName = &"move_forward"
const MOVE_BACK: StringName = &"move_back"
const ACCELERATE: StringName = &"accelerate"
const BRAKE: StringName = &"brake"
const HANDBRAKE: StringName = &"handbrake"
const INTERACT: StringName = &"interact"
const SPRINT: StringName = &"sprint"
const JUMP: StringName = &"jump"
const HORN: StringName = &"horn"

## Walking actions. The floating joystick drives the four directions.
const MOVEMENT: Array[StringName] = [MOVE_LEFT, MOVE_RIGHT, MOVE_FORWARD, MOVE_BACK]
## Everything the HUD can hold down. Cleared on a context change, on pause and
## when the app goes to the background.
const ALL: Array[StringName] = [
	MOVE_LEFT,
	MOVE_RIGHT,
	MOVE_FORWARD,
	MOVE_BACK,
	ACCELERATE,
	BRAKE,
	HANDBRAKE,
	INTERACT,
	SPRINT,
	JUMP,
	HORN,
]


## Releases every action, so no thumb can leave an input stuck.
static func release_all() -> void:
	for action: StringName in ALL:
		Input.action_release(action)


## True when every action name exists in the [InputMap].
static func missing_from_map() -> Array[String]:
	var missing: Array[String] = []
	for action: StringName in ALL:
		if not InputMap.has_action(action):
			missing.append(str(action))
	for action: StringName in [SPRINT, JUMP, HORN]:
		if not InputMap.has_action(action):
			missing.append(str(action))
	return missing
