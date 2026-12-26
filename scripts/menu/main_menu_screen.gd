class_name MainMenuScreen
extends MenuScreen
## The 2D layer of the main menu: the name at the top left and three glitch
## buttons on the right, in the order: customize, settings, play.

const SLOTS_SCENE: String = "res://scenes/menu/save_slots.tscn"
const CUSTOMIZE_SCENE: String = "res://scenes/menu/customize.tscn"
const SETTINGS_SCENE: String = "res://scenes/menu/settings.tscn"
const BUTTON_WIDTH: float = 460.0
const BUTTON_HEIGHT: float = 92.0
const TITLE_BOX := Vector2(560.0, 120.0)


func _ready() -> void:
	back_scene = ""
	draw_background = false
	super()


func build() -> void:
	var title := make_title("BEYRP", 76)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place(title, Vector2.ZERO, TITLE_BOX)
	content.add_child(title)
	var column := VBoxContainer.new()
	column.name = "ButtonColumn"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	column.anchor_left = 1.0
	column.anchor_top = 0.5
	column.anchor_right = 1.0
	column.anchor_bottom = 0.5
	column.offset_left = -BUTTON_WIDTH
	column.offset_right = 0.0
	column.offset_top = -168.0
	column.offset_bottom = 168.0
	content.add_child(column)
	_add_session_error()
	_add_button(column, "KARAKTER ÖZELLEŞTİR", CUSTOMIZE_SCENE)
	_add_button(column, "AYARLAR", SETTINGS_SCENE)
	_add_button(column, "OYNA", SLOTS_SCENE)


## A failed world load comes back here, so the reason is shown on the menu.
func _add_session_error() -> void:
	if GameSession.last_error.is_empty():
		return
	var note := make_label(GameSession.last_error, 22)
	note.name = "SessionError"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.offset_left = 24.0
	note.offset_top = -124.0
	note.offset_right = 664.0
	note.offset_bottom = -32.0
	content.add_child(note)


func _add_button(parent: VBoxContainer, text: String, path: String) -> void:
	var button := GlitchButton.new()
	button.text = text
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	button.pressed.connect(go_to.bind(path))
	parent.add_child(button)
	remember_focus(button)


func _place(control: Control, position: Vector2, size: Vector2) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 0.0
	control.anchor_bottom = 0.0
	control.offset_left = position.x
	control.offset_top = position.y
	control.offset_right = position.x + size.x
	control.offset_bottom = position.y + size.y
