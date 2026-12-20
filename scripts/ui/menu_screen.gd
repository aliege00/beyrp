class_name MenuScreen
extends Control
## Base class for a full-screen menu.
##
## It builds a dark background, a [SafeAreaContainer] that keeps the content
## away from notches, and a content node for the subclass. Every child uses
## anchors or a container. Buttons are large enough for a thumb, and every
## button takes keyboard and gamepad focus, so the menus work without touch.

const TITLE_FONT_SIZE: int = 60
const BUTTON_FONT_SIZE: int = 30
const LABEL_FONT_SIZE: int = 24
const BUTTON_SIZE := Vector2(320.0, 76.0)
const BACK_SIZE := Vector2(180.0, 64.0)

## Length of the fade-in when a screen opens, in seconds.
const INTRO_SECONDS: float = 0.32

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_PANEL := Color(0.08, 0.09, 0.12)
const COLOR_BORDER := Color(0.35, 0.4, 0.5)

## Path the back button opens. Empty means the screen has no back button.
@export var back_scene: String = ""
## Title drawn by [method make_title]. Kept for the layout tests.
@export var title_text: String = ""
## Draw the dark background. A 3D menu turns it off to show the set behind.
@export var draw_background: bool = true

var safe: SafeAreaContainer
var content: Control
var _first_focus: Control = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if draw_background:
		var background := ColorRect.new()
		background.name = "Background"
		background.color = Color(0.03, 0.03, 0.045)
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(background)
	safe = SafeAreaContainer.new()
	safe.name = "SafeArea"
	add_child(safe)
	content = Control.new()
	content.name = "Content"
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.add_child(content)
	build()
	_play_intro()
	if _first_focus != null:
		_first_focus.grab_focus.call_deferred()


## Subclasses build their widgets here.
func build() -> void:
	pass


## Fades the whole content in once. One tween, no per-widget work.
func _play_intro() -> void:
	if content == null:
		return
	content.modulate.a = 0.0
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(content, "modulate:a", 1.0, INTRO_SECONDS)


## All buttons under [member content], in tree order. Used by the layout tests.
func buttons() -> Array[Button]:
	var found: Array[Button] = []
	_collect_buttons(content, found)
	return found


## Opens [param path] with the shared scene transition.
func go_to(path: String) -> void:
	SceneTransition.change_scene(path)


## Makes [param control] the first thing with focus when the screen opens.
func remember_focus(control: Control) -> void:
	if _first_focus == null:
		_first_focus = control


func make_title(text: String, font_size: int = TITLE_FONT_SIZE) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", MenuFonts.display())
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	return label


func make_label(text: String, font_size: int = LABEL_FONT_SIZE) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", COLOR_DIM)
	return label


## A focusable button with a big touch target.
func make_button(text: String, min_size: Vector2 = BUTTON_SIZE) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	button.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0))
	button.add_theme_stylebox_override("normal", _panel(COLOR_PANEL, COLOR_BORDER))
	button.add_theme_stylebox_override("hover", _panel(Color(0.16, 0.18, 0.24), COLOR_TEXT))
	button.add_theme_stylebox_override("pressed", _panel(Color(0.24, 0.28, 0.34), COLOR_TEXT))
	button.add_theme_stylebox_override("focus", _focus_panel())
	if _first_focus == null:
		_first_focus = button
	return button


## The back button of [member back_scene], wired and ready to add.
func make_back_button() -> Button:
	var button := make_button("GERİ", BACK_SIZE)
	button.name = "Back"
	if not back_scene.is_empty():
		button.pressed.connect(go_to.bind(back_scene))
	return button


## A full-rect column that centres its children on both axes.
func make_center_column(separation: int = 18) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", separation)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(column)
	return column


## A full-rect column that keeps its children at the start.
func make_top_column(separation: int = 18) -> VBoxContainer:
	var column := make_center_column(separation)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	return column


## Centres a single control with a fixed width on the horizontal axis.
func center(control: Control, width: float = BUTTON_SIZE.x) -> CenterContainer:
	var row := CenterContainer.new()
	row.custom_minimum_size = Vector2(0.0, control.custom_minimum_size.y)
	row.add_child(control)
	control.custom_minimum_size.x = width
	return row


func _collect_buttons(node: Node, found: Array[Button]) -> void:
	for child: Node in node.get_children():
		if child is Button:
			found.append(child as Button)
		_collect_buttons(child, found)


func _panel(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style


func _focus_panel() -> StyleBoxFlat:
	var style := _panel(Color(0.14, 0.16, 0.2), Color(1.0, 0.85, 0.3))
	style.set_border_width_all(4)
	return style
