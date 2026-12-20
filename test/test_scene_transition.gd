extends GutTest
## The shared transition covers the screen with a glitch shader and refuses a
## scene path that is not there.


func test_the_overlay_has_the_glitch_shader() -> void:
	assert_not_null(SceneTransition.overlay_material(), "the overlay has a material")
	assert_not_null(SceneTransition.overlay_material().shader, "the material has a shader")


func test_progress_moves_between_clear_and_black() -> void:
	SceneTransition.set_progress(0.5)
	assert_almost_eq(SceneTransition.progress(), 0.5, 0.001, "half cover")
	SceneTransition.set_progress(1.0)
	assert_almost_eq(SceneTransition.progress(), 1.0, 0.001, "full cover")
	SceneTransition.set_progress(4.0)
	assert_almost_eq(SceneTransition.progress(), 1.0, 0.001, "clamped at the top")
	SceneTransition.set_progress(-2.0)
	assert_almost_eq(SceneTransition.progress(), 0.0, 0.001, "clamped at the bottom")


func test_a_missing_scene_is_refused() -> void:
	assert_false(
		SceneTransition.can_change("res://scenes/does_not_exist.tscn"), "a missing scene is refused"
	)
	assert_true(SceneTransition.can_change("res://scenes/splash.tscn"), "a real scene is allowed")


func test_every_menu_path_used_by_the_screens_exists() -> void:
	var paths: Array[String] = [
		"res://scenes/main.tscn",
		"res://scenes/splash.tscn",
		"res://scenes/menu/main_menu.tscn",
		"res://scenes/menu/save_slots.tscn",
		"res://scenes/menu/world_creation.tscn",
		"res://scenes/menu/settings.tscn",
		"res://scenes/menu/customize.tscn",
	]
	for path: String in paths:
		assert_true(ResourceLoader.exists(path), "%s exists" % path)
