extends GutTest
## The render look: the renderer split, the far plane per quality, the five
## colour grades, the thinner fog and the F3 lines.
##
## No GPU is needed: the tests read the settings, the grades and the text.
## The screen result is a screenshot, not a test.

const EXPECTED_FAR: Array[float] = [600.0, 1000.0, 1500.0]
const ROAD_LAYERS: GroundLayers = preload("res://resources/ground_road.tres")
const ROAD_ZONES: Texture2D = preload("res://assets/textures/zones/road_zones.png")


func _rig(level: int) -> WorldEnvironmentRig:
	var rig := WorldEnvironmentRig.new()
	add_child_autofree(rig)
	rig.build(level)
	return rig


func test_the_project_runs_forward_plus_and_mobile_on_a_phone() -> void:
	assert_eq(
		ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"forward_plus",
		"desktop uses Forward+"
	)
	assert_eq(
		ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"),
		"mobile",
		"a phone uses Mobile"
	)


func test_the_far_plane_and_the_chunks_reach_further() -> void:
	for level: int in range(3):
		assert_almost_eq(WorldDetail.camera_far(level), EXPECTED_FAR[level], 0.1, "far plane")
	assert_gt(WorldDetail.view_distance(WorldDetail.Level.LOW), 500.0, "LOW draws past 500 m")
	assert_gt(WorldDetail.view_distance(WorldDetail.Level.MEDIUM), 900.0, "MEDIUM draws past 900 m")


func test_the_fog_is_thinner_and_starts_far_away() -> void:
	var rig := _rig(WorldDetail.Level.HIGH)
	assert_lt(rig.environment.fog_density, 0.0005, "fog density is under the old 0.0009")
	assert_almost_eq(
		float(rig.environment.get("fog_depth_begin")), 150.0, 0.1, "fog starts at 150 m"
	)
	assert_lt(rig.environment.fog_height_density, 0.05, "the height layer is thin")
	assert_gt(rig.environment.fog_aerial_perspective, 0.4, "the distance keeps a blue haze")


func test_glow_and_the_grade_are_on_every_renderer() -> void:
	var rig := _rig(WorldDetail.Level.LOW)
	assert_true(rig.uses_glow(), "glow works on Mobile")
	assert_true(rig.uses_grade(), "adjustments work on Mobile")


func test_real_gi_and_volumetric_fog_only_on_forward_plus_high() -> void:
	var high := _rig(WorldDetail.Level.HIGH)
	var medium := _rig(WorldDetail.Level.MEDIUM)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		assert_true(high.uses_sdfgi(), "HIGH uses real time GI")
		assert_false(medium.uses_sdfgi(), "MEDIUM keeps the cheap ambient")
		assert_true(high.uses_volumetric_fog(), "HIGH has volumetric fog")
		assert_true(medium.uses_volumetric_fog(), "MEDIUM has thin volumetric fog")
	else:
		assert_false(high.uses_sdfgi(), "Mobile has no SDFGI")
		assert_false(high.uses_volumetric_fog(), "Mobile has no volumetric fog")


func test_five_grades_with_a_fixed_name_order() -> void:
	assert_eq(LookProfiles.NAMES.size(), 5, "five looks")
	assert_eq(LookProfiles.NAMES[0], "Doğal", "the first look")
	assert_eq(LookProfiles.NAMES[4], "Canlı plaj", "the last look")
	var rig := _rig(WorldDetail.Level.MEDIUM)
	rig.apply_look(3)
	assert_eq(rig.look_name(), "Gri-mavi şehir", "a fixed look is applied")
	assert_lt(rig.environment.adjustment_saturation, 0.8, "the grey city look drains colour")
	rig.apply_look(4)
	assert_gt(rig.environment.adjustment_saturation, 1.2, "the beach look is vivid")


