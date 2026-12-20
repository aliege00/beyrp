extends GutTest
## Every menu scene opens, builds buttons, and points at scenes that exist.

const SCREENS: Array[String] = [
	"res://scenes/splash.tscn",
	"res://scenes/menu/main_menu.tscn",
	"res://scenes/menu/save_slots.tscn",
	"res://scenes/menu/world_creation.tscn",
	"res://scenes/menu/settings.tscn",
	"res://scenes/menu/customize.tscn",
]


func test_every_menu_scene_loads() -> void:
	for path: String in SCREENS:
		assert_true(ResourceLoader.exists(path), "%s exists" % path)


func test_every_screen_builds_without_errors() -> void:
	for path: String in SCREENS:
		var screen: MenuScreen = load(path).instantiate()
		add_child_autofree(screen)
		await get_tree().process_frame
		assert_not_null(screen.safe, "%s has a safe area" % path)
		assert_not_null(screen.content, "%s has content" % path)
		if path == "res://scenes/splash.tscn":
			assert_gt(screen.content.get_child_count(), 0, "splash shows a title")


func test_the_main_menu_opens_the_three_flows() -> void:
	var screen: MenuScreen = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var buttons := screen.buttons()
	assert_eq(buttons.size(), 3, "three buttons")
	var texts: Array[String] = []
	for button: Button in buttons:
		texts.append(button.text)
	assert_eq(texts, ["KARAKTER ÖZELLEŞTİR", "AYARLAR", "OYNA"] as Array[String], "order as asked")


func test_the_slot_screen_has_one_button_per_slot_and_a_back_button() -> void:
	var screen: MenuScreen = load("res://scenes/menu/save_slots.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	assert_eq(screen.buttons().size(), SaveManager.SLOT_COUNT + 1, "slots plus back")
	assert_true(ResourceLoader.exists(screen.back_scene), "the back scene exists")


func test_every_back_path_points_at_a_real_scene() -> void:
	for path: String in SCREENS:
		var screen: MenuScreen = load(path).instantiate()
		add_child_autofree(screen)
		await get_tree().process_frame
		if screen.back_scene.is_empty():
			continue
		assert_true(ResourceLoader.exists(screen.back_scene), "%s goes back somewhere real" % path)
		screen.queue_free()
		await get_tree().process_frame


func test_the_transition_reads_the_dev_start_flag() -> void:
	var args := PackedStringArray(["godot", "--headless", "--dev-start"])
	assert_true(SceneTransition.has_arg(args, SceneTransition.DEV_START_FLAG), "flag found")
	assert_false(
		SceneTransition.has_arg(PackedStringArray(["godot"]), SceneTransition.DEV_START_FLAG),
		"no flag, no skip"
	)


func test_save_paths_stay_inside_the_save_folder() -> void:
	for index: int in range(SaveManager.SLOT_COUNT):
		assert_true(SaveManager.slot_path(index).begins_with(SaveManager.SAVE_DIR), "slot path")
	assert_false(SaveManager.is_valid_slot(SaveManager.SLOT_COUNT), "no slot past the last one")
