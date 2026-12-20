extends GutTest
## The delivery loop: pick up, drive, drop, reward.

const PlayerScene := preload("res://scenes/player.tscn")
const VehicleScene := preload("res://scenes/vehicle.tscn")


func _setup(heat: float = 0.0) -> Array:
	var player: SandboxPlayer = PlayerScene.instantiate()
	add_child_autofree(player)
	var wanted := WantedSystem.new()
	add_child_autofree(wanted)
	if heat > 0.0:
		wanted.set_heat(heat)
	var mission := DeliveryMission.new()
	add_child_autofree(mission)
	mission.set_physics_process(false)
	return [player, wanted, mission]


func test_starts_on_the_pickup_stage() -> void:
	var parts := _setup()
	var player: SandboxPlayer = parts[0]
	var mission: DeliveryMission = parts[2]
	player.global_position = Vector3(30.0, 0.2, 30.0)
	mission._physics_process(0.0)
	assert_eq(mission.stage, DeliveryMission.Stage.PICKUP)
	assert_string_contains(mission.hud_text(), "Paketi al")
	assert_string_contains(mission.hud_text(), "m")


func test_reaching_the_pickup_starts_the_delivery() -> void:
	var parts := _setup()
	var player: SandboxPlayer = parts[0]
	var mission: DeliveryMission = parts[2]
	player.global_position = mission.pickup_position
	mission._physics_process(0.0)
	assert_eq(mission.stage, DeliveryMission.Stage.DELIVER)
	assert_string_contains(mission.hud_text(), "Teslim et")


func test_the_drop_needs_a_car() -> void:
	var parts := _setup()
	var player: SandboxPlayer = parts[0]
	var mission: DeliveryMission = parts[2]
	player.global_position = mission.pickup_position
	mission._physics_process(0.0)
	player.global_position = mission.drop_position
	mission._physics_process(0.0)
	assert_eq(mission.stage, DeliveryMission.Stage.DELIVER, "on foot does not deliver")

	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	car.global_position = mission.drop_position
	player.enter_vehicle(car)
	mission._physics_process(0.0)
	assert_eq(mission.stage, DeliveryMission.Stage.DONE, "in a car the drop counts")


func test_the_delivery_pays_by_cooling_the_wanted_heat() -> void:
	var parts := _setup(50.0)
	var player: SandboxPlayer = parts[0]
	var wanted: WantedSystem = parts[1]
	var mission: DeliveryMission = parts[2]
	watch_signals(mission)
	player.global_position = mission.pickup_position
	mission._physics_process(0.0)
	assert_almost_eq(wanted.heat, 50.0, 0.01, "the pickup pays nothing")
	player.global_position = mission.drop_position
	var car: RaycastVehicle = VehicleScene.instantiate()
	car.is_police = true
	add_child_autofree(car)
	car.global_position = mission.drop_position
	player.enter_vehicle(car)
	mission._physics_process(0.0)
	assert_almost_eq(wanted.heat, 50.0 - mission.reward_heat_reduction, 0.01)
	assert_signal_emitted_with_parameters(
		mission, "mission_completed", [mission.reward_heat_reduction]
	)
	assert_string_contains(mission.hud_text(), "tamam")


func test_the_done_line_hides_after_a_while() -> void:
	var parts := _setup()
	var player: SandboxPlayer = parts[0]
	var mission: DeliveryMission = parts[2]
	player.global_position = mission.pickup_position
	mission._physics_process(0.0)
	player.global_position = mission.drop_position
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(car)
	car.global_position = mission.drop_position
	player.enter_vehicle(car)
	mission._physics_process(0.0)
	assert_true(mission.hud_text() != "")
	mission._process(mission.done_seconds + 0.1)
	assert_false(mission.hud_visible(), "the line goes away after the timer")


func test_flat_distance_ignores_height() -> void:
	var near := DeliveryMission.flat_distance(Vector3(0.0, 0.0, 0.0), Vector3(3.0, 10.0, 4.0))
	assert_almost_eq(near, 5.0, 0.01, "only x and z count")
