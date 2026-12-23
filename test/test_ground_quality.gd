extends GutTest
## The three ground quality levels and which default the project picks.

const LOW: int = GroundQuality.Level.LOW
const MEDIUM: int = GroundQuality.Level.MEDIUM
const HIGH: int = GroundQuality.Level.HIGH


func test_low_samples_two_layers_and_nothing_else() -> void:
	assert_eq(GroundQuality.layer_limit(LOW), 2, "LOW stops at two layers")
	assert_false(GroundQuality.uses_height(LOW), "LOW has no height blend")
	assert_false(GroundQuality.uses_anti_tiling(LOW), "LOW has no anti tiling")


func test_medium_and_high_keep_the_extra_work() -> void:
	assert_eq(GroundQuality.layer_limit(MEDIUM), 3, "MEDIUM samples three layers")
	assert_eq(GroundQuality.layer_limit(HIGH), 4, "HIGH samples all four")
	assert_true(GroundQuality.uses_height(MEDIUM), "MEDIUM keeps the height blend")
	assert_true(GroundQuality.uses_anti_tiling(MEDIUM), "MEDIUM keeps anti tiling")
	assert_true(GroundQuality.uses_height(HIGH), "HIGH keeps the height blend")


func test_bad_levels_are_clamped() -> void:
	assert_eq(GroundQuality.clamp_level(-4), LOW, "below LOW becomes LOW")
	assert_eq(GroundQuality.clamp_level(9), HIGH, "above HIGH becomes HIGH")
	assert_eq(GroundQuality.layer_limit(9), 4, "a high number still builds")


func test_names_match_the_levels() -> void:
	assert_eq(GroundQuality.level_name(LOW), "LOW")
	assert_eq(GroundQuality.level_name(MEDIUM), "MEDIUM")
	assert_eq(GroundQuality.level_name(HIGH), "HIGH")


func test_project_setting_auto_gives_high_on_desktop() -> void:
	var old: Variant = ProjectSettings.get_setting(GroundQuality.PROJECT_SETTING)
	ProjectSettings.set_setting(GroundQuality.PROJECT_SETTING, -1)
	assert_eq(GroundQuality.default_level(), HIGH, "auto on a desktop is HIGH")
	ProjectSettings.set_setting(GroundQuality.PROJECT_SETTING, old)


func test_project_setting_can_force_a_level() -> void:
	var old: Variant = ProjectSettings.get_setting(GroundQuality.PROJECT_SETTING)
	ProjectSettings.set_setting(GroundQuality.PROJECT_SETTING, LOW)
	assert_eq(GroundQuality.default_level(), LOW, "the project setting wins over auto")
	ProjectSettings.set_setting(GroundQuality.PROJECT_SETTING, old)


func test_the_project_setting_exists() -> void:
	assert_true(
		ProjectSettings.has_setting(GroundQuality.PROJECT_SETTING),
		"project.godot carries ground/quality"
	)
	assert_eq(int(ProjectSettings.get_setting(GroundQuality.PROJECT_SETTING)), -1, "it is auto")
