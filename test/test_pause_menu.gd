extends GutTest
## PauseMenu: the thumb-sized pause button, the four menu entries, the save on
## pause and the leave confirmation.

const PAUSE_MENU_SCRIPT: Script = preload("res://scripts/pause_menu.gd")


func after_each() -> void:
	get_tree().paused = false
	GameSession.stop()


func _menu() -> PauseMenu:
	var menu: PauseMenu = PAUSE_MENU_SCRIPT.new()
	add_child_autofree(menu)
	return menu


func test_the_pause_button_sits_inside_the_safe_area() -> void:
	var menu := _menu()
	await get_tree().process_frame
	assert_not_null(menu.pause_button(), "there is a pause button")
	var rect := menu.pause_button_rect()
	var safe := SafeArea.canvas_rect(Vector2(1280.0, 720.0))
	assert_true(safe.encloses(rect), "the button is inside the safe area")
	assert_gte(rect.size.x, 44.0, "the button is wide enough for a thumb")
	assert_gte(rect.size.y, 44.0, "the button is tall enough for a thumb")


func test_pausing_opens_the_menu_and_stops_the_tree() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.pause()
	assert_true(menu.is_paused(), "the menu is open")
	assert_true(menu.is_tree_paused(), "the game is paused")
	menu.resume()
	assert_false(menu.is_paused(), "the menu is closed")
	assert_false(menu.is_tree_paused(), "the game runs again")


func test_the_menu_has_the_four_entries() -> void:
	var menu := _menu()
	await get_tree().process_frame
	var texts: Array[String] = []
	for button: Button in menu.menu_buttons():
		assert_not_null(button, "every entry exists")
		texts.append(button.text)
	assert_eq(texts, ["Devam", "Ayarlar", "Kaydet", "Ana menüye dön"] as Array[String], "as asked")


func test_a_failed_save_says_so_and_does_not_crash() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.pause()
	assert_false(menu.save_now(), "a session with no slot cannot save")
	assert_eq(menu.status_text(), PauseMenu.TEXT_SAVE_FAILED, "the player is told")


func test_leaving_for_the_main_menu_asks_first() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.pause()
	menu.ask_main_menu()
	var confirm := menu.find_child("ConfirmPanel", true, false) as PanelContainer
	assert_not_null(confirm, "the confirm panel exists")
	assert_true(confirm.visible, "the question is shown")
	menu.cancel_main_menu()
	assert_false(confirm.visible, "cancel closes the question")


func test_the_settings_panel_opens_and_closes() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.pause()
	menu.open_settings()
	var panel := menu.find_child("SettingsPanel", true, false) as PanelContainer
	assert_not_null(panel, "the settings panel exists")
	assert_true(panel.visible, "the settings open")
	menu.close_settings()
	assert_false(panel.visible, "the settings close")
