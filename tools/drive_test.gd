extends Node
## Measures the car with controller input only, and prints one JSON line.
##
##   godot --headless --fixed-fps 60 --path . tools/drive_test.tscn
##
## Every input is a real joypad event (right and left trigger, left stick,
## D-pad, A, B) fed through [method Input.parse_input_event], so the gamepad
## bindings in project.godot are part of what is measured. The car stands on a
## flat test floor; the road it drives on is the main avenue from
## [WorldLayout], so "on road" and "off road" use the real map layout.
##
## Runs: accelerate on the road, brake from speed, analogue steering on the
## road, accelerate off the road, the same off the road with the off-road
## tuning opened up, and a steady full-lock circle off the road.

const VEHICLE_SCENE := preload("res://scenes/vehicle.tscn")
const TICKS_PER_SECOND: int = 60
## Start of the road run, on the main avenue (x = 0), heading north.
const ROAD_START := Vector3(0.0, 1.0, 100.0)
## Start of the off-road run: city block to the east of the avenue.
const OFFROAD_START := Vector3(40.0, 1.0, 100.0)

var _car: RaycastVehicle
var _floor: StaticBody3D
var _tick: int = 0


func _ready() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000.0, 1.0, 2000.0)
	shape.shape = box
	_floor.add_child(shape)
	_floor.position = Vector3(0.0, -0.5, 0.0)
	add_child(_floor)
	var report := {}
	report["bindings"] = await _check_bindings()
	var road := await _run("road", ROAD_START, null)
	var offroad := await _run("offroad", OFFROAD_START, null)
	var open_tuning := VehicleTuning.new()
	open_tuning.offroad_grip_scale = 1.0
	open_tuning.offroad_drive_scale = 1.0
	open_tuning.offroad_drag = 0.0
	offroad["open_tuning"] = await _run("offroad_open", OFFROAD_START, open_tuning)
	offroad["circle"] = await _circle(OFFROAD_START, null)
	offroad["circle_open"] = await _circle(OFFROAD_START, open_tuning)
	report["road"] = road
	report["offroad"] = offroad
	report["handbrake"] = await _handbrake()
	print("DRIVE_RESULT " + JSON.stringify(report))
	get_tree().quit(0)


func _run(label: String, start: Vector3, tuning: VehicleTuning) -> Dictionary:
	var out := {"label": label}
	await _spawn(start, tuning)
	_release_all()
	# Full right trigger: accelerate.
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var t_100 := -1.0
	var t := 0.0
	while t < 15.0:
		await get_tree().physics_frame
		t += 1.0 / float(TICKS_PER_SECOND)
		if t_100 < 0.0 and _car.speed * 3.6 >= 100.0:
			t_100 = t
	out["speed_after_15s_ms"] = snappedf(_car.speed, 0.01)
	out["speed_after_15s_kmh"] = snappedf(_car.speed * 3.6, 0.1)
	out["t_0_100_s"] = snappedf(t_100, 0.01) if t_100 >= 0.0 else -1.0
	out["on_road_at_end"] = WorldLayout.is_road(_car.global_position.x, _car.global_position.z)
	out["wheel_on_road_at_end"] = (_car.get_node("WheelFL") as RaycastWheel).on_road
	# Brake test from the speed reached: release the gas, press left trigger.
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	var v0 := _car.speed
	var from := _car.global_position
	var brake_t := 0.0
	while brake_t < 8.0 and absf(_car.speed) > 0.5:
		await get_tree().physics_frame
		brake_t += 1.0 / float(TICKS_PER_SECOND)
	out["brake_from_ms"] = snappedf(v0, 0.01)
	out["brake_time_s"] = snappedf(brake_t, 0.01)
	out["brake_distance_m"] = snappedf(_car.global_position.distance_to(from), 0.01)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	# Analogue steering on the road: hold 10 m/s, left stick 0.3 for 1.5 s.
	await _spawn(start, tuning)
	_release_all()
	await _hold_speed(10.0, 2.0)
	var x0 := _car.global_position.x
	var yaw0 := _car.rotation.y
	_axis(JOY_AXIS_LEFT_X, -0.3)
	var turn_t := 0.0
	var slip := 0.0
	var on_road := true
	while turn_t < 1.5:
		await get_tree().physics_frame
		turn_t += 1.0 / float(TICKS_PER_SECOND)
		_hold_speed_tick(10.0)
		var right := _car.global_transform.basis.x
		slip = maxf(slip, absf(_car.linear_velocity.dot(right)))
		on_road = on_road and (_car.get_node("WheelFL") as RaycastWheel).on_road
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	out["steer_stick_0_3_yaw_deg"] = snappedf(
		rad_to_deg(wrapf(_car.rotation.y - yaw0, -PI, PI)), 0.1
	)
	out["steer_stick_0_3_side_m"] = snappedf(_car.global_position.x - x0, 0.01)
	out["steer_stick_0_3_on_road"] = on_road
	out["steer_stick_0_3_slip_max_ms"] = snappedf(slip, 0.01)
	# D-pad steering must give the same full lock as the stick.
	out["steer_dpad_left"] = await _steer_with_dpad(-1)
	out["steer_stick_left"] = await _stick_full(-1)
	_cleanup()
	return out


