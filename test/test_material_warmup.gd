extends GutTest
## The five warmed materials and the headless fallback.
##
## The GPU compilation itself cannot be seen without a GPU; this checks the
## material set and that a headless run returns at once instead of waiting for
## a frame that never comes.


func test_the_five_critical_materials_exist() -> void:
	assert_eq(MaterialWarmup.MATERIALS.size(), 5, "ground, water, skin, cloth and glass")
	for key: String in MaterialWarmup.MATERIALS:
		var material := MaterialWarmup.material_for(key)
		assert_not_null(material, key + " has a material")
		if key == "glass":
			assert_true(material is StandardMaterial3D, "glass uses the standard material")
		else:
			assert_true(material is ShaderMaterial, key + " uses a shader")
			assert_not_null((material as ShaderMaterial).shader, key + " has a shader file")


func test_headless_warm_returns_without_a_frame() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	assert_false(MaterialWarmup.is_supported(), "a headless run has no rendering device")
	assert_false(await MaterialWarmup.warm(host), "warm reports no frame drawn")
