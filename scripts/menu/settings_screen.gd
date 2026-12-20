class_name SettingsScreen
extends MenuScreen
## Settings. The volume and camera sensitivity sliders arrive with the menu
## step; this screen is the place they will live.

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "AYARLAR"
	super()


func build() -> void:
	var column := make_center_column(20)
	column.add_child(make_title(title_text, 52))
	column.add_child(make_label("Ses ve kamera ayarları sonraki adımda geliyor."))
	column.add_child(center(make_back_button()))
