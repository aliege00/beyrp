extends GutTest
## Screenshot text, the session log, the settings error report and the
## debug-only developer menu.
##
## A headless run has no GPU, so the PNG is not asserted; the text report is.


func test_the_session_log_is_written_and_readable() -> void:
	Diagnostics.log_line("test", "hello from the log test")
	assert_true(FileAccess.file_exists(Diagnostics.log_path()), "the session log exists")
	var lines := Diagnostics.last_lines(50)
	assert_true(lines.contains("hello from the log test"), "the last lines hold the message")


func test_the_screenshot_report_holds_the_f3_fields() -> void:
	var report := Diagnostics.collect_report()
	for field: String in [
		"renderer:",
		"fps:",
		"draw_calls:",
		"triangles:",
		"viewport:",
		"safe_area:",
		"chunks_visible:"
	]:
		assert_true(report.contains(field), "the report has " + field)


func test_the_settings_screen_shows_the_error_report() -> void:
	Diagnostics.log_line("test", "report line")
	var screen := SettingsScreen.new()
	add_child_autofree(screen)
	assert_not_null(screen.error_button(), "the report button exists")
	screen.show_error_report()
	assert_true(screen.error_text().contains("Günlük:"), "the report shows the log path")
	assert_true(screen.error_text().contains("report line"), "the report shows the last lines")


func test_the_dev_menu_teleports_the_player_between_zones() -> void:
	var player := Node3D.new()
	player.name = "Player"
	player.add_to_group("player")
	add_child_autofree(player)
	var menu := DevMenu.new()
	add_child_autofree(menu)
	for region: String in DevMenu.REGION_NAMES:
		assert_true(menu.go_to_region(region), "region " + region + " exists")
		if region != "Daire":
			assert_almost_eq(
				player.global_position.z, float(DevMenu.REGIONS[region].z), 0.1, region + " moves"
			)
	assert_true(menu.toggle(), "F10 opens the panel")
	assert_false(menu.toggle(), "F10 closes the panel")
	menu.set_npc_visible(false)
	assert_false(menu.npc_check().button_pressed, "the crowd switch updates")
