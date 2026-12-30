extends GutTest
## The car reads all its feel numbers from one resource. These tests stop a
## refactor from silently changing the tuned defaults.

const TUNING_PATH := "res://resources/vehicle_tuning.tres"
const VehicleScene := preload("res://scenes/vehicle.tscn")


func test_resource_defaults_match_the_agreed_values() -> void:
	var tuning := VehicleTuning.new()
	assert_almost_eq(tuning.forward_force, 9000.0, 0.01)
	assert_almost_eq(tuning.max_forward_speed, 30.0, 0.01)
	assert_almost_eq(tuning.steer_angle_deg, 28.0, 0.01)
	assert_almost_eq(tuning.spring_stiffness, 34000.0, 0.01)
	assert_almost_eq(tuning.spring_damping, 3600.0, 0.01)
	assert_almost_eq(tuning.lateral_grip, 7.0, 0.01)
	assert_almost_eq(tuning.handbrake_grip_scale, 0.15, 0.01)
	assert_almost_eq(tuning.offroad_grip_scale, 0.55, 0.01)
	assert_almost_eq(tuning.offroad_drive_scale, 0.6, 0.01)
	assert_almost_eq(tuning.offroad_drag, 1600.0, 0.01)
	assert_eq(tuning.center_of_mass, Vector3(0.0, -0.25, 0.0))


func test_saved_tuning_file_matches_the_script_defaults() -> void:
	var saved: VehicleTuning = load(TUNING_PATH) as VehicleTuning
	var fresh := VehicleTuning.new()
	assert_not_null(saved, "%s must load" % TUNING_PATH)
	if saved == null:
		return
	assert_almost_eq(saved.forward_force, fresh.forward_force, 0.01)
	assert_almost_eq(saved.brake_force, fresh.brake_force, 0.01)
	assert_almost_eq(saved.max_forward_speed, fresh.max_forward_speed, 0.01)
	assert_almost_eq(saved.steer_angle_deg, fresh.steer_angle_deg, 0.01)
	assert_almost_eq(saved.steering_rate, fresh.steering_rate, 0.01)
	assert_almost_eq(saved.lateral_grip, fresh.lateral_grip, 0.01)
	assert_almost_eq(saved.spring_stiffness, fresh.spring_stiffness, 0.01)
	assert_almost_eq(saved.spring_damping, fresh.spring_damping, 0.01)
	assert_almost_eq(saved.offroad_grip_scale, fresh.offroad_grip_scale, 0.01)
	assert_almost_eq(saved.offroad_drive_scale, fresh.offroad_drive_scale, 0.01)
	assert_almost_eq(saved.offroad_drag, fresh.offroad_drag, 0.01)
	assert_eq(saved.center_of_mass, fresh.center_of_mass)


func test_car_hands_the_tuning_to_every_wheel() -> void:
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	var wheels: Array[RaycastWheel] = []
	for child: Node in car.get_children():
		if child is RaycastWheel:
			wheels.append(child as RaycastWheel)
	assert_eq(wheels.size(), 4, "the scene has four wheels")
	for wheel: RaycastWheel in wheels:
		assert_eq(wheel.tuning, car.tuning, "the wheel reads the car's tuning")
		assert_almost_eq(
			wheel.target_position.y,
			-(car.tuning.spring_rest_length + car.tuning.wheel_radius),
			0.001,
			"the ray goes through the spring and the wheel"
		)
	assert_eq(car.center_of_mass, car.tuning.center_of_mass)