func _steer_with_dpad(direction: int) -> float:
	await _spawn(ROAD_START, null)
	_release_all()
	await _hold_speed(8.0, 1.5)
	if direction < 0:
		_button(JOY_BUTTON_DPAD_LEFT, true)
	else:
		_button(JOY_BUTTON_DPAD_RIGHT, true)
	for _i: int in range(12):
		await get_tree().physics_frame
		_hold_speed_tick(8.0)
	var value := _car.steer
	_button(JOY_BUTTON_DPAD_LEFT, false)
	_button(JOY_BUTTON_DPAD_RIGHT, false)
	_cleanup()
	return snappedf(value, 0.01)


func _stick_full(direction: int) -> float:
	await _spawn(ROAD_START, null)
	_release_all()
	await _hold_speed(8.0, 1.5)
	_axis(JOY_AXIS_LEFT_X, float(direction))
	for _i: int in range(12):
		await get_tree().physics_frame
		_hold_speed_tick(8.0)
	var value := _car.steer
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_cleanup()
	return snappedf(value, 0.01)


## Full lock circle: hold 10 m/s with a full left stick for 7 s, then report the
## steady yaw rate and the radius. Runs off the road, so the off-road grip
## settings are what is measured.
func _circle(start: Vector3, tuning: VehicleTuning) -> Dictionary:
	await _spawn(start, tuning)
	_release_all()
	await _hold_speed(8.0, 2.0)
	_axis(JOY_AXIS_LEFT_X, -0.35)
	for _i: int in range(240):
		await get_tree().physics_frame
		_hold_speed_tick(8.0)
	var sum_yaw := 0.0
	var sum_speed := 0.0
	var count := 0
	for _i: int in range(180):
		await get_tree().physics_frame
		_hold_speed_tick(8.0)
		sum_yaw += absf(_car.angular_velocity.y)
		sum_speed += absf(_car.speed)
		count += 1
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var yaw_rate := sum_yaw / float(count)
	var speed := sum_speed / float(count)
	var radius := speed / maxf(yaw_rate, 0.0001)
	var out := {
		"yaw_rate_deg_s": snappedf(rad_to_deg(yaw_rate), 0.1),
		"radius_m": snappedf(radius, 0.01),
		"speed_ms": snappedf(speed, 0.01),
		"on_road_at_start": WorldLayout.is_road(start.x, start.z),
	}
	_cleanup()
	return out


## At 12 m/s down the road: steer left for 1 s with and without the handbrake
## button (B), and compare the yaw.
func _handbrake() -> Dictionary:
	var out := {}
	for brake: bool in [false, true]:
		await _spawn(ROAD_START, null)
		_release_all()
		await _hold_speed(12.0, 2.0)
		_axis(JOY_AXIS_LEFT_X, -0.5)
		var yaw0 := _car.rotation.y
		for i: int in range(45):
			await get_tree().physics_frame
			_hold_speed_tick(12.0)
			if i == 6 and brake:
				_button(JOY_BUTTON_B, true)
		_axis(JOY_AXIS_LEFT_X, 0.0)
		_button(JOY_BUTTON_B, false)
		_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		out["with_handbrake" if brake else "plain"] = snappedf(
			rad_to_deg(wrapf(_car.rotation.y - yaw0, -PI, PI)), 0.1
		)
		_cleanup()
	return out


func _check_bindings() -> Dictionary:
	var out := {}
	# Joypad events reach the InputMap on a later input flush.
	await _settle()
	_button(JOY_BUTTON_A, true)
	await _settle()
	out["A_interact"] = Input.is_action_pressed(InputActions.INTERACT)
	_button(JOY_BUTTON_A, false)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _settle()
	out["RT_accelerate"] = snappedf(Input.get_action_strength(InputActions.ACCELERATE), 0.01)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _settle()
	out["LT_brake"] = snappedf(Input.get_action_strength(InputActions.BRAKE), 0.01)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_axis(JOY_AXIS_LEFT_X, -1.0)
	await _settle()
	out["stick_left"] = snappedf(
		Input.get_axis(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT), 0.01
	)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _settle()
	out["stick_right"] = snappedf(
		Input.get_axis(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT), 0.01
	)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_button(JOY_BUTTON_B, true)
	await _settle()
	out["B_handbrake"] = Input.is_action_pressed(InputActions.HANDBRAKE)
	_button(JOY_BUTTON_B, false)
	await _settle()
	return out


## Waits two frames so a joypad event has reached the action state.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _spawn(start: Vector3, tuning: VehicleTuning) -> void:
	_cleanup()
	_car = VEHICLE_SCENE.instantiate() as RaycastVehicle
	if tuning != null:
		_car.tuning = tuning
	add_child(_car)
	_car.global_position = start
	_car.global_rotation = Vector3.ZERO
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_car.set_driver(self)
	for _i: int in range(90):
		await get_tree().physics_frame


func _cleanup() -> void:
	if _car != null:
		_release_all()
		_car.queue_free()
		_car = null


func _hold_speed(target: float, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += 1.0 / float(TICKS_PER_SECOND)
		_hold_speed_tick(target)


func _hold_speed_tick(target: float) -> void:
	if _car == null:
		return
	if _car.speed < target - 0.3:
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	elif _car.speed > target + 0.3:
		_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = -1
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func _button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button
	event.pressed = pressed
	event.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


func _release_all() -> void:
	for axis: JoyAxis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_LEFT_X]:
		_axis(axis, 0.0)
	for button: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_B]:
		_button(button, false)
