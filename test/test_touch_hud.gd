extends GutTest
## Touch diagnosis: the real HUD nodes, real [InputEventScreenTouch] events sent
## through [method Input.parse_input_event], and the touch diagnosis overlay.

const TOUCH_SCENE: PackedScene = preload("res://scenes/touch_controls.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle.tscn")

var hud: TouchControls
var player: SandboxPlayer
var car: RaycastVehicle
var camera: TopDownCamera
var pause_menu: PauseMenu
var overlay: TouchDebugOverlay
var _floor: StaticBody3D
## Injected events are transformed by the viewport stretch before they reach a
## node, so the test measures the ratio once with a probe touch. Without that,
## a point in layout pixels lands nowhere near the control on a headless run.
var _probe_scale: Vector2 = Vector2.ONE


func before_each() -> void:
	InputActions.release_all()
	# A flat floor: without one the player falls and never counts as grounded,
	# so a jump test would test nothing.
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	add_child(floor_body)
	_floor = floor_body
	hud = TOUCH_SCENE.instantiate() as TouchControls
	add_child(hud)
	player = PLAYER_SCENE.instantiate() as SandboxPlayer
	player.position = Vector3(0.0, 0.3, 0.0)
	add_child(player)
	car = VEHICLE_SCENE.instantiate() as RaycastVehicle
	car.position = Vector3(2.0, 0.9, 0.0)
	add_child(car)
	camera = TopDownCamera.new()
	camera.name = "CameraRig"
	var camera_node := Camera3D.new()
	camera_node.name = "Camera3D"
	camera.add_child(camera_node)
	add_child(camera)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	overlay = TouchDebugOverlay.new()
	add_child(overlay)
	await get_tree().process_frame
	await get_tree().physics_frame
	await _calibrate()


func after_each() -> void:
	InputActions.release_all()
	get_tree().paused = false
	hud.queue_free()
	_floor.queue_free()
	player.queue_free()
	car.queue_free()
	camera.queue_free()
	pause_menu.queue_free()
	overlay.queue_free()
	await get_tree().process_frame


func _calibrate() -> void:
	_probe_scale = Vector2.ONE
	var probe := Vector2(100.0, 100.0)
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = probe
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().physics_frame
	var seen := overlay.touch_points()
	if seen.has(9):
		var got: Vector2 = seen[9]
		if got.x > 0.0 and got.y > 0.0:
			_probe_scale = Vector2(got.x / probe.x, got.y / probe.y)
	event = InputEventScreenTouch.new()
	event.index = 9
	event.position = probe
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().physics_frame


func _to_window(at: Vector2) -> Vector2:
	return Vector2(at.x / _probe_scale.x, at.y / _probe_scale.y)


