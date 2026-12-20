extends GutTest
## Wanted heat: crimes, the double-count lock, star thresholds and decay.

const VehicleScene := preload("res://scenes/vehicle.tscn")
const PlayerScene := preload("res://scenes/player.tscn")


func _system() -> WantedSystem:
	var wanted := WantedSystem.new()
	add_child_autofree(wanted)
	return wanted


func test_stealing_a_car_adds_one_star() -> void:
	var wanted := _system()
	var added := wanted.report_crime(WantedSystem.CRIME_VEHICLE_THEFT, true)
	assert_almost_eq(added, 22.0, 0.01, "the crime table gives 22 heat")
	assert_almost_eq(wanted.heat, 22.0, 0.01)
	assert_eq(wanted.stars, 1, "22 heat is the first star")
	assert_true(wanted.is_wanted())


func test_the_same_crime_counts_once_inside_the_cooldown() -> void:
	var wanted := _system()
	assert_almost_eq(wanted.report_crime(WantedSystem.CRIME_RAM_VEHICLE, true), 18.0, 0.01)
	assert_almost_eq(
		wanted.report_crime(WantedSystem.CRIME_RAM_VEHICLE, true),
		0.0,
		0.01,
		"the second hit inside 0.65 s adds nothing"
	)
	assert_almost_eq(wanted.heat, 18.0, 0.01)
	var other := wanted.report_crime(WantedSystem.CRIME_RAM_POLICE, true)
	assert_almost_eq(other, 30.0, 0.01, "a different crime still counts")
	assert_almost_eq(wanted.heat, 48.0, 0.01)


func test_the_lock_opens_after_the_cooldown() -> void:
	var wanted := _system()
	wanted.report_crime(WantedSystem.CRIME_RAM_VEHICLE, true)
	wanted.tick(wanted.rules.duplicate_cooldown_seconds + 0.01, true)
	assert_almost_eq(
		wanted.report_crime(WantedSystem.CRIME_RAM_VEHICLE, true),
		18.0,
		0.01,
		"the same crime counts again after the lock"
	)


func test_an_unwitnessed_crime_gives_only_the_share() -> void:
	var wanted := _system()
	var added := wanted.report_crime(WantedSystem.CRIME_VEHICLE_THEFT, false)
	assert_almost_eq(added, 22.0 * 0.35, 0.01, "35 percent without a witness")
	assert_almost_eq(wanted.heat, 7.7, 0.01)
	assert_eq(wanted.stars, 0, "7.7 heat is still zero stars")


func test_star_thresholds_map_the_heat() -> void:
	var wanted := _system()
	assert_eq(wanted.rules.stars_for(0.0), 0)
	assert_eq(wanted.rules.stars_for(19.9), 0)
	assert_eq(wanted.rules.stars_for(20.0), 1)
	assert_eq(wanted.rules.stars_for(40.0), 2)
	assert_eq(wanted.rules.stars_for(99.9), 4)
	assert_eq(wanted.rules.stars_for(100.0), 5)
	assert_almost_eq(wanted.rules.heat_for_stars(2), 40.0, 0.01)


func test_heat_never_goes_above_the_maximum() -> void:
	var wanted := _system()
	for _i: int in range(10):
		wanted.report_crime(WantedSystem.CRIME_VEHICLE_THEFT, true)
		wanted.tick(1.0, true)
	assert_almost_eq(wanted.heat, wanted.rules.max_heat, 0.01)
	assert_eq(wanted.stars, 5)


func test_heat_decays_only_while_the_police_do_not_see_the_player() -> void:
	var wanted := _system()
	wanted.report_crime(WantedSystem.CRIME_VEHICLE_THEFT, true)
	var start := wanted.heat

	wanted.tick(1.0, true)
	assert_almost_eq(wanted.heat, start, 0.01, "seen: no decay")

	wanted.tick(2.0, false)
	assert_almost_eq(wanted.heat, start, 0.01, "3 s unseen: the 5 s delay is not over")

	wanted.tick(1.5, false)
	assert_almost_eq(wanted.heat, start, 0.01, "4.5 s unseen: still inside the delay")

	wanted.tick(1.0, false)
	var expected := start - wanted.rules.decay_per_second
	assert_almost_eq(wanted.heat, expected, 0.01, "unseen and delayed: heat falls")


func test_seeing_the_player_resets_the_decay_timer() -> void:
	var wanted := _system()
	wanted.report_crime(WantedSystem.CRIME_VEHICLE_THEFT, true)
	wanted.tick(wanted.rules.decay_delay_seconds + 0.5, false)
	var low := wanted.heat
	wanted.tick(1.0, true)
	wanted.tick(1.0, false)
	assert_almost_eq(wanted.heat, low, 0.01, "the delay starts again after a sighting")


func test_set_stars_and_clear() -> void:
	var wanted := _system()
	wanted.set_stars(3)
	assert_eq(wanted.stars, 3)
	assert_almost_eq(wanted.heat, 60.0, 0.01)
	wanted.clear()
	assert_eq(wanted.stars, 0)
	assert_almost_eq(wanted.heat, 0.0, 0.01)
	assert_false(wanted.is_wanted())


func test_the_player_stealing_a_car_reports_the_crime() -> void:
	var player: SandboxPlayer = PlayerScene.instantiate()
	var car: RaycastVehicle = VehicleScene.instantiate()
	add_child_autofree(player)
	add_child_autofree(car)
	car.global_position = Vector3.ZERO
	player.global_position = Vector3(2.0, 0.0, 0.0)
	var wanted := WantedSystem.new()
	add_child_autofree(wanted)
	assert_almost_eq(wanted.heat, 0.0, 0.01, "no heat before the theft")
	assert_true(player.enter_nearest_vehicle(), "the player gets in")
	assert_almost_eq(wanted.heat, 22.0, 0.01, "getting in reports the theft")


func test_stealing_a_police_car_is_not_this_crime() -> void:
	var player: SandboxPlayer = PlayerScene.instantiate()
	var car: RaycastVehicle = VehicleScene.instantiate()
	car.is_police = true
	add_child_autofree(player)
	add_child_autofree(car)
	car.global_position = Vector3.ZERO
	player.global_position = Vector3(2.0, 0.0, 0.0)
	var wanted := WantedSystem.new()
	add_child_autofree(wanted)
	player.enter_nearest_vehicle()
	assert_eq(wanted.heat, 0.0, "a police unit reports no civilian theft")
