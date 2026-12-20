extends GutTest
## Menu layout: every visible button stays on the screen and inside the safe
## area on the phone shapes the owner asked about.

const MAIN_MENU_SCENE := preload("res://scenes/menu/main_menu.tscn")
const SCREENS: Array[String] = [
	"res://scenes/menu/save_slots.tscn",
	"res://scenes/menu/world_creation.tscn",
	"res://scenes/menu/settings.tscn",
	"res://scenes/menu/customize.tscn",
]
const SIZES: Array[Vector2] = [
	Vector2(2400.0, 1080.0),
	Vector2(1920.0, 1080.0),
	Vector2(1280.0, 720.0),
	Vector2(1080.0, 2400.0),
]
const MIN_TOUCH: float = 44.0


func test_every_menu_button_stays_on_the_screen() -> void:
	for path: String in SCREENS:
		for size: Vector2 in SIZES:
			var screen: MenuScreen = load(path).instantiate()
			add_child_autofree(screen)
			await get_tree().process_frame
			screen.size = size
			await get_tree().process_frame
			await get_tree().process_frame
			var screen_rect := screen.get_global_rect()
			var safe_rect := screen.safe.get_global_rect()
			var checked := 0
			for button: Button in screen.buttons():
				if not button.is_visible_in_tree():
					continue
				if _inside_a_scroll(button, screen):
					# The form scrolls; the scroll frame is checked on its own below.
					continue
				checked += 1
				var rect := button.get_global_rect()
				assert_true(
					screen_rect.encloses(rect),
					"%s button %s stays on screen at %s" % [path, button.name, size]
				)
				assert_true(
					safe_rect.encloses(rect),
					"%s button %s stays in the safe area at %s" % [path, button.name, size]
				)
				assert_gte(rect.size.y, MIN_TOUCH, "touch target height at %s" % size)
			assert_gt(checked, 0, "%s has visible buttons at %s" % [path, size])
			screen.queue_free()
			await get_tree().process_frame


func test_the_world_form_scrolls_inside_the_safe_area() -> void:
	var screen: MenuScreen = load("res://scenes/menu/world_creation.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.size = Vector2(1280.0, 720.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll := screen.content.find_child("FormScroll", true, false) as ScrollContainer
	assert_not_null(scroll, "the form has a scroll frame")
	assert_true(
		screen.safe.get_global_rect().encloses(scroll.get_global_rect()),
		"the scroll frame stays in the safe area"
	)
	assert_gte(scroll.get_global_rect().size.y, 200.0, "the form keeps a usable height")


func _inside_a_scroll(control: Control, screen: Control) -> bool:
	var node := control.get_parent()
	while node != null and node != screen:
		if node is ScrollContainer:
			return true
		node = node.get_parent()
	return false


func test_the_main_menu_buttons_stay_on_the_screen() -> void:
	for size: Vector2 in SIZES:
		var root: MainMenu3D = MAIN_MENU_SCENE.instantiate()
		add_child_autofree(root)
		await get_tree().process_frame
		root.ui.size = size
		await get_tree().process_frame
		await get_tree().process_frame
		var screen_rect := root.ui.get_global_rect()
		var safe_rect := root.ui.safe.get_global_rect()
		for button: Button in root.ui.buttons():
			var rect := button.get_global_rect()
			assert_true(screen_rect.encloses(rect), "main menu button stays on screen at %s" % size)
			assert_true(
				safe_rect.encloses(rect), "main menu button stays in the safe area at %s" % size
			)
			assert_gte(rect.size.y, MIN_TOUCH, "touch target height at %s" % size)
		root.queue_free()
		await get_tree().process_frame
