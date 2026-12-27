extends GutTest
## The talk panel layout: height under half the screen, bottom edge on the
## screen edge, text and buttons inside the safe area, long text cut at its box.

const UI_SCENE := preload("res://scenes/ui/dialogue_ui.tscn")


func _make_ui() -> DialogueUI:
	var ui := UI_SCENE.instantiate() as DialogueUI
	add_child_autofree(ui)
	return ui


func test_the_panel_is_under_half_the_screen_at_three_sizes() -> void:
	var ui := _make_ui()
	var sizes: Array[Vector2] = [
		Vector2(1280.0, 720.0),
		Vector2(2400.0, 1080.0),
		Vector2(800.0, 480.0),
	]
	for size: Vector2 in sizes:
		var rect := ui.panel_rect(size)
		assert_lt(rect.size.y, size.y * 0.5, "panel under half height at %s" % str(size))
		assert_almost_eq(rect.end.y, size.y, 0.01, "the panel reaches the bottom edge")
		assert_almost_eq(rect.position.x, 0.0, 0.01, "the panel is full width")
		assert_almost_eq(rect.size.x, size.x, 0.01, "the panel is full width")


func test_the_buttons_stay_inside_the_safe_area() -> void:
	var ui := _make_ui()
	var size := Vector2(2400.0, 1080.0)
	var safe := Rect2(120.0, 0.0, 2160.0, 1008.0)
	ui.layout_in(size, safe)
	ui.show_line("Sen", "Merhaba.", &"smile")
	ui.skip_typewriter()
	var choices: Array[Dictionary] = []
	for index: int in range(4):
		choices.append({"text": "Cevap %d" % index, "index": index})
	ui.call("_on_choices", choices)
	await wait_process_frames(1)
	var content := ui.content_rect(size, safe)
	assert_lte(content.end.y, safe.end.y, "the content ends above the notch and the bar")
	for child: Node in ui.choices_box.get_children():
		var button := child as Control
		assert_not_null(button, "a choice button")
		assert_gte(button.size.y, 44.0, "a choice is a big touch target")
		var rect := button.get_global_rect()
		assert_lte(rect.end.y, safe.end.y + 0.01, "the button is in the safe area")
		assert_gte(rect.position.y, ui.panel_rect(size).position.y, "the button is in the panel")
		assert_lte(rect.end.x, safe.end.x + 0.01, "the button is inside the safe width")


func test_a_long_line_is_cut_inside_its_box() -> void:
	var ui := _make_ui()
	var size := Vector2(1280.0, 720.0)
	ui.layout_in(size, Rect2(Vector2.ZERO, size))
	var long_text := "Bu çok uzun bir cümle. ".repeat(30)
	ui.show_line("Komşu", long_text, &"neutral")
	ui.skip_typewriter()
	await wait_process_frames(1)
	assert_eq(ui.text_label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "the text is wrapped")
	assert_gte(ui.text_label.max_lines_visible, 1, "there is at least one line")
	assert_lte(
		float(ui.text_label.max_lines_visible) * 26.0,
		ui.text_label.size.y + 1.0,
		"the visible lines fit the text box"
	)


func test_the_portrait_is_inside_the_panel_and_square() -> void:
	var ui := _make_ui()
	var size := Vector2(1280.0, 720.0)
	var safe := Rect2(0.0, 0.0, 1280.0, 690.0)
	ui.layout_in(size, safe)
	var panel := ui.panel_rect(size)
	for portrait: DialoguePortrait in [ui.portrait_player, ui.portrait_npc]:
		assert_almost_eq(portrait.size.x, portrait.size.y, 0.01, "the portrait is square")
		assert_gte(portrait.position.y, panel.position.y, "the portrait is in the panel")
		assert_lte(portrait.position.y + portrait.size.y, safe.end.y + 0.01, "inside the safe area")
	assert_lt(
		ui.portrait_player.position.x, ui.portrait_npc.position.x, "player left, partner right"
	)


func test_the_backdrop_fades_from_clear_to_opaque() -> void:
	var ui := _make_ui()
	var texture := ui.backdrop.texture as GradientTexture2D
	assert_not_null(texture, "the panel uses a gradient")
	var gradient := texture.gradient
	assert_almost_eq(float(gradient.colors[0].a), 0.0, 0.01, "the top edge is clear")
	assert_almost_eq(
		float(gradient.colors[gradient.colors.size() - 1].a), 0.97, 0.01, "the bottom is opaque"
	)
	assert_lt(
		float(gradient.offsets[0]),
		float(gradient.offsets[gradient.offsets.size() - 1]),
		"top to bottom"
	)