func test_the_automatic_grade_follows_the_hour_and_the_zone() -> void:
	assert_eq(LookProfiles.auto_index(12.0, &"city"), 3, "noon downtown is the grey city look")
	assert_eq(LookProfiles.auto_index(12.0, &"suburb"), 0, "noon in the suburb is natural")
	assert_eq(LookProfiles.auto_index(18.0, &"suburb"), 1, "the evening is warm")
	assert_eq(LookProfiles.auto_index(23.0, &"city"), 2, "the night is cold")
	assert_eq(LookProfiles.auto_index(12.0, &"beach"), 4, "the beach is vivid")


func test_the_setting_saves_and_clamps_the_grade() -> void:
	var tmp_path := "user://test_look.cfg"
	var settings := Settings.get_script().new() as Node
	settings.config_path = tmp_path
	settings.look_profile = -1
	settings.set_look_profile(9)
	assert_eq(settings.look_profile, 4, "a high index stops at the last look")
	settings.set_look_profile(-4)
	assert_eq(settings.look_profile, -1, "a low index means automatic")
	assert_eq(settings.look_profile_text(), "otomatik", "the text says automatic")
	settings.set_look_profile(2)
	var again := Settings.get_script().new() as Node
	again.config_path = tmp_path
	again.load_settings()
	assert_eq(again.look_profile, 2, "the grade survives a reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))


func test_the_god_rays_are_cheap_and_on_every_quality() -> void:
	var low := _rig(WorldDetail.Level.LOW)
	assert_not_null(low.god_rays, "the world builds the shafts")
	assert_gt(low.god_rays.max_intensity(), 0.0, "LOW still gets the cheap shafts")
	assert_eq(low.god_rays.intensity, 0.0, "the shafts start off")
	assert_string_contains(low.god_rays.status_text(), "god ray", "the status names the effect")
	assert_lt(low.god_rays.max_intensity(), 0.9, "the shafts stay cheap")
	var high := _rig(WorldDetail.Level.HIGH)
	assert_gt(high.god_rays.max_intensity(), low.god_rays.max_intensity(), "HIGH is stronger")
	var mesh := high.god_rays.mesh as QuadMesh
	assert_not_null(mesh, "one quad for the whole effect")


func test_the_ground_is_lifted_out_of_black() -> void:
	var patch := GroundPatch.new()
	assert_gt(patch.albedo_gain, 1.2, "the ground albedo is lifted")
	add_child_autofree(patch)
	patch.ground_layers = ROAD_LAYERS
	patch.zone_map = ROAD_ZONES
	var material := patch.build_material()
	assert_almost_eq(
		float(material.get_shader_parameter("albedo_gain")), 1.7, 0.01, "the shader gets the gain"
	)
	var road := WorldMaterials.new().get_material(&"asphalt")
	assert_gt(road.albedo_color.v, 1.2, "the asphalt texture is tinted up")


func test_the_grade_tints_the_fill_light() -> void:
	var rig := _rig(WorldDetail.Level.LOW)
	assert_gt(
		rig.environment.ambient_light_sky_contribution, 0.0, "the grade colour is not ignored"
	)
	rig.apply_look(2)
	assert_lt(rig.environment.ambient_light_color.v, 0.6, "the night grade darkens the fill light")


func test_f3_shows_the_renderer_quality_and_effects() -> void:
	var rays := GodRays.new()
	add_child_autofree(rays)
	var panel := DebugPanel.new()
	add_child_autofree(panel)
	panel.set_shown(true)
	var text := panel.text()
	assert_string_contains(text, "FPS", "the frame rate")
	assert_string_contains(text, "Renderer", "the renderer name")
	assert_string_contains(text, "Kalite", "the quality level")
	assert_string_contains(text, "Efekt:", "the effect list")
	assert_string_contains(text, "grade gerçek", "the grade is a real effect")
	assert_string_contains(text, "god ray gerçek", "the god ray state is on the panel")
	# The line names the GI technique and says whether it is real or a stand-in.
	assert_string_contains(text, "GI ", "the GI entry")
	# The markers depend on the renderer and the saved quality, so only the
	# presence of the real marker is fixed.
	assert_true(text.contains("gerçek"), "every entry says whether it is real")
