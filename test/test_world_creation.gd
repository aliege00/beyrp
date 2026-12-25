extends GutTest
## World creation: the options live in a resource, the form values validate,
## and creating a world writes the picked slot.

const SCREEN_SCENE := preload("res://scenes/menu/world_creation.tscn")
const OPTIONS := preload("res://resources/world_options.tres")
const TEST_DIR: String = "user://test_world_saves"


func before_each() -> void:
	SaveManager.save_dir = TEST_DIR
	_wipe()
	SaveManager.ensure_dir()
	SaveManager.pending_slot = 0
	SaveManager.active_slot = -1


func after_each() -> void:
	_wipe()
	SaveManager.save_dir = SaveManager.SAVE_DIR
	SaveManager.pending_slot = -1
	SaveManager.active_slot = -1


func _wipe() -> void:
	var folder := DirAccess.open(TEST_DIR)
	if folder == null:
		return
	for file: String in folder.get_files():
		folder.remove(file)
	DirAccess.remove_absolute(TEST_DIR)


func _screen() -> WorldCreationScreen:
	var screen: WorldCreationScreen = SCREEN_SCENE.instantiate()
	add_child_autofree(screen)
	return screen


func _good_values() -> Dictionary:
	return {
		"world_name": "Liman",
		"difficulty": "Normal",
		"police_level": 2,
		"weapons": ["pistol"],
		"home": OPTIONS.home_ids[0],
		"car": OPTIONS.car_ids[0],
		"job": OPTIONS.job_ids[0],
		"marital_status": OPTIONS.marital_statuses[0],
	}


func test_the_resource_offers_three_to_five_options_each() -> void:
	var lists: Array = [
		OPTIONS.difficulties,
		OPTIONS.weapon_ids,
		OPTIONS.home_ids,
		OPTIONS.car_ids,
		OPTIONS.job_ids,
	]
	for list: Array in lists:
		assert_true(list.size() >= 3 and list.size() <= 5, "three to five choices")
	assert_eq(OPTIONS.marital_statuses, ["Evli", "Bekar"] as Array[String], "two choices")
	assert_eq(OPTIONS.police_level_min, 0, "police level 0 exists")
	assert_eq(OPTIONS.police_level_max, 5, "police level 5 exists")


func test_a_good_form_passes_validation() -> void:
	assert_eq(WorldCreationScreen.validate_values(_good_values(), OPTIONS), "", "no error")


func test_bad_values_are_refused() -> void:
	var empty_name := _good_values()
	empty_name["world_name"] = "   "
	assert_ne(WorldCreationScreen.validate_values(empty_name, OPTIONS), "", "empty name refused")
	var long_name := _good_values()
	long_name["world_name"] = "a".repeat(OPTIONS.max_name_length + 1)
	assert_ne(WorldCreationScreen.validate_values(long_name, OPTIONS), "", "long name refused")
	var bad_police := _good_values()
	bad_police["police_level"] = 9
	assert_ne(WorldCreationScreen.validate_values(bad_police, OPTIONS), "", "bad police refused")
	var bad_car := _good_values()
	bad_car["car"] = "ucan_hali"
	assert_ne(WorldCreationScreen.validate_values(bad_car, OPTIONS), "", "unknown car refused")
	var bad_weapon := _good_values()
	bad_weapon["weapons"] = ["lazer"]
	assert_ne(
		WorldCreationScreen.validate_values(bad_weapon, OPTIONS), "", "unknown weapon refused"
	)


func test_the_screen_builds_every_field_and_the_police_levels() -> void:
	var screen := _screen()
	await get_tree().process_frame
	assert_not_null(screen.name_edit, "there is a name box")
	assert_eq(screen.name_edit.max_length, OPTIONS.max_name_length, "the name is capped")
	assert_eq(screen.police_option.item_count, 6, "police levels 0 to 5")
	assert_eq(screen.weapon_checks.size(), OPTIONS.weapon_ids.size(), "one check per weapon")
	assert_not_null(screen.message, "there is a message line")


func test_creating_a_world_writes_the_slot() -> void:
	var screen := _screen()
	await get_tree().process_frame
	screen.name_edit.text = "Liman"
	screen.difficulty_option.selected = 1
	screen.police_option.selected = 3
	screen.weapon_checks[0].button_pressed = true
	assert_true(screen.create_world(), "the world is saved")
	var saved := SaveManager.load_slot(0)
	assert_eq(saved.get("world_name"), "Liman", "the name is in the save")
	assert_eq(saved.get("difficulty"), "Normal", "the difficulty is in the save")
	assert_eq(int(saved.get("police_level", -1)), 3, "the police level is in the save")
	assert_eq(saved.get("weapons"), ["pistol"] as Array, "the weapon ids are in the save")
	assert_eq(saved.get("home"), OPTIONS.home_ids[0], "the home is in the save")
	assert_eq(saved.get("car"), OPTIONS.car_ids[0], "the car is in the save")
	assert_eq(screen.message.text, WorldCreationScreen.TEXT_SAVED, "the screen says it saved")
	assert_true(SaveManager.enter_slot(0), "the new world can be entered")
	assert_eq(SaveManager.active_slot, 0, "the new world is the running one")


func test_an_empty_name_does_not_write_a_slot() -> void:
	var screen := _screen()
	await get_tree().process_frame
	screen.name_edit.text = "  "
	assert_false(screen.create_world(), "the create is refused")
	assert_false(SaveManager.has_save(0), "no file is written")
	assert_ne(screen.message.text, "", "the screen says why")
