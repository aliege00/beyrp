extends GutTest
## SaveManager: save, load, overwrite, delete, broken files and slot limits.

const TEST_DIR: String = "user://test_saves"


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


func _sample() -> Dictionary:
	return {"world_name": "Liman", "difficulty": "Zor", "weapons": ["pistol"]}


func test_a_new_save_round_trips() -> void:
	assert_true(SaveManager.save_slot(0, _sample()), "the save is written")
	assert_true(SaveManager.has_save(0), "the file is there")
	var loaded := SaveManager.load_slot(0)
	assert_eq(loaded.get("world_name"), "Liman", "the world name came back")
	assert_eq(loaded.get("difficulty"), "Zor", "the difficulty came back")
	assert_eq(loaded.get("version"), SaveManager.SAVE_VERSION, "the version stamp is written")
	assert_gt(int(loaded.get("created_at", 0)), 0, "the creation time is written")
	assert_false(FileAccess.file_exists(SaveManager.temp_path(0)), "no temporary file is left")


func test_an_empty_slot_reads_as_empty() -> void:
	assert_false(SaveManager.has_save(2), "nothing is there")
	assert_eq(SaveManager.load_slot(2), {}, "an empty slot loads as an empty dictionary")
	var slots := SaveManager.list_slots()
	assert_eq(slots.size(), SaveManager.SLOT_COUNT, "three slots")
	assert_eq(slots[2]["state"], SaveManager.STATE_EMPTY, "the third slot is empty")


func test_a_second_save_replaces_the_first() -> void:
	assert_true(SaveManager.save_slot(1, _sample()), "first write")
	var second := {"world_name": "Merkez", "difficulty": "Kolay"}
	assert_true(SaveManager.save_slot(1, second), "second write")
	assert_eq(SaveManager.load_slot(1).get("world_name"), "Merkez", "the new save wins")
	assert_eq(SaveManager.list_slots()[1]["state"], SaveManager.STATE_FULL, "the slot is full")


func test_delete_removes_the_file() -> void:
	SaveManager.save_slot(0, _sample())
	assert_true(SaveManager.delete_slot(0), "the delete works")
	assert_false(SaveManager.has_save(0), "the file is gone")
	assert_false(SaveManager.delete_slot(0), "a second delete has nothing to do")


func test_a_broken_file_does_not_crash_and_can_be_deleted() -> void:
	var file := FileAccess.open(SaveManager.slot_path(0), FileAccess.WRITE)
	file.store_string("{ this is not json")
	file.close()
	assert_eq(SaveManager.load_slot(0), {}, "a broken save loads as empty")
	assert_true(SaveManager.is_corrupt(0), "it is reported as corrupt")
	assert_eq(SaveManager.list_slots()[0]["state"], SaveManager.STATE_CORRUPT, "list says corrupt")
	assert_true(SaveManager.delete_slot(0), "a broken file can be deleted")
	assert_false(SaveManager.has_save(0), "the broken file is gone")


func test_an_unknown_version_is_not_loaded() -> void:
	var file := FileAccess.open(SaveManager.slot_path(1), FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 99, "world_name": "Gelecek"}))
	file.close()
	assert_eq(SaveManager.load_slot(1), {}, "a newer version is refused")
	assert_true(SaveManager.is_corrupt(1), "it is treated as corrupt")


func test_slot_limits_are_checked() -> void:
	assert_false(SaveManager.save_slot(-1, _sample()), "no slot below zero")
	assert_false(SaveManager.save_slot(SaveManager.SLOT_COUNT, _sample()), "no slot past the last")
	assert_false(SaveManager.delete_slot(SaveManager.SLOT_COUNT), "no delete past the last")
	assert_false(SaveManager.has_save(-1), "no file below zero")
	assert_true(SaveManager.slot_path(0).begins_with(TEST_DIR), "paths stay in the save folder")
