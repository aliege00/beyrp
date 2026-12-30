class_name RaycastVehicle
extends RigidBody3D
## Arcade car built from [RigidBody3D] plus one [RaycastWheel] per wheel.
##
## Input can come from the keyboard/touch ([member input_enabled]) or from a
## script that writes [member throttle] and [member steer]. Everything else in
## the game talks to the car only through this interface, so the physics model
## can change later without touching the player, the camera or the HUD.
##
## All feel numbers live in [member tuning] ([VehicleTuning]), not in this
## script, so they can be changed in the Inspector without a code edit.

signal driver_changed(driver: Node)

const DEFAULT_TUNING: VehicleTuning = preload("res://resources/vehicle_tuning.tres")

## Feel settings: motor, steering, grip, suspension, centre of mass.
@export var tuning: VehicleTuning = DEFAULT_TUNING
## Seconds spent upside down before the car rights itself. 0 turns it off.
@export var rollover_recover_seconds: float = 3.0
## True on a police unit: stealing it is a bigger crime, and police never chase it.
@export var is_police: bool = false

## -1 = full brake/reverse, +1 = full throttle.
var throttle: float = 0.0
## -1 = left, +1 = right. Smoothed toward [member steer_target].
var steer: float = 0.0
var steer_target: float = 0.0
var handbrake: bool = false
## Signed forward speed in m/s. Positive drives forward (-Z of the body).
var speed: float = 0.0
## False while another script or no driver owns the car.
var input_enabled: bool = false
var driver: Node = null

var _wheels: Array[RaycastWheel] = []
var _rollover_time: float = 0.0


func _ready() -> void:
	add_to_group("vehicles")
	if tuning == null:
		tuning = VehicleTuning.new()
	center_of_mass = tuning.center_of_mass
	_wheels = _collect_wheels()


func _physics_process(delta: float) -> void:
	if input_enabled:
		_read_input()
	_update_steer(delta)
	speed = linear_velocity.dot(-global_transform.basis.z)
	_apply_wheels(delta)
	_update_rollover(delta)


## Hands keyboard/touch control to [param new_driver].
func set_driver(new_driver: Node) -> void:
	driver = new_driver
	input_enabled = true
	throttle = 0.0
	steer_target = 0.0
	handbrake = false
	driver_changed.emit(driver)


## Stops the car from reading input. The body keeps its momentum.
func release_driver() -> void:
	driver = null
	input_enabled = false
	throttle = 0.0
	steer_target = 0.0
	handbrake = false
	driver_changed.emit(null)


## True when the car is too fast for a safe exit.
func is_moving_too_fast_to_exit() -> bool:
	return absf(speed) >= VehicleAccess.MAX_EXIT_SPEED_MS


## Sideways grip of [param wheel] this tick, in newtons per (m/s) of slip.
## The handbrake leaves the front alone and almost frees the rear, which is
## what lets the car slide without stopping.
func grip_for(wheel: RaycastWheel) -> float:
	var grip := tuning.lateral_grip * mass * 0.25
	if not wheel.on_road:
		grip *= tuning.offroad_grip_scale
	if handbrake and wheel.rear:
		grip *= tuning.handbrake_grip_scale
	return grip


## Share of the motor force a wheel gets. A wheel off the road loses
## [member VehicleTuning.offroad_drive_scale] of it. 0 for a wheel without drive.
func drive_for(wheel: RaycastWheel) -> float:
	if not wheel.driven:
		return 0.0
	if wheel.on_road:
		return 1.0
	return tuning.offroad_drive_scale


## Puts the car back on its wheels at the same heading and stops it.
func recover_upright() -> void:
	var target := Transform3D(Basis(Vector3.UP, _upright_yaw()), global_position + Vector3.UP * 0.9)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, target)
	PhysicsServer3D.body_set_state(
		get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO
	)
	PhysicsServer3D.body_set_state(
		get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO
	)
	_rollover_time = 0.0


