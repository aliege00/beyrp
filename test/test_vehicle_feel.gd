extends GutTest
## Feel rules that can be checked without a screen: handbrake grip split,
## rollover recovery and the HUD warning text.

const VehicleScene := preload("res://scenes/vehicle.tscn")
const TouchScene := preload("res://scenes/touch_controls.tscn")


func _rear_wheel(car: RaycastVehicle) -> RaycastWheel:
	return car.get_node("WheelRL") as RaycastWheel


func _front_wheel(car: RaycastVehicle) -> RaycastWheel:
	return car.get_node("WheelFL") as RaycastWheel


func test_handbrake_drops_only_the_rear_grip() -> void:
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	var rear := _rear_wheel(car)
	var front := _front_wheel(car)
	var front_grip := car.grip_for(front)
	var rear_grip := car.grip_for(rear)
	car.handbrake = true
	assert_almost_eq(car.grip_for(front), front_grip, 0.01, "front grip stays")
	assert_almost_eq(
		car.grip_for(rear),
		rear_grip * car.tuning.handbrake_grip_scale,
		0.01,
		"rear grip drops to the handbrake share"
	)


func test_handbrake_alone_does_not_brake_the_car() -> void:
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	car.handbrake = true
	car.throttle = 0.0
	assert_false(car.is_braking(), "the handbrake must not act as the foot brake")
	car.handbrake = false
	car.throttle = -1.0
	car.speed = 10.0
	assert_true(car.is_braking(), "throttle back at speed brakes")


func test_an_upside_down_car_rights_itself_after_3_s() -> void:
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	await get_tree().physics_frame
	car.rotation = Vector3(PI, 0.0, 0.0)
	await get_tree().physics_frame
	assert_lt(car.global_transform.basis.y.y, 0.0, "the car starts on its roof")
	var frames := int(
		(
			(car.rollover_recover_seconds + 0.2)
			* float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))
		)
	)
	for _i: int in range(frames):
		await get_tree().physics_frame
	assert_gt(car.global_transform.basis.y.y, 0.9, "the car is upright again")


func test_exit_blocked_shows_the_warning() -> void:
	var touch: TouchControls = TouchScene.instantiate()
	var player: SandboxPlayer = preload("res://scenes/player.tscn").instantiate()
	add_child_autofree(player)
	add_child_autofree(touch)
	await get_tree().process_frame
	assert_false(touch.is_warning_visible(), "hidden at start")
	player.exit_blocked.emit(9.0)
	assert_true(touch.is_warning_visible(), "the warning shows after a blocked exit")
	assert_eq(TouchControls.WARNING_TEXT, "Yavaşla")


func test_gamepad_covers_the_driving_actions() -> void:
	for action: StringName in [
		InputActions.MOVE_LEFT,
		InputActions.MOVE_RIGHT,
		InputActions.ACCELERATE,
		InputActions.BRAKE,
		InputActions.HANDBRAKE,
		InputActions.INTERACT
	]:
		var joypad := 0
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventJoypadMotion or event is InputEventJoypadButton:
				joypad += 1
		assert_gt(joypad, 0, "%s has a controller binding" % action)


func test_offroad_lowers_grip_and_drive_by_the_tuning_share() -> void:
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	var wheel := _front_wheel(car)
	wheel.on_road = true
	var road_grip := car.grip_for(wheel)
	assert_almost_eq(car.drive_for(wheel), 1.0, 0.001, "full drive on the road")
	wheel.on_road = false
	assert_almost_eq(
		car.grip_for(wheel),
		road_grip * car.tuning.offroad_grip_scale,
		0.01,
		"off-road grip is the tuned share"
	)
	assert_almost_eq(
		car.drive_for(wheel),
		car.tuning.offroad_drive_scale,
		0.001,
		"off-road drive is the tuned share"
	)
	var rear := _rear_wheel(car)
	rear.on_road = true
	assert_almost_eq(car.drive_for(rear), 1.0, 0.001, "a driven rear wheel on the road")


func test_road_layout_tells_road_from_grass() -> void:
	assert_true(WorldLayout.is_road(0.0, -540.0), "main avenue")
	assert_true(WorldLayout.is_road(-4.0, 100.0), "main avenue south")
	assert_true(WorldLayout.is_road(100.0, -480.0), "city street along X")
	assert_true(WorldLayout.is_road(240.0, -500.0), "city street along Z")
	assert_true(WorldLayout.is_road(0.0, WorldLayout.SUBURB_STREET_Z), "suburb street")
	assert_false(WorldLayout.is_road(40.0, -540.0), "city block is off-road")
	assert_false(WorldLayout.is_road(200.0, 100.0), "forest floor is off-road")
	assert_false(WorldLayout.is_road(0.0, 500.0), "beach sand is off-road")
