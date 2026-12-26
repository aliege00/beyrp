extends SceneTree
## Prints the VirtualJoystick properties, the input map actions and the two
## touch emulation settings, for the touch diagnosis report.


func _init() -> void:
	print("--- VirtualJoystick properties ---")
	for info: Dictionary in ClassDB.class_get_property_list("VirtualJoystick", true):
		print("%s : %s" % [str(info.get("name", "")), str(info.get("type", ""))])
	print("--- VirtualJoystick base ---")
	var chain: Array[String] = []
	var klass := "VirtualJoystick"
	while klass != "":
		chain.append(klass)
		klass = ClassDB.get_parent_class(klass)
	print(", ".join(chain))
	print("--- InputMap actions ---")
	var names: Array[String] = []
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			names.append(str(action))
	names.sort()
	print(", ".join(names))
	print("--- touch emulation ---")
	for key: String in [
		"input_devices/pointing/emulate_mouse_from_touch",
		"input_devices/pointing/emulate_touch_from_mouse",
		"display/window/stretch/mode",
		"rendering/rendering_method",
	]:
		print("%s = %s" % [key, str(ProjectSettings.get_setting(key))])
	print("--- emulate defaults ---")
	print("OS.has_feature(mobile) = %s" % str(OS.has_feature("mobile")))
	quit(0)
