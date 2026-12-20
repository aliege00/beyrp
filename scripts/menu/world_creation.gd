class_name WorldCreationScreen
extends MenuScreen
## World creation. The option lists come from `resources/world_options.tres`
## in the world creation step; this screen is the scaffolding of the flow.

const SLOTS_SCENE: String = "res://scenes/menu/save_slots.tscn"


func _ready() -> void:
	back_scene = SLOTS_SCENE
	title_text = "DÜNYA OLUŞTUR"
	super()


func build() -> void:
	var column := make_center_column(20)
	column.add_child(make_title(title_text, 52))
	column.add_child(make_label("Dünya seçenekleri sonraki adımda geliyor."))
	column.add_child(center(make_back_button()))
