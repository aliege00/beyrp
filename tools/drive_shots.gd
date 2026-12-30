extends Node
## Frame sequence of one controller-only drive in the real game world.
##
##   tools/drive_shots.sh --out=docs/audit/drive
##
## Opens the real game scene, waits for the baked world, puts the starting car
## on the main avenue and drives it with joypad events only (right trigger,
## left trigger, left stick). The camera follows the car from behind. A picture
## is taken at each step and a JSON line tells what the car was doing:
## time, speed, position, wheel on road. The car is frozen for the one or two
## frames of each picture, so the physics does not move while the frame draws.

const MAIN_SCENE: String = "res://scenes/main.tscn"
const CAR_START := Vector3(0.0, 0.9, -515.0)
const TICKS_PER_SECOND: int = 60

var _out: String = "docs/audit/drive"
var _car: RaycastVehicle
var _player: Node3D
var _camera: Camera3D
var _shots: Array[Dictionary] = []
var _sim_time: float = 0.0
var _rt: float = 0.0
var _lt: float = 0.0
var _sx: float = 0.0
var _hb: bool = false
var _sent := {"rt": -1.0, "lt": -1.0, "sx": -1.0, "hb": false}


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")

	Settings.set_world_quality(WorldDetail.Level.LOW)
	# One rendered frame may hold many physics ticks: the machine has no GPU,
	# so a frame takes seconds and the drive must still run at real speed.
	Engine.max_physics_steps_per_frame = 6000
	add_child((load(MAIN_SCENE) as PackedScene).instantiate())
	await _wait_for_world()
	# GameBoot keeps the car frozen until the loading screen has closed.
	var boot_deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < boot_deadline:
		var boot_player := get_tree().get_first_node_in_group(&"player")
		if boot_player != null and not bool(boot_player.get("movement_locked")):
			break
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(1.0).timeout
	for found: Node in find_children("*", "CanvasLayer", true, false):
		(found as CanvasLayer).visible = false
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	if _player != null:
		_player.visible = false
		_player.set("movement_locked", true)
	_car = get_tree().get_first_node_in_group(&"vehicles") as RaycastVehicle
	if _car == null:
		printerr("drive_shots: no car")
		get_tree().quit(1)
		return
	_car.set_driver(self)
	_car.global_position = CAR_START
	_car.global_rotation = Vector3(0.0, PI, 0.0)
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_camera = Camera3D.new()
	_camera.name = "DriveCamera"
	_camera.fov = 60.0
	_camera.near = 0.1
	_camera.far = 700.0
	add_child(_camera)
	_camera.current = true
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("DRIVE_SHOTS " + JSON.stringify(_shots))
	get_tree().quit(0)


func _run() -> void:
	await _drive(0.0, 0.0, 0.0, 0.0, "00_parked")
	_set_input(1.0, 0.0, 0.0)
	await _until(func() -> bool: return _car.speed * 3.6 >= 60.0, 8.0)
	await _snap_while_driving("01_accel_60kmh")
	await _until(func() -> bool: return _car.speed * 3.6 >= 100.0, 8.0)
	await _snap_while_driving("02_accel_100kmh")
	# Lift off and brake with the left trigger down to 45 km/h.
	_set_input(0.0, 1.0, 0.0)
	await _until(func() -> bool: return _car.speed * 3.6 <= 45.0, 6.0)
	await _snap_while_driving("03_brake_lt_to_45kmh")
	# Steer left and back right with the left stick at about 40 km/h. The left
	# trigger is the brake and the reverse together, so it is not used here.
	_set_input(0.0, 0.0, 0.0)
	await _hold_throttle(1.2, 11.0)
	await _steer_left_stick(0.8, -0.4, "04_steer_left_stick_0_4")
	await _steer_left_stick(0.8, 0.5, "05_steer_right_stick_0_5")
	await _steer_left_stick(0.4, 0.0, "")
	# Brake to a standstill.
	_set_input(0.0, 1.0, 0.0)
	await _until(func() -> bool: return absf(_car.speed) < 0.6, 8.0)
	await _drive(0.0, 0.0, 0.0, 0.0, "06_stopped")
	# Full right stick and throttle: turn onto the cross street.
	await _drive(1.6, 1.0, 0.0, 1.0, "07_turn_right_full_stick")
	await _drive(2.0, 1.0, 0.0, 0.0, "08_along_street")
	# Coast with the right stick: leave the street into the city block.
	await _drive(1.8, 0.0, 0.0, 1.0, "09_turn_off_street")
	await _drive(1.6, 1.0, 0.0, 0.0, "10_offroad_grass")
	# Let go: off-road drag slows the car without the brake.
	await _drive(1.2, 0.0, 0.0, 0.0, "11_offroad_coast_drag")


## Holds [param target] m/s with the right trigger only.
func _hold_throttle(seconds: float, target: float, stick: float = 0.0) -> void:
	var ticks := int(round(seconds * float(TICKS_PER_SECOND)))
	for _i: int in range(ticks):
		var rt := 0.0
		if _car.speed < target - 0.3:
			rt = 1.0
		elif _car.speed > target + 0.3:
			rt = 0.0
		_set_input(rt, 0.0, stick)
		await get_tree().physics_frame
		_sim_time += 1.0 / float(TICKS_PER_SECOND)


