extends GutTest
## Settings are saved to a file and read back, and bad values are clamped.

const SettingsScript := preload("res://scripts/settings.gd")
const TEST_PATH: String = "user://test_settings.cfg"


func _settings(path: String = TEST_PATH) -> GameSettings:
	var settings: GameSettings = SettingsScript.new()
	settings.config_path = path
	add_child_autofree(settings)
	return settings


func after_each() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


func test_values_round_trip_through_the_file() -> void:
	var first: GameSettings = _settings()
	first.set_master_volume(0.3)
	first.set_music_volume(0.4)
	first.set_sfx_volume(0.5)
	first.set_camera_sensitivity(2.0)
	var second: GameSettings = _settings()
	assert_almost_eq(second.master_volume, 0.3, 0.001, "master volume came back")
	assert_almost_eq(second.music_volume, 0.4, 0.001, "music volume came back")
	assert_almost_eq(second.sfx_volume, 0.5, 0.001, "sfx volume came back")
	assert_almost_eq(second.camera_sensitivity, 2.0, 0.001, "sensitivity came back")


func test_missing_file_keeps_the_defaults() -> void:
	var settings: GameSettings = _settings("user://test_settings_missing.cfg")
	assert_almost_eq(settings.camera_sensitivity, 1.0, 0.001, "default sensitivity")
	assert_almost_eq(settings.master_volume, 0.8, 0.001, "default master volume")
	DirAccess.remove_absolute("user://test_settings_missing.cfg")


func test_ground_quality_round_trips_and_clamps() -> void:
	var first: GameSettings = _settings()
	first.set_ground_quality(GroundQuality.Level.LOW)
	var second: GameSettings = _settings()
	assert_eq(second.ground_quality, GroundQuality.Level.LOW, "LOW came back")
	second.set_ground_quality(9)
	var third: GameSettings = _settings()
	assert_eq(third.ground_quality, GroundQuality.Level.HIGH, "a bad level clamps to HIGH")


func test_bad_values_are_clamped() -> void:
	var settings: GameSettings = _settings()
	settings.set_camera_sensitivity(99.0)
	assert_almost_eq(
		settings.camera_sensitivity, settings.MAX_SENSITIVITY, 0.001, "sensitivity stops at the top"
	)
	settings.set_camera_sensitivity(-4.0)
	assert_almost_eq(
		settings.camera_sensitivity,
		settings.MIN_SENSITIVITY,
		0.001,
		"sensitivity stops at the bottom"
	)
	settings.set_master_volume(4.0)
	assert_almost_eq(settings.master_volume, 1.0, 0.001, "volume stops at 1")


func test_the_change_signal_fires_once_per_save() -> void:
	var settings: GameSettings = _settings()
	watch_signals(settings)
	settings.set_music_volume(0.2)
	assert_signal_emit_count(settings, "changed", 1)
