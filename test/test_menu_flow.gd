extends GutTest
## Every menu scene opens, builds buttons, and points at scenes that exist.

const MAIN_MENU_SCENE := preload("res://scenes/menu/main_menu.tscn")
const SCREENS: Array[String] = [
	"res://scenes/splash.tscn",
	"res://scenes/menu/save_slots.tscn",
	"res://scenes/menu/world_creation.tscn",
	"res://scenes/menu/settings.tscn",
	"res://scenes/menu/customize.tscn",
]


func test_every_menu_scene_loads() -> void:
	for path: String in SCREENS:
		assert_true(ResourceLoader.exists(path), "%s exists" % path)
	assert_true(ResourceLoader.exists("res://scenes/menu/main_menu.tscn"), "the main menu exists")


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
	var root: MainMenu3D = MAIN_MENU_SCENE.instantiate()
	add_child_autofree(root)
	await get_tree().process_frame
	var buttons := root.ui.buttons()
	assert_eq(buttons.size(), 3, "three buttons")
	var texts: Array[String] = []
	for button: Button in buttons:
		texts.append(button.text)
	assert_eq(texts, ["KARAKTER ÖZELLEŞTİR", "AYARLAR", "OYNA"] as Array[String], "order as asked")
	for button: Button in buttons:
		assert_true(button is GlitchButton, "every main menu button is a glitch button")


func test_the_main_menu_has_a_lit_stage_and_a_character() -> void:
	var root: MainMenu3D = MAIN_MENU_SCENE.instantiate()
	add_child_autofree(root)
	await get_tree().process_frame
	assert_not_null(root.stage, "the stage exists")
	assert_not_null(root.stage.character, "the character stands on the stage")
	assert_not_null(root.camera, "the menu has a camera")
	assert_gt(MenuStage.HOLES.size(), 0, "the wall has holes")
	var lights := root.stage.get_children().filter(func(node: Node) -> bool: return node is Light3D)
	assert_true(lights.size() >= 1 and lights.size() <= 3, "two or three lights at most")
	var shadows := 0
	for light: Node in lights:
		if (light as Light3D).shadow_enabled:
			shadows += 1
	assert_true(shadows <= 1, "at most one light casts a shadow")


func test_the_slot_screen_has_one_button_per_slot_and_a_back_button() -> void:
	var screen: SaveSlotsScreen = load("res://scenes/menu/save_slots.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	assert_eq(screen.slot_buttons().size(), SaveManager.SLOT_COUNT, "one button per slot")
	assert_not_null(screen.content.find_child("Back", true, false), "a back button exists")
	assert_true(ResourceLoader.exists(screen.back_scene), "the back scene exists")


func test_the_settings_screen_writes_the_sliders_into_settings() -> void:
	var screen: SettingsScreen = load("res://scenes/menu/settings.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	assert_eq(screen.sliders().size(), 6, "volumes, camera, HUD size and HUD opacity")
	var before := Settings.camera_sensitivity
	screen.sliders()[3].value = 1.7
	assert_almost_eq(Settings.camera_sensitivity, 1.7, 0.001, "the slider writes the setting")
	Settings.set_camera_sensitivity(before)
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
