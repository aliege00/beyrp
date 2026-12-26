class_name TouchDebugOverlay
extends CanvasLayer
## Shows every finger on screen with its index, the name of the Control under it
## and the live action values. It is a diagnosis tool for the touch problem:
## four fingers open and close it, the developer menu (F10) has a button, and it
## is part of the frame, so F12 and the four-finger screenshot include it.
##
## The overlay never takes input: every control in it is MOUSE_FILTER_IGNORE, so
## it cannot be the reason a button stops working.

const LAYER: int = 60
const FINGERS_TO_TOGGLE: int = 4
const FONT_SIZE: int = 18
const DOT_RADIUS: float = 46.0

var _root: Control
var _report: Label
var _touches: Dictionary = {}
var _seen: Dictionary = {}
var _open: bool = false


func _ready() -> void:
	add_to_group(&"touch_debug")
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "Overlay"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.draw.connect(_draw_touches)
	_report = Label.new()
	_report.name = "Report"
	_report.position = Vector2(12.0, 12.0)
	_report.size = Vector2(640.0, 560.0)
	_report.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_report.add_theme_font_size_override("font_size", FONT_SIZE)
	_report.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	_report.add_theme_color_override("font_outline_color", Color.BLACK)
	_report.add_theme_constant_override("outline_size", 6)
	_root.add_child(_report)
	visible = false
	set_process(false)


## Opens or closes the overlay. Returns the new state.
func toggle() -> bool:
	set_open(not _open)
	return _open


func set_open(open_now: bool) -> void:
	_open = open_now
	visible = open_now
	set_process(open_now)
	if open_now:
		_report.text = "DOKUNMA TEŞHİSİ"
		_root.queue_redraw()


func is_open() -> bool:
	return _open


## Names of the controls under [param point], for the report and the tests.
func controls_under(point: Vector2) -> Array[String]:
	var names: Array[String] = []
	for node: Node in get_tree().root.find_children("*", "Control", true, false):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if control.get_global_rect().has_point(point):
			names.append("%s (%s)" % [control.name, control.get_class()])
	return names


## The report text, for the tests.
func report_text() -> String:
	return _report.text if _report != null else ""


## Finger positions by index, for the tests.
func touch_points() -> Dictionary:
	return _touches.duplicate()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
			_seen[touch.index] = true
		else:
			_touches.erase(touch.index)
		if _seen.size() >= FINGERS_TO_TOGGLE:
			_seen.clear()
			toggle()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _touches.has(drag.index):
			_touches[drag.index] = drag.position


func _process(_delta: float) -> void:
	_root.queue_redraw()
	_report.text = _build_report()


func _build_report() -> String:
	var lines := PackedStringArray(["DOKUNMA TEŞHİSİ  (%d parmak)" % _touches.size()])
	for index: int in _touches.keys():
		var point: Vector2 = _touches[index]
		var under := controls_under(point)
		(
			lines
			. append(
				(
					"#%d  %d,%d  ->  %s"
					% [
						index,
						int(point.x),
						int(point.y),
						" | ".join(under) if not under.is_empty() else "HUD YOK (kamera/dünya)",
					]
				)
			)
		)
	var move := Input.get_vector(
		InputActions.MOVE_LEFT,
		InputActions.MOVE_RIGHT,
		InputActions.MOVE_FORWARD,
		InputActions.MOVE_BACK
	)
	lines.append("")
	lines.append("hareket x %.2f  y %.2f" % [move.x, move.y])
	(
		lines
		. append(
			(
				"gaz %.2f  fren %.2f  el freni %s  bin %.2f"
				% [
					Input.get_action_strength(InputActions.ACCELERATE),
					Input.get_action_strength(InputActions.BRAKE),
					"açık" if Input.is_action_pressed(InputActions.HANDBRAKE) else "kapalı",
					Input.get_action_strength(InputActions.INTERACT),
				]
			)
		)
	)
	var camera := get_viewport().get_camera_3d()
	var rig := get_tree().get_first_node_in_group("camera_rig")
	var yaw := 0.0
	if rig != null and rig.has_method("turn_by"):
		yaw = float(rig.get("yaw_deg"))
	lines.append("kamera %.1f°  camera3d %s" % [yaw, "var" if camera != null else "yok"])
	lines.append("emulate_mouse_from_touch: %s" % str(Input.is_emulating_mouse_from_touch()))
	return "\n".join(lines)


func _draw_touches() -> void:
	for index: int in _touches.keys():
		var point: Vector2 = _touches[index]
		_root.draw_arc(point, DOT_RADIUS, 0.0, TAU, 48, Color(0.2, 0.9, 1.0, 0.9), 4.0)
		_root.draw_arc(point, 6.0, 0.0, TAU, 16, Color(1.0, 0.9, 0.2, 0.95), 3.0)
		_root.draw_string(
			ThemeDB.fallback_font,
			point + Vector2(DOT_RADIUS * 0.65, -DOT_RADIUS * 0.65),
			str(index),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			26,
			Color(1.0, 0.95, 0.4)
		)