func _upright_yaw() -> float:
	var forward := -global_transform.basis.z
	if Vector2(forward.x, forward.z).length_squared() < 0.0001:
		return rotation.y
	return atan2(-forward.x, -forward.z)


func _update_rollover(delta: float) -> void:
	if rollover_recover_seconds <= 0.0:
		return
	# 0.3 is about 72 degrees: on its side or on its roof.
	if global_transform.basis.y.y > 0.3:
		_rollover_time = 0.0
		return
	_rollover_time += delta
	if _rollover_time >= rollover_recover_seconds:
		recover_upright()


func _collect_wheels() -> Array[RaycastWheel]:
	var wheels: Array[RaycastWheel] = []
	for child: Node in get_children():
		if child is RaycastWheel:
			var wheel := child as RaycastWheel
			wheel.tuning = tuning
			wheel.refresh_geometry()
			wheels.append(wheel)
	return wheels


func _read_input() -> void:
	throttle = Input.get_axis(InputActions.BRAKE, InputActions.ACCELERATE)
	steer_target = Input.get_axis(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT)
	handbrake = Input.is_action_pressed(InputActions.HANDBRAKE)


func _update_steer(delta: float) -> void:
	var speed_ratio := clampf(absf(speed) / tuning.steer_reference_speed, 0.0, 1.0)
	var available := lerpf(1.0, tuning.high_speed_steer_limit, speed_ratio)
	var wanted := steer_target * available
	steer = move_toward(steer, wanted, tuning.steering_rate * delta)


func _apply_wheels(delta: float) -> void:
	if _wheels.is_empty():
		return
	var per_wheel := 1.0 / float(_wheels.size())
	var drive := _drive_force()
	var braking := is_braking()

	for wheel: RaycastWheel in _wheels:
		wheel.apply_steer(steer)
		var grip := grip_for(wheel)
		var grounded := wheel.apply_suspension(self)
		wheel.spin_visual(delta, speed)
		if not grounded:
			continue
		var offset := wheel.get_collision_point() - global_position
		# Forces follow the wheel, not the body: a steered front wheel then
		# pushes the car sideways and turns it, like a real tyre.
		var wheel_forward := -wheel.global_transform.basis.z
		var wheel_side := wheel.global_transform.basis.x
		var side_speed := linear_velocity.dot(wheel_side)
		apply_force(-wheel_side * side_speed * grip, offset)
		if not wheel.on_road:
			# Grass, sand and forest floor drag the car down. Tuned by offroad_drag.
			var loss := clampf(absf(speed) / tuning.max_forward_speed, 0.0, 1.0)
			var drag := -wheel_forward * signf(speed) * tuning.offroad_drag * loss * per_wheel
			if absf(speed) > 0.2:
				apply_force(drag, offset)
		if not wheel.driven:
			continue
		if not is_zero_approx(drive):
			apply_force(wheel_forward * drive * per_wheel * drive_for(wheel), offset)
		if braking and absf(speed) > 0.2:
			var stop := -wheel_forward * signf(speed) * tuning.brake_force * per_wheel
			apply_force(stop, offset)
		elif handbrake and wheel.rear and absf(speed) > 0.2:
			var drag := -wheel_forward * signf(speed) * tuning.handbrake_brake_force * per_wheel
			apply_force(drag, offset)

	var load := clampf(absf(speed) / tuning.max_forward_speed, 0.0, 1.0)
	apply_central_force(-Vector3.UP * tuning.downforce * load)


func _drive_force() -> float:
	if throttle > 0.0:
		if speed < tuning.max_forward_speed:
			return tuning.forward_force * throttle
		return 0.0
	if throttle < 0.0 and speed <= 0.8:
		if speed > -tuning.max_reverse_speed:
			return tuning.reverse_force * throttle
	return 0.0


## True when the foot brake is working: throttle back while rolling forward.
func is_braking() -> bool:
	return throttle < 0.0 and speed > 0.8
