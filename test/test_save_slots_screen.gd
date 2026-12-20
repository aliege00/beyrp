extends GutTest
## The slot screen shows a summary for a full slot, says that entering the game
## comes later, asks before a delete, and survives a broken file.

const SLOT_SCENE := preload("res://scenes/menu/save_slots.tscn")
const TEST_DIR: String = "user://test_saves_screen"


func before_each() -> void:
	SaveManager.save_dir = TEST_DIR
	_wipe()
	SaveManager.ensure_dir()


func after_each() -> void:
	_wipe()
	SaveManager.save_dir = SaveManager.SAVE_DIR


func _wipe() -> void:
	var folder := DirAccess.open(TEST_DIR)
	if folder == null:
		return
	for file: String in folder.get_files():
		folder.remove(file)
	DirAccess.remove_absolute(TEST_DIR)


func _screen() -> SaveSlotsScreen:
	var screen: SaveSlotsScreen = SLOT_SCENE.instantiate()
	add_child_autofree(screen)
	return screen


func test_a_full_slot_shows_the_summary_and_the_later_message() -> void:
	SaveManager.save_slot(0, {"world_name": "Liman", "difficulty": "Zor"})
	var screen := _screen()
	await get_tree().process_frame
	assert_string_contains(screen.slot_buttons()[0].text, "Liman", "the world name is shown")
	assert_string_contains(screen.slot_buttons()[0].text, "Zor", "the difficulty is shown")
	assert_true(screen.delete_buttons()[0].visible, "a full slot can be deleted")
	assert_false(screen.delete_buttons()[1].visible, "an empty slot has no delete button")
	screen._open_slot(0)
	assert_eq(screen.message(), SaveSlotsScreen.TEXT_ENTER_LATER, "the later message shows")


func test_delete_asks_first_then_removes() -> void:
	SaveManager.save_slot(1, {"world_name": "Merkez"})
	var screen := _screen()
	await get_tree().process_frame
	screen._ask_delete(1)
	assert_true(screen.is_confirm_visible(), "the question is shown")
	assert_true(SaveManager.has_save(1), "nothing is deleted before the yes")
	screen._cancel_delete()
	assert_false(screen.is_confirm_visible(), "cancel closes the question")
	assert_true(SaveManager.has_save(1), "cancel keeps the save")
	screen._ask_delete(1)
	screen._confirm_delete()
	assert_false(SaveManager.has_save(1), "the yes deletes the save")
	assert_string_contains(screen.slot_buttons()[1].text, "BOŞ", "the slot is empty again")


func test_a_broken_file_is_shown_and_can_be_deleted() -> void:
	var file := FileAccess.open(SaveManager.slot_path(2), FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	var screen := _screen()
	await get_tree().process_frame
	assert_string_contains(screen.slot_buttons()[2].text, "BOZUK", "the slot says it is broken")
	screen._open_slot(2)
	assert_eq(screen.message(), SaveSlotsScreen.TEXT_CORRUPT_HINT, "the hint shows")
	screen._ask_delete(2)
	screen._confirm_delete()
	assert_false(SaveManager.has_save(2), "the broken file is gone")
	assert_string_contains(screen.slot_buttons()[2].text, "BOŞ", "the slot is empty again")
