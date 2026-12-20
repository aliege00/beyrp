class_name CustomizeScreen
extends MenuScreen
## Character customization placeholder.

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "KARAKTER ÖZELLEŞTİR"
	super()


func build() -> void:
	var column := make_center_column(20)
	column.add_child(make_title(title_text, 52))
	column.add_child(make_label("YAKINDA"))
	column.add_child(center(make_back_button()))
