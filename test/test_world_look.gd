extends GutTest
## The world look rig: ACES tone mapping, the soft sun, SSAO, the procedural
## sky, the planar reflection, and the water material that ties the reflection
## and the caustics together.
##
## These tests build the rig only; no GPU is needed. The screen result cannot
## be checked here, so the tests read the settings and the shader parameters.

const WATER_SHADER: Shader = preload("res://assets/shaders/water.gdshader")
const SKY_SHADER: Shader = preload("res://assets/shaders/sky_clouds.gdshader")


func _rig(level: int) -> WorldEnvironmentRig:
	var rig := WorldEnvironmentRig.new()
	add_child_autofree(rig)
	rig.build(level)
	return rig


func test_the_world_uses_aces_and_a_soft_sun() -> void:
	var rig := _rig(WorldDetail.Level.HIGH)
	assert_eq(rig.environment.tonemap_mode, Environment.TONE_MAPPER_ACES, "ACES grade")
	assert_eq(rig.environment.tonemap_white, 6.0, "the white point is set")
	assert_not_null(rig.sun, "the sun exists")
	assert_true(rig.sun.shadow_enabled, "the sun casts a shadow")
	assert_gt(rig.sun.shadow_blur, 1.0, "the shadow edge is soft")
	assert_eq(
		rig.sun.directional_shadow_mode,
		DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"HIGH uses four shadow splits"
	)
	assert_true(rig.sky_material.shader == SKY_SHADER, "the sky is the cloud shader")


func test_high_has_a_reflection_pass_and_ssao_only_where_the_engine_can() -> void:
	var rig := _rig(WorldDetail.Level.HIGH)
	# Mobile has no SSAO; the engine prints an error if it is switched on.
	if RenderingServer.get_current_rendering_method() == "mobile":
		assert_false(rig.uses_ssao(), "Mobile AO comes from the ORM maps")
	else:
		assert_true(rig.uses_ssao(), "HIGH gets ambient occlusion")
	assert_true(rig.reflection.enabled, "HIGH gets the planar reflection")
	assert_eq(rig.reflection.viewport.size, Vector2i(512, 288), "reflection size")
	# Volumetric fog exists in Forward+ only; on Mobile the height fog stands in.
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		assert_true(rig.uses_volumetric_fog(), "Forward+ HIGH has volumetric fog")
	else:
		assert_false(rig.uses_volumetric_fog(), "Mobile cannot do volumetric fog")
	assert_gt(rig.shadow_distance(), 100.0, "the sun reaches far")


func test_the_grass_material_has_a_roughness_map_and_ao() -> void:
	var materials := WorldMaterials.new()
	var grass := materials.get_material(&"grass")
	assert_not_null(grass.roughness_texture, "the natural sets have an ORM map")
	assert_eq(
		grass.roughness_texture_channel,
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN,
		"roughness is the green channel"
	)
	assert_true(grass.ao_enabled, "the same map gives contact AO")
	assert_not_null(grass.normal_texture, "the grass keeps its normal map")


func test_low_turns_the_expensive_effects_off() -> void:
	var rig := _rig(WorldDetail.Level.LOW)
	assert_false(rig.uses_ssao(), "LOW has no SSAO")
	assert_false(rig.reflection.enabled, "LOW has no reflection pass")
	assert_eq(rig.reflection.update_every, 0, "the reflection does not update")
	assert_eq(
		rig.sun.directional_shadow_mode,
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"LOW uses two splits"
	)
	assert_almost_eq(rig.shadow_distance(), WorldDetail.shadow_distance(WorldDetail.Level.LOW), 0.1)


func test_water_gets_the_reflection_and_the_caustics() -> void:
	var rig := _rig(WorldDetail.Level.HIGH)
	var water := ShaderMaterial.new()
	water.shader = WATER_SHADER
	rig.bind_water(water)
	assert_almost_eq(float(water.get_shader_parameter("reflection_strength")), 0.55, 0.01)
	assert_gt(float(water.get_shader_parameter("caustic_strength")), 0.0, "caustics on")
	assert_not_null(water.get_shader_parameter("reflection_texture"), "the mirror image")
	rig.apply_quality(WorldDetail.Level.LOW)
	assert_almost_eq(float(water.get_shader_parameter("reflection_strength")), 0.0, 0.01)
	assert_almost_eq(float(water.get_shader_parameter("caustic_strength")), 0.0, 0.01)


func test_the_mirror_camera_flips_below_the_water() -> void:
	var rig := _rig(WorldDetail.Level.MEDIUM)
	var source := Camera3D.new()
	source.position = Vector3(4.0, 3.0, -2.0)
	source.rotation_degrees = Vector3(-20.0, 35.0, 0.0)
	add_child_autofree(source)
	rig.reflection._sync(source)
	var mirrored := rig.reflection.camera.global_transform.origin
	assert_almost_eq(
		mirrored.y, rig.reflection.plane_y * 2.0 - 3.0, 0.01, "the camera is below the plane"
	)
