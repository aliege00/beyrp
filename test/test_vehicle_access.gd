extends GutTest
## Rules for getting in and out of a car, plus one check with the real player
## and vehicle scenes.

const PlayerScene := preload("res://scenes/player.tscn")
const VehicleScene := preload("res://scenes/vehicle.tscn")


func _car_at(position: Vector3) -> Node3D:
	var car := Node3D.new()
	car.position = position
	add_child_autofree(car)
	return car


func test_find_nearest_returns_closest_car_in_range() -> void:
	var near := _car_at(Vector3(2.0, 0.0, 0.0))
	var far := _car_at(Vector3(4.0, 0.0, 0.0))
	var candidates: Array[Node3D] = [far, near]
	var found := VehicleAccess.find_nearest(Vector3.ZERO, candidates)
	assert_eq(found, near, "the 2 m car wins over the 4 m car")


func test_find_nearest_ignores_cars_beyond_4_6_m() -> void:
	var car := _car_at(Vector3(4.7, 0.0, 0.0))
	var candidates: Array[Node3D] = [car]
	assert_null(VehicleAccess.find_nearest(Vector3.ZERO, candidates), "4.7 m is out of range")
	assert_false(VehicleAccess.is_in_enter_range(Vector3.ZERO, car))


func test_find_nearest_accepts_exactly_4_6_m() -> void:
	var car := _car_at(Vector3(4.6, 0.0, 0.0))
	var candidates: Array[Node3D] = [car]
	assert_true(VehicleAccess.is_in_enter_range(Vector3.ZERO, car), "4.6 m is in range")
	assert_eq(VehicleAccess.find_nearest(Vector3.ZERO, candidates), car)


func test_find_nearest_returns_null_for_empty_list() -> void:
	var candidates: Array[Node3D] = []
	assert_null(VehicleAccess.find_nearest(Vector3.ZERO, candidates))


func test_exit_is_allowed_below_6_m_s() -> void:
	assert_true(VehicleAccess.can_exit(0.0))
	assert_true(VehicleAccess.can_exit(5.9))
	assert_true(VehicleAccess.can_exit(-5.9), "reverse speed counts as speed")


func test_exit_is_blocked_at_or_above_6_m_s() -> void:
	assert_false(VehicleAccess.can_exit(6.0))
	assert_false(VehicleAccess.can_exit(12.5))
	assert_false(VehicleAccess.can_exit(-6.0))


func test_player_enters_a_near_car_and_exits_when_slow() -> void:
	var player: SandboxPlayer = PlayerScene.instantiate()
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(player)
	add_child_autofree(car)
	car.global_position = Vector3.ZERO
	player.global_position = Vector3(2.0, 0.0, 0.0)

	assert_true(player.enter_nearest_vehicle(), "the car is 2 m away")
	assert_eq(player.current_vehicle, car)
	assert_true(car.input_enabled, "the player now drives the car")
	assert_false(player.visible, "the player model is hidden while driving")

	car.speed = 7.0
	assert_false(player.exit_vehicle(), "no exit at 7 m/s")
	assert_eq(player.current_vehicle, car, "still in the car after a blocked exit")

	car.speed = 3.0
	assert_true(player.exit_vehicle(), "exit at 3 m/s is allowed")
	assert_null(player.current_vehicle)
	assert_true(player.visible, "the player model is visible again")
	assert_false(car.input_enabled, "the car stops reading input")
