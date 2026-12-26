class_name HudButton
extends Control
## One big HUD button that tracks its own finger.
##
## It reads touch events itself instead of going through the Control focus
## chain, so two buttons and the joystick can be held at the same time. A press
## sets an action state (or emits [signal tapped]) and shows a quick glow and a
## 6 % enlarge; the release clears the action. Haptics are one short buzz when
## the setting allows it.

signal tapped

const GLOW_SECONDS: float = 0.18
const PRESS_SCALE: float = 1.06
const CORNER: float = 18.0
const HAPTIC_MS: int = 22

## Text on the face.
@export var text: String = ""
## Action held while the button is down. Empty for a button with only a signal.
@export var action: StringName = &""
## True: the action stays pressed until the finger lifts. False: it is a tap.
@export var hold: bool = true
## Tint of the panel.
@export var tint: Color = Color(0.05, 0.07, 0.1, 0.72)
## Tint of the border.
@export var border: Color = Color(0.5, 0.62, 0.72, 0.85)

var _index: int = -1
var _glow: float = 0.0
var _label: Label
var _owner_hud: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_owner_hud = get_parent()
	pivot_offset = size * 0.5
	_label = Label.new()
	_label.text = text
	_label.name = "Text"
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	set_process(true)


## True while the finger is down on this button.
func is_held() -> bool:
	return _index >= 0


## The finger index, or -1.
func touch_index() -> int:
	return _index


## Label font size, so a big button reads from a distance.
func set_text_size(pixels: int) -> void:
	if _label != null:
		_label.add_theme_font_size_override("font_size", pixels)


func set_text(new_text: String) -> void:
	text = new_text
	if _label != null:
		_label.text = new_text


func _process(delta: float) -> void:
	if _glow > 0.0:
		_glow = maxf(_glow - delta / GLOW_SECONDS, 0.0)
		queue_redraw()
	if _label != null and pivot_offset != size * 0.5:
		pivot_offset = size * 0.5


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _index < 0 and get_global_rect().has_point(touch.position):
				_press(touch.index)
		elif touch.index == _index:
			_release()
		return
	if event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _index:
		if not get_global_rect().grow(64.0).has_point((event as InputEventScreenDrag).position):
			_release()


func _press(index: int) -> void:
	_index = index
	_glow = 1.0
	scale = Vector2.ONE * PRESS_SCALE
	if not action.is_empty():
		Input.action_press(action)
	if Settings.hud_haptics:
		Input.vibrate_handheld(HAPTIC_MS)
	queue_redraw()
	tapped.emit()


func _release() -> void:
	_index = -1
	scale = Vector2.ONE
	if not action.is_empty():
		Input.action_release(action)
	queue_redraw()


## Releases the finger without a signal. Called on a mode change and on pause.
func cancel() -> void:
	if _index >= 0:
		_release()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(CORNER))
	draw_style_box(style, box)
	if _glow > 0.0:
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(0.4, 0.9, 1.0, 0.22 * _glow)
		glow.set_corner_radius_all(int(CORNER))
		draw_style_box(glow, box)
