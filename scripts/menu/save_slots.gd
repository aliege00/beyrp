class_name SaveSlotsScreen
extends MenuScreen
## The three save slots. The empty and full states, the summary and delete
## arrive with the save step; for now every slot opens world creation.

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
const WORLD_CREATION_SCENE: String = "res://scenes/menu/world_creation.tscn"


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "KAYITLAR"
	super()


func build() -> void:
	var column := make_center_column(20)
	column.add_child(make_title(title_text))
	for index: int in range(SaveManager.SLOT_COUNT):
		var button := make_button("SLOT %d" % (index + 1))
		button.name = "Slot%d" % (index + 1)
		button.pressed.connect(_open_slot.bind(index))
		column.add_child(center(button))
	column.add_child(center(make_back_button()))


func _open_slot(index: int) -> void:
	SaveManager.pending_slot = index
	go_to(WORLD_CREATION_SCENE)
