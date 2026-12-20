extends GutTest
## The touch HUD stays inside the screen and the safe area on the shapes the
## owner asked about, and keeps the bottom row clear of the bottom edge.

const TouchScene := preload("res://scenes/touch_controls.tscn")
const SCREENS: Array[Vector2] = [
	Vector2(1080.0, 2400.0),
	Vector2(2400.0, 1080.0),
	Vector2(1920.0, 1080.0),
	Vector2(1280.0, 720.0),
]
const MIN_TOUCH: float = 44.0


func test_every_control_stays_inside_the_safe_area() -> void:
	var hud: TouchControls = TouchScene.instantiate()
	add_child_autofree(hud)
	await get_tree().process_frame
	for size: Vector2 in SCREENS:
		for inset: float in [0.0, 48.0]:
			var safe := Rect2(Vector2(inset, inset), size - Vector2(inset * 2.0, inset * 2.0))
			hud.layout_in(size, safe)
			var rects := hud.control_rects()
			assert_eq(rects.size(), 4, "four controls are laid out")
			for key: String in rects:
				var rect: Rect2 = rects[key]
				assert_true(safe.encloses(rect), "%s stays in the safe area at %s" % [key, size])
				assert_true(
					Rect2(Vector2.ZERO, size).encloses(rect),
					"%s stays on screen at %s" % [key, size]
				)
				assert_gte(rect.size.x, MIN_TOUCH, "%s is a big enough target" % key)
				assert_gte(rect.size.y, MIN_TOUCH, "%s is a big enough target" % key)


func test_the_bottom_row_keeps_eight_percent_of_the_height() -> void:
	var hud: TouchControls = TouchScene.instantiate()
	add_child_autofree(hud)
	await get_tree().process_frame
	for size: Vector2 in SCREENS:
		var safe := Rect2(Vector2(0.0, 0.0), size)
		hud.layout_in(size, safe)
		for key: String in ["gas", "brake"]:
			var rect: Rect2 = hud.control_rects()[key]
			var gap := safe.end.y - rect.end.y
			assert_gte(gap, size.y * TouchControls.MIN_BOTTOM_FRACTION - 0.5, "gap at %s" % size)


func test_an_inset_moves_the_controls_with_it() -> void:
	var hud: TouchControls = TouchScene.instantiate()
	add_child_autofree(hud)
	await get_tree().process_frame
	var size := Vector2(1920.0, 1080.0)
	hud.layout_in(size, Rect2(Vector2.ZERO, size))
	var flat: Rect2 = hud.control_rects()["gas"]
	hud.layout_in(size, Rect2(Vector2(60.0, 30.0), size - Vector2(120.0, 60.0)))
	var inset: Rect2 = hud.control_rects()["gas"]
	assert_lt(inset.end.x, flat.end.x, "the notch moves the gas button inward")
	assert_lt(inset.end.y, flat.end.y, "the notch lifts the gas button up")


func test_the_hud_claims_its_buttons_but_not_the_middle() -> void:
	var hud: TouchControls = TouchScene.instantiate()
	add_child_autofree(hud)
	await get_tree().process_frame
	var size := Vector2(1280.0, 720.0)
	hud.layout_in(size, Rect2(Vector2.ZERO, size))
	var gas: Rect2 = hud.control_rects()["gas"]
	assert_true(hud.blocks_point(gas.get_center()), "a press on the gas button is the HUD's")
	assert_false(hud.blocks_point(size * 0.5), "the middle of the screen is free for the camera")
