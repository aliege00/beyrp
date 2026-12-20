extends GutTest
## The splash screen shows the name with the display font and the glitch shader.

const SplashScene := preload("res://scenes/splash.tscn")


func test_the_display_font_loads_from_one_place() -> void:
	assert_true(ResourceLoader.exists(MenuFonts.DISPLAY_FONT_PATH), "the font file exists")
	var font := MenuFonts.display()
	assert_not_null(font, "the display font loads")
	assert_true(font is FontFile or font is FontVariation, "it is a real font resource")


func test_the_title_uses_the_font_and_the_shader() -> void:
	var screen: SplashScreen = SplashScene.instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var title := screen.content.find_child("Title", true, false) as Label
	assert_not_null(title, "the title label exists")
	assert_eq(title.text, "BEYRP", "the name is BEYRP")
	assert_eq(
		title.get_theme_font("font"),
		MenuFonts.display(),
		"the display font is applied to the title"
	)
	assert_true(title.material is ShaderMaterial, "the title has a shader material")
	var material := title.material as ShaderMaterial
	assert_not_null(material.shader, "the shader is set")
	assert_true(screen.HOLD_SECONDS >= 2.0, "the splash holds for about three seconds")
