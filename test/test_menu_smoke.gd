extends GutTest
## Every menu scene runs 120 frames headless without an error.

const MAIN_MENU_SCENE := preload("res://scenes/menu/main_menu.tscn")
const SPLASH_SCENE := preload("res://scenes/splash.tscn")
const OTHER_SCENES: Array[String] = [
	"res://scenes/menu/save_slots.tscn",
	"res://scenes/menu/world_creation.tscn",
	"res://scenes/menu/settings.tscn",
	"res://scenes/menu/customize.tscn",
]
const FRAMES: int = 120


func _run(node: Node) -> void:
	add_child(node)
	for _frame: int in range(FRAMES):
		await get_tree().process_frame


func test_the_splash_runs_120_frames() -> void:
	var splash: SplashScreen = SPLASH_SCENE.instantiate()
	splash._done = true
	await _run(splash)
	assert_true(is_instance_valid(splash), "the splash is still alive")
	splash.queue_free()
	await get_tree().process_frame


func test_the_main_menu_runs_120_frames() -> void:
	var menu: MainMenu3D = MAIN_MENU_SCENE.instantiate()
	await _run(menu)
	assert_true(is_instance_valid(menu), "the menu is still alive")
	assert_not_null(menu.stage.character, "the character is still there")
	menu.queue_free()
	await get_tree().process_frame


func test_every_other_menu_screen_runs_120_frames() -> void:
	for path: String in OTHER_SCENES:
		var screen: Control = load(path).instantiate()
		await _run(screen)
		assert_true(is_instance_valid(screen), "%s is still alive" % path)
		screen.queue_free()
		await get_tree().process_frame
