extends Node
## Loads the real main scene and drives the debug panel headlessly.
##   godot --headless --path . tools/probe_hud.tscn

const MAIN := preload("res://scenes/main.tscn")


func _ready() -> void:
	var main := MAIN.instantiate() as Node3D
	add_child(main)
	for _i: int in range(30):
		await get_tree().process_frame
	var panel := main.get_node("DebugPanel") as DebugPanel
	print("PROBE hud: shown at start=%s" % panel.is_shown())
	var press := InputEventAction.new()
	press.action = "toggle_debug"
	press.pressed = true
	Input.parse_input_event(press)
	for _i: int in range(20):
		await get_tree().process_frame
	print("PROBE hud: shown after F3=%s" % panel.is_shown())
	print("PROBE hud text:\n%s" % panel.text())
	var release := InputEventAction.new()
	release.action = "toggle_debug"
	Input.parse_input_event(release)
	get_tree().quit()
