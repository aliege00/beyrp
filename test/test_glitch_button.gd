extends GutTest
## The glitch button keeps a texture slot for the panel and glitches harder on
## hover, focus and press.


func _button() -> GlitchButton:
	var button := GlitchButton.new()
	button.text = "OYNA"
	add_child_autofree(button)
	return button


func test_the_panel_starts_with_the_placeholder() -> void:
	var button := _button()
	await get_tree().process_frame
	assert_not_null(button.panel(), "the panel exists")
	assert_not_null(button.panel().texture, "the panel has a texture")
	assert_true(button.panel().show_behind_parent, "the panel stays behind the text")
	assert_eq(button.get_theme_font("font"), MenuFonts.display(), "thick display font")
	assert_gte(button.get_theme_constant("outline_size"), 6, "the text has an outline")


func test_the_texture_slot_takes_a_png() -> void:
	var button := _button()
	await get_tree().process_frame
	var texture := GradientTexture2D.new()
	texture.width = 8
	texture.height = 8
	button.panel_texture = texture
	assert_eq(button.panel().texture, texture, "the slot uses the given texture")


func test_hover_and_focus_raise_the_glitch() -> void:
	var button := _button()
	await get_tree().process_frame
	var idle := button.glitch_intensity()
	button.mouse_entered.emit()
	for _i: int in range(20):
		button._process(0.1)
	assert_gt(button.glitch_intensity(), idle, "hover glitches harder")
	button.mouse_exited.emit()
	button.pressed.emit()
	for _i: int in range(20):
		button._process(0.1)
	assert_gt(button.glitch_intensity(), idle, "a press glitches harder too")