func _press(index: int, at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _to_window(at)
	event.pressed = true
	Input.parse_input_event(event)


func _release(index: int, at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _to_window(at)
	event.pressed = false
	Input.parse_input_event(event)


func _drag(index: int, at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _to_window(at)
	event.relative = relative
	Input.parse_input_event(event)


func test_every_action_name_is_in_the_input_map() -> void:
	assert_eq(InputActions.missing_from_map(), [] as Array[String], "no action name is missing")


func test_a_joystick_drag_moves_the_player() -> void:
	var centre: Vector2 = (hud.control_rects()["stick"] as Rect2).get_center()
	_press(0, centre)
	await get_tree().physics_frame
	_drag(0, centre + Vector2(0.0, -60.0), Vector2(0.0, -60.0))
	await get_tree().physics_frame
	var before := player.global_position
	for index: int in range(20):
		await get_tree().physics_frame
	_release(0, centre + Vector2(0.0, -60.0))
	assert_gt(before.distance_to(player.global_position), 0.05, "the player walked")


func test_the_interact_action_puts_the_player_in_the_car() -> void:
	player.global_position = car.global_position + Vector3(1.6, 0.0, 0.0)
	Input.action_press(InputActions.INTERACT)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(InputActions.INTERACT)
	await get_tree().physics_frame
	assert_not_null(player.current_vehicle, "the action state gets the player in")


func test_the_interact_button_puts_the_player_in_the_car() -> void:
	player.global_position = car.global_position + Vector3(1.6, 0.0, 0.0)
	hud._probe_nearby()
	var target: Vector2 = (hud.control_rects()["interact"] as Rect2).get_center()
	_press(1, target)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_release(1, target)
	await get_tree().physics_frame
	assert_not_null(player.current_vehicle, "the BİN button gets the player in")


func test_the_gas_button_drives_the_car() -> void:
	hud.set_mode(TouchControls.Mode.IN_VEHICLE)
	await get_tree().process_frame
	var gas: Rect2 = hud.control_rects()["primary"]
	_press(1, gas.get_center())
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(Input.is_action_pressed(InputActions.ACCELERATE), "gas is held")
	player.enter_vehicle(car)
	car.input_enabled = true
	var start := car.global_position
	for index: int in range(30):
		await get_tree().physics_frame
	_release(1, gas.get_center())
	await get_tree().physics_frame
	assert_gt(start.distance_to(car.global_position), 0.1, "the car moved while gas was held")
	assert_false(Input.is_action_pressed(InputActions.ACCELERATE), "gas is released")


func test_two_thumbs_work_at_the_same_time() -> void:
	hud.set_mode(TouchControls.Mode.IN_VEHICLE)
	await get_tree().process_frame
	var centre: Vector2 = (hud.control_rects()["stick"] as Rect2).get_center()
	var gas: Vector2 = (hud.control_rects()["primary"] as Rect2).get_center()
	_press(0, centre)
	await get_tree().physics_frame
	_drag(0, centre + Vector2(-50.0, 0.0), Vector2(-50.0, 0.0))
	_press(1, gas)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(Input.is_action_pressed(InputActions.MOVE_LEFT), "the stick is held")
	assert_true(Input.is_action_pressed(InputActions.ACCELERATE), "the gas is held too")
	_release(0, centre + Vector2(-50.0, 0.0))
	_release(1, gas)
	await get_tree().physics_frame
	assert_false(Input.is_action_pressed(InputActions.MOVE_LEFT), "the stick is released")


func test_the_hud_mode_follows_the_car() -> void:
	assert_eq(hud.mode, TouchControls.Mode.ON_FOOT, "the HUD starts on foot")
	player.enter_vehicle(car)
	await get_tree().process_frame
	assert_eq(hud.mode, TouchControls.Mode.IN_VEHICLE, "the HUD turns to driving")
	assert_true(hud.control_rects().has("exit"), "there is an exit button")
	player.exit_vehicle()
	await get_tree().process_frame
	assert_eq(hud.mode, TouchControls.Mode.ON_FOOT, "the HUD goes back to walking")


## Waits until the physics body rests on the floor.
func _settle() -> void:
	for index: int in range(90):
		await get_tree().physics_frame
		if player.is_on_floor():
			return


func test_the_jump_button_lifts_the_player() -> void:
	await _settle()
	var ground := player.global_position.y
	var jump: Vector2 = (hud.control_rects()["primary"] as Rect2).get_center()
	_press(1, jump)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_release(1, jump)
	var peak := ground
	for index: int in range(24):
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	assert_gt(peak, ground + 0.4, "the ZIPLA button leaves the ground")


func test_air_jump_is_refused() -> void:
	await _settle()
	var jump: Vector2 = (hud.control_rects()["primary"] as Rect2).get_center()
	_press(1, jump)
	await get_tree().physics_frame
	Input.action_release(InputActions.JUMP)
	await get_tree().physics_frame
	var rise := player.velocity.y
	assert_gt(rise, 0.0, "the first jump is on its way")
	Input.action_press(InputActions.JUMP)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(InputActions.JUMP)
	assert_lt(player.velocity.y, rise + 0.01, "a second press in the air adds no speed")
	await get_tree().physics_frame
	_release(1, jump)


func test_the_bin_button_only_shows_near_a_car() -> void:
	await _settle()
	player.global_position = car.global_position + Vector3(14.0, 0.0, 0.0)
	hud._probe_nearby()
	assert_false(hud.get_node("Interact").visible, "no car, no BİN button")
	player.global_position = car.global_position + Vector3(2.0, 0.0, 0.0)
	hud._probe_nearby()
	assert_true(hud.get_node("Interact").visible, "a car nearby shows BİN")


func test_the_driving_hud_hides_the_walking_buttons() -> void:
	player.enter_vehicle(car)
	await get_tree().process_frame
	assert_eq((hud.get_node("Primary") as HudButton).text, "GAZ", "gas in the car")
	assert_eq((hud.get_node("Primary") as HudButton).action, InputActions.ACCELERATE)
	assert_true((hud.get_node("Horn") as HudButton).visible, "the horn is in the car")
	player.exit_vehicle()
	await get_tree().process_frame
	assert_eq((hud.get_node("Primary") as HudButton).text, "ZIPLA", "jump on foot")
	assert_false((hud.get_node("Horn") as HudButton).visible, "no horn on foot")


func test_a_mode_change_leaves_no_action_held() -> void:
	_press(0, (hud.control_rects()["stick"] as Rect2).get_center())
	await get_tree().physics_frame
	player.enter_vehicle(car)
	await get_tree().process_frame
	for action: StringName in InputActions.ALL:
		assert_false(Input.is_action_pressed(action), "%s is released on a mode change" % action)


func test_every_hud_rect_is_a_hud_point_for_the_camera() -> void:
	for name: String in [
		"stick",
		"primary",
		"secondary",
		"extra",
		"interact",
		"chat",
		"exit",
		"horn",
		"steer_left",
		"steer_right",
	]:
		var rect: Rect2 = hud.control_rects()[name]
		assert_true(camera.is_hud_point(rect.get_center()), "the camera skips a touch on %s" % name)
	var free_point := Vector2(760.0, 260.0)
	assert_false(camera.is_hud_point(free_point), "the free play area turns the camera")


func test_a_pause_releases_every_held_action() -> void:
	_press(0, (hud.control_rects()["stick"] as Rect2).get_center())
	await get_tree().physics_frame
	pause_menu.pause()
	await get_tree().process_frame
	for action: StringName in InputActions.ALL:
		assert_false(Input.is_action_pressed(action), "%s is released by the pause" % action)
	pause_menu.resume()


func test_four_fingers_open_the_diagnosis_overlay() -> void:
	assert_false(overlay.is_open(), "the overlay starts closed")
	for index: int in range(4):
		_press(index, Vector2(200.0 + float(index) * 40.0, 300.0))
		await get_tree().process_frame
	assert_true(overlay.is_open(), "four fingers open the overlay")
	await get_tree().physics_frame
	await get_tree().process_frame
	assert_string_contains(overlay.report_text(), "hareket", "the action values are shown")
	for index: int in range(4):
		_release(index, Vector2(200.0 + float(index) * 40.0, 300.0))
		await get_tree().process_frame
	overlay.set_open(false)


func test_the_overlay_names_the_control_under_a_point() -> void:
	var centre: Vector2 = (hud.control_rects()["primary"] as Rect2).get_center()
	var names := overlay.controls_under(centre)
	assert_gt(names.size(), 0, "a control is found under the gas button")


func test_every_control_is_inside_the_safe_area_on_common_screens() -> void:
	var screens: Array[Vector2] = [
		Vector2(1080.0, 2400.0),
		Vector2(2400.0, 1080.0),
		Vector2(1920.0, 1080.0),
		Vector2(1280.0, 720.0),
	]
	for size: Vector2 in screens:
		var safe := SafeArea.canvas_rect(size)
		hud.layout_in(size, safe)
		for name: String in hud.control_rects().keys():
			var rect: Rect2 = hud.control_rects()[name]
			assert_true(
				safe.encloses(rect),
				"%s at %dx%d is inside the safe area" % [name, int(size.x), int(size.y)]
			)
