class_name MainMenuScreen
extends MenuScreen
## The main menu. Three big buttons on the right: customize the character,
## settings, and play. The 3D background and the glitch buttons arrive with the
## menu art step.

const SLOTS_SCENE: String = "res://scenes/menu/save_slots.tscn"
const CUSTOMIZE_SCENE: String = "res://scenes/menu/customize.tscn"
const SETTINGS_SCENE: String = "res://scenes/menu/settings.tscn"
const BUTTON_WIDTH: float = 440.0


func _ready() -> void:
	back_scene = ""
	super()


func build() -> void:
	var column := make_center_column(26)
	column.add_child(make_title("BEYRP"))
	column.add_child(center(_open_button("KARAKTER ÖZELLEŞTİR", CUSTOMIZE_SCENE), BUTTON_WIDTH))
	column.add_child(center(_open_button("AYARLAR", SETTINGS_SCENE), BUTTON_WIDTH))
	column.add_child(center(_open_button("OYNA", SLOTS_SCENE), BUTTON_WIDTH))


func _open_button(text: String, path: String) -> Button:
	var button := make_button(text, Vector2(BUTTON_WIDTH, 84.0))
	button.pressed.connect(go_to.bind(path))
	return button
