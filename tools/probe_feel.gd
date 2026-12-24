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

	# 2) Turn at 12 m/s with the handbrake, at several rear grip scales.
	Input.action_release("accelerate")
	for label: String in ["none", "hard", "medium", "soft"]:
		var scale := {"none": 1.0, "hard": 0.15, "medium": 0.3, "soft": 0.5}[label] as float
		car.tuning.handbrake_grip_scale = scale
		await _place_moving(car, 12.0)
		Input.action_press("move_right")
		if label != "none":
			Input.action_press("handbrake")
		var yaw_before := car.rotation.y
		await _wait_seconds(1.2)
		var yaw_delta := absf(wrapf(car.rotation.y - yaw_before, -PI, PI))
		print(
			(
				"PROBE drift %s (scale %.2f): yaw=%.1f deg slip=%.1f deg speed=%.1f m/s"
				% [label, scale, rad_to_deg(yaw_delta), _slip_degrees(car), car.speed]
			)
		)
		Input.action_release("move_right")
		Input.action_release("handbrake")
	car.tuning.handbrake_grip_scale = 0.15
	var steer_deg := rad_to_deg((car.get_node("WheelFL") as Node3D).rotation.y)
	print("PROBE steer: front wheel yaw=%.1f deg right after the last turn" % steer_deg)

	# 3) Rollover recovery.
	car.rotation = Vector3(PI, 0.4, 0.0)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await _wait_seconds(1.0)
	print("PROBE rollover at 1 s: basis.y.y=%.2f" % car.global_transform.basis.y.y)
	await _wait_seconds(2.6)
	print("PROBE rollover at 3.6 s: basis.y.y=%.2f" % car.global_transform.basis.y.y)
	get_tree().quit()


## Puts the car at the origin, heading -Z, moving forward at [param speed].
func _place_moving(car: RaycastVehicle, speed: float) -> void:
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0))
	car.linear_velocity = Vector3(0.0, 0.0, -speed)
	car.angular_velocity = Vector3.ZERO
	await get_tree().physics_frame


func _wait_seconds(seconds: float) -> void:
	var ticks := int(
		seconds * float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))
	)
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