## Steers with the left stick while the throttle holds [param target] m/s, then
## takes a picture. An empty [param shot_name] takes no picture.
func _steer_left_stick(seconds: float, stick: float, shot_name: String) -> void:
	await _hold_throttle(seconds, 11.0, stick)
	if not shot_name.is_empty():
		await _snap_while_driving(shot_name)


func _drive(seconds: float, rt: float, lt: float, sx: float, shot_name: String) -> void:
	await _step(seconds, rt, lt, sx)
	await _snap(shot_name)


## Runs the physics at a fixed input until [param seconds] of sim time passed.
func _step(seconds: float, rt: float, lt: float, sx: float, hb: bool = false) -> void:
	_set_input(rt, lt, sx, hb)
	var ticks := int(round(seconds * float(TICKS_PER_SECOND)))
	for _i: int in range(ticks):
		await get_tree().physics_frame
		_sim_time += 1.0 / float(TICKS_PER_SECOND)
		_sync_input()


func _until(condition: Callable, max_seconds: float) -> void:
	var ticks := int(max_seconds * float(TICKS_PER_SECOND))
	for _i: int in range(ticks):
		_sync_input()
		if condition.call():
			return
		await get_tree().physics_frame
		_sim_time += 1.0 / float(TICKS_PER_SECOND)


## Takes a picture while driving: the car is frozen for the shot and its
## velocity put back afterwards.
func _snap_while_driving(shot_name: String) -> void:
	var linear := _car.linear_velocity
	var angular := _car.angular_velocity
	_car.freeze = true
	await _snap(shot_name)
	_car.freeze = false
	_car.linear_velocity = linear
	_car.angular_velocity = angular
	_car.sleeping = false


func _snap(shot_name: String) -> void:
	_sync_input()
	var position := _car.global_position
	_camera.global_position = position + Vector3(-1.5, 8.0, -13.0)
	_camera.look_at(position + Vector3(0.0, 0.8, 3.0), Vector3.UP)
	if _player != null:
		# The chunk streamer follows the player; keep it a little ahead of the
		# car, never on top of it (the player body would block the car).
		var forward := -_car.global_transform.basis.z
		_player.global_position = position + forward * 40.0 + Vector3.UP * 0.4
	for _index: int in range(2):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out, shot_name]
	var error := image.save_png(path) if image != null else FAILED
	var wheel := _car.get_node("WheelFL") as RaycastWheel
	var entry := {
		"name": shot_name,
		"t_s": snappedf(_sim_time, 0.01),
		"kmh": snappedf(_car.speed * 3.6, 0.1),
		"x": snappedf(position.x, 0.1),
		"z": snappedf(position.z, 0.1),
		"heading_deg": snappedf(rad_to_deg(wrapf(PI - _car.rotation.y, -PI, PI)), 0.1),
		"steer": snappedf(_car.steer, 0.01),
		"throttle": snappedf(_car.throttle, 0.01),
		"on_road": wheel.on_road,
		"png": path,
	}
	_shots.append(entry)
	print(
		(
			"drive_shots: %s t=%.2f kmh=%.1f pos=(%.1f, %.1f) on_road=%s %s"
			% [
				shot_name,
				entry["t_s"],
				entry["kmh"],
				entry["x"],
				entry["z"],
				str(entry["on_road"]),
				"ok" if error == OK else "error %d" % error,
			]
		)
	)


func _set_input(rt: float, lt: float, sx: float, hb: bool = false) -> void:
	_rt = rt
	_lt = lt
	_sx = sx
	_hb = hb
	_sync_input()


## Sends joypad events only when a value changed.
func _sync_input() -> void:
	if not is_equal_approx(_sent["rt"], _rt):
		_axis(JOY_AXIS_TRIGGER_RIGHT, _rt)
		_sent["rt"] = _rt
	if not is_equal_approx(_sent["lt"], _lt):
		_axis(JOY_AXIS_TRIGGER_LEFT, _lt)
		_sent["lt"] = _lt
	if not is_equal_approx(_sent["sx"], _sx):
		_axis(JOY_AXIS_LEFT_X, _sx)
		_sent["sx"] = _sx
	if _sent["hb"] != _hb:
		_button(JOY_BUTTON_B, _hb)
		_sent["hb"] = _hb
	# A slow frame runs many physics ticks before the next idle frame; without
	# this the queued joypad event would reach the car a whole picture late.
	Input.flush_buffered_events()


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


func _wait_for_world() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as WorldBuilder
	if world == null:
		printerr("drive_shots: no world")
		get_tree().quit(1)
		return
	var deadline := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < deadline:
		if world.npcs != null and (world.baked == null or world.baked.loaded_chunk_count() > 0):
			# Give the chunks around the car a moment to finish streaming in.
			await get_tree().create_timer(4.0).timeout
			return
		await get_tree().create_timer(0.25).timeout
	printerr("drive_shots: world not ready in 240 s")
	get_tree().quit(1)
