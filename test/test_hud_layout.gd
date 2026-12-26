extends GutTest
## The rebuilt touch HUD stays inside the screen and the safe area on the shapes
## the owner asked about, its targets are big enough, it keeps the bottom edge
## clear, and the buttons do not overlap each other or the joystick.

const TouchScene := preload("res://scenes/touch_controls.tscn")
const SCREENS: Array[Vector2] = [
	Vector2(1080.0, 2400.0),
	Vector2(2400.0, 1080.0),
	Vector2(1920.0, 1080.0),
	Vector2(1280.0, 720.0),
]
const MIN_TOUCH: float = 72.0
const PRESSABLE: Array[String] = [
	"stick", "primary", "secondary", "extra", "exit", "steer_left", "steer_right"
]


func _hud() -> TouchControls:
	var hud: TouchControls = TouchScene.instantiate()
	add_child_autofree(hud)
	return hud


func test_every_control_stays_inside_the_safe_area() -> void:
	var hud := _hud()
	await get_tree().process_frame
	for size: Vector2 in SCREENS:
		for inset: float in [0.0, 48.0]:
			var safe := Rect2(Vector2(inset, inset), size - Vector2(inset * 2.0, inset * 2.0))
			hud.layout_in(size, safe)
			var rects := hud.control_rects()
			for key: String in rects.keys():
				var rect: Rect2 = rects[key]
				assert_true(safe.encloses(rect), "%s stays in the safe area at %s" % [key, size])
				assert_true(
					Rect2(Vector2.ZERO, size).encloses(rect),
					"%s stays on screen at %s" % [key, size]
				)


func test_every_pressable_target_is_big_enough_for_a_thumb() -> void:
	var hud := _hud()
	await get_tree().process_frame
	for size: Vector2 in SCREENS:
		var safe := Rect2(Vector2.ZERO, size)
		hud.layout_in(size, safe)
		for key: String in PRESSABLE:
			var rect: Rect2 = hud.control_rects()[key]
			assert_gte(rect.size.x, 44.0, "%s is wide enough at %s" % [key, size])
			assert_gte(rect.size.y, 44.0, "%s is tall enough at %s" % [key, size])
		var primary: Rect2 = hud.control_rects()["primary"]
		assert_gte(primary.size.x, MIN_TOUCH, "the main button is 72 px or more at %s" % size)


func test_the_bottom_row_keeps_eight_percent_of_the_height() -> void:
	var hud := _hud()
	await get_tree().process_frame
	for size: Vector2 in SCREENS:
		var safe := Rect2(Vector2.ZERO, size)
		hud.layout_in(size, safe)
		for key: String in ["primary", "secondary", "steer_left"]:
			var rect: Rect2 = hud.control_rects()[key]
			var gap := safe.end.y - rect.end.y
			assert_gte(gap, size.y * TouchControls.MIN_BOTTOM_FRACTION - 0.5, "gap at %s" % size)


func test_the_buttons_never_overlap_each_other_or_the_joystick() -> void:
	var hud := _hud()
	await get_tree().process_frame
	for size: Vector2 in SCREENS:
		hud.layout_in(size, Rect2(Vector2.ZERO, size))
		var rects := hud.control_rects()
		for first: String in PRESSABLE:
			for second: String in PRESSABLE:
				if first >= second:
					continue
				var a: Rect2 = rects[first]
				var b: Rect2 = rects[second]
				assert_false(
					a.intersects(b), "%s and %s do not overlap at %s" % [first, second, size]
				)


func test_an_inset_moves_the_controls_with_it() -> void:
	var hud := _hud()
	await get_tree().process_frame
	var size := Vector2(1920.0, 1080.0)
	hud.layout_in(size, Rect2(Vector2.ZERO, size))
	var flat: Rect2 = hud.control_rects()["primary"]
	hud.layout_in(size, Rect2(Vector2(60.0, 30.0), size - Vector2(120.0, 60.0)))
	var inset: Rect2 = hud.control_rects()["primary"]
	assert_lt(inset.end.x, flat.end.x, "the notch moves the main button inward")
	assert_lt(inset.end.y, flat.end.y, "the notch lifts the main button up")


func test_the_hud_claims_its_buttons_but_not_the_middle() -> void:
	var hud := _hud()
	await get_tree().process_frame
	var size := Vector2(1280.0, 720.0)
	hud.layout_in(size, Rect2(Vector2.ZERO, size))
	var primary: Rect2 = hud.control_rects()["primary"]
	assert_true(hud.blocks_point(primary.get_center()), "a press on the main button is the HUD's")
	assert_false(hud.blocks_point(size * 0.5), "the middle of the screen is free for the camera")


func test_left_handed_mode_mirrors_the_buttons_and_the_joystick() -> void:
	var hud := _hud()
	await get_tree().process_frame
	var size := Vector2(1920.0, 1080.0)
	Settings.set_hud_left_handed(false)
	hud.layout_in(size, Rect2(Vector2.ZERO, size))
	var right_primary: Rect2 = hud.control_rects()["primary"]
	var right_stick: Rect2 = hud.control_rects()["stick"]
	Settings.set_hud_left_handed(true)
	hud.layout_in(size, Rect2(Vector2.ZERO, size))
	var left_primary: Rect2 = hud.control_rects()["primary"]
	var left_stick: Rect2 = hud.control_rects()["stick"]
	Settings.set_hud_left_handed(false)
	assert_lt(left_primary.get_center().x, size.x * 0.5, "the buttons moved to the left")
	assert_gt(right_primary.get_center().x, size.x * 0.5, "the buttons start on the right")
	assert_gt(left_stick.get_center().x, size.x * 0.5, "the joystick moved to the right")
	assert_lt(right_stick.get_center().x, size.x * 0.5, "the joystick starts on the left")
