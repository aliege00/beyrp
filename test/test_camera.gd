extends GutTest
## The camera turns, tilts and zooms, stays inside its limits, and never turns
## when the drag starts on the HUD.

const Tuning := preload("res://resources/camera_tuning.tres")
const TouchScene := preload("res://scenes/touch_controls.tscn")


func _camera() -> TopDownCamera:
	var camera := TopDownCamera.new()
	camera.tuning = Tuning
	add_child_autofree(camera)
	return camera


func test_starts_at_the_tuned_angle() -> void:
	var camera := _camera()
	assert_almost_eq(camera.yaw_deg, Tuning.yaw_default_deg, 0.01, "yaw starts at the default")
	assert_almost_eq(
		camera.pitch_deg, Tuning.pitch_default_deg, 0.01, "pitch starts at the default"
	)
	assert_almost_eq(camera.distance, Tuning.distance, 0.01, "distance starts at the default")
	assert_not_null(camera.get_node_or_null("Camera3D"), "the camera node exists")


func test_turn_and_tilt_change_the_camera_position() -> void:
	var camera := _camera()
	var start := (camera.get_node("Camera3D") as Camera3D).position
	camera.turn_by(45.0)
	var turned := (camera.get_node("Camera3D") as Camera3D).position
	assert_almost_eq(camera.yaw_deg, 45.0, 0.01, "yaw follows the turn")
	assert_gt(start.distance_to(turned), 0.5, "the camera moved around the rig")
	camera.tilt_by(5.0)
	assert_almost_eq(camera.pitch_deg, Tuning.pitch_default_deg + 5.0, 0.01, "tilt adds up")


func test_pitch_is_clamped() -> void:
	var camera := _camera()
	camera.tilt_by(400.0)
	assert_almost_eq(camera.pitch_deg, Tuning.pitch_max_deg, 0.01, "tilts stop at the top limit")
	camera.tilt_by(-400.0)
	assert_almost_eq(camera.pitch_deg, Tuning.pitch_min_deg, 0.01, "tilts stop at the low limit")


func test_zoom_is_clamped() -> void:
	var camera := _camera()
	camera.set_distance(-50.0)
	assert_almost_eq(camera.distance, Tuning.zoom_min, 0.01, "zoom stops at the near limit")
	camera.set_distance(500.0)
	assert_almost_eq(camera.distance, Tuning.zoom_max, 0.01, "zoom stops at the far limit")


func test_a_sideways_drag_turns_the_view() -> void:
	var camera := _camera()
	camera._unhandled_input(_touch(0, Vector2(300.0, 300.0), true))
	camera._unhandled_input(_drag(0, Vector2(360.0, 300.0), Vector2(60.0, 0.0)))
	assert_almost_eq(
		camera.yaw_deg, -60.0 * Tuning.drag_sensitivity_deg_per_px, 0.01, "a right drag turns left"
	)
	camera._unhandled_input(_touch(0, Vector2(360.0, 300.0), false))


func test_two_fingers_pinch_to_zoom() -> void:
	var camera := _camera()
	camera._unhandled_input(_touch(0, Vector2(400.0, 300.0), true))
	camera._unhandled_input(_touch(1, Vector2(500.0, 300.0), true))
	camera._unhandled_input(_drag(1, Vector2(600.0, 300.0), Vector2(100.0, 0.0)))
	assert_lt(camera.zoom_target, Tuning.distance, "a pinch out sets a closer target")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_lt(camera.distance, Tuning.distance, "the camera eases in to the target")
	camera._unhandled_input(_touch(1, Vector2(600.0, 300.0), false))
	camera._unhandled_input(_touch(0, Vector2(400.0, 300.0), false))


func test_the_zoom_target_stays_inside_the_limits() -> void:
	var camera := _camera()
	for _index: int in range(40):
		camera.zoom_by(0.8)
	assert_almost_eq(camera.zoom_target, Tuning.zoom_min, 0.01, "zoom in stops at the near limit")
	for _index: int in range(80):
		camera.zoom_by(1.25)
	assert_almost_eq(camera.zoom_target, Tuning.zoom_max, 0.01, "zoom out stops at the far limit")


func test_a_drag_on_the_hud_does_not_turn_the_view() -> void:
	var touch_hud: TouchControls = TouchScene.instantiate()
	add_child_autofree(touch_hud)
	var camera := _camera()
	await get_tree().process_frame
	var gas: Rect2 = touch_hud.control_rects()["primary"]
	var point := gas.get_center()
	assert_true(touch_hud.blocks_point(point), "the HUD claims its own button")
	camera._unhandled_input(_touch(0, point, true))
	camera._unhandled_input(_drag(0, point + Vector2(80.0, 0.0), Vector2(80.0, 0.0)))
	assert_almost_eq(camera.yaw_deg, Tuning.yaw_default_deg, 0.01, "the view did not turn")


func _touch(index: int, position: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


func _drag(index: int, position: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	event.relative = relative
	return event
