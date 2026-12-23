extends GutTest
## The debug overlay opens with F3 and with a three-finger tap.


func _panel() -> DebugPanel:
	var panel := DebugPanel.new()
	add_child_autofree(panel)
	return panel


func test_panel_starts_hidden_and_f3_toggles_it() -> void:
	var panel := _panel()
	await get_tree().process_frame
	assert_false(panel.is_shown(), "closed at start")
	var press := InputEventAction.new()
	press.action = "toggle_debug"
	press.pressed = true
	panel._input(press)
	assert_true(panel.is_shown(), "F3 opens it")
	panel._input(press)
	assert_false(panel.is_shown(), "F3 closes it again")


func test_three_fingers_toggle_the_panel() -> void:
	var panel := _panel()
	await get_tree().process_frame
	for finger: int in range(3):
		panel._input(_touch(finger, true))
	assert_true(panel.is_shown(), "three fingers open it")
	for finger: int in range(3):
		panel._input(_touch(finger, false))
	# One finger is not enough.
	panel._input(_touch(0, true))
	assert_true(panel.is_shown(), "one finger does nothing")


func test_panel_text_shows_the_five_numbers() -> void:
	var panel := _panel()
	panel.set_shown(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var shown := panel.text()
	assert_string_contains(shown, "FPS")
	assert_string_contains(shown, "Fizik")
	assert_string_contains(shown, "Draw")
	assert_string_contains(shown, "Nesne")
	assert_string_contains(shown, "Hız")
	assert_string_contains(shown, "Zemin")


func _touch(index: int, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	return event
