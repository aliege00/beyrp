extends Node3D
## Headless feel probe. Run it with:
##   godot --headless --path . -s tools/probe_feel.gd
## It builds a flat floor, drops the car on it and prints measured numbers.

const VehicleScene := preload("res://scenes/vehicle.tscn")


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	add_child(floor_body)

	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child(car)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 1) Straight line acceleration. The car reads input actions, so press them.
	car.input_enabled = true
	Input.action_press("accelerate")
	await _wait_seconds(2.0)
	var spin := (car.get_node("WheelFL/Spin") as Node3D).rotation.x
	print("PROBE accel: speed=%.2f m/s after 2 s, spin_x=%.2f rad" % [car.speed, spin])
	print("PROBE upright: basis.y.y=%.3f" % car.global_transform.basis.y.y)

	# 2) Handbrake drift: hold right steer at speed, with and without handbrake.
	Input.action_press("move_right")
	var yaw_before := car.rotation.y
	await _wait_seconds(1.2)
	var yaw_grip := absf(wrapf(car.rotation.y - yaw_before, -PI, PI))
	var slip_grip := _slip_degrees(car)

	yaw_before = car.rotation.y
	Input.action_press("handbrake")
	await _wait_seconds(1.2)
	var yaw_drift := absf(wrapf(car.rotation.y - yaw_before, -PI, PI))
	var slip_drift := _slip_degrees(car)
	Input.action_release("handbrake")
	Input.action_release("move_right")
	Input.action_release("accelerate")
	print("PROBE drift: yaw grip=%.1f deg drift=%.1f deg" % [rad_to_deg(yaw_grip), rad_to_deg(yaw_drift)])
	print("PROBE drift: slip grip=%.1f deg drift=%.1f deg" % [slip_grip, slip_drift])

	# 3) Rollover recovery.
	car.rotation = Vector3(PI, 0.4, 0.0)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await _wait_seconds(1.0)
	print("PROBE rollover at 1 s: basis.y.y=%.2f" % car.global_transform.basis.y.y)
	await _wait_seconds(2.6)
	print("PROBE rollover at 3.6 s: basis.y.y=%.2f" % car.global_transform.basis.y.y)
	get_tree().quit()


func _wait_seconds(seconds: float) -> void:
	var ticks := int(seconds * float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")))
	for _i: int in range(ticks):
		await get_tree().physics_frame


func _slip_degrees(car: RaycastVehicle) -> float:
	var forward := -car.global_transform.basis.z
	var velocity := car.linear_velocity
	velocity.y = 0.0
	if velocity.length() < 1.0:
		return 0.0
	var along := rad_to_deg(forward.angle_to(velocity.normalized()))
	return minf(along, 90.0)
