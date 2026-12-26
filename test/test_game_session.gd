extends GutTest
## GameSession: a slot becomes a running world with a spawn point, money, a car,
## a clock and a police level, and the live values go back into the same slot.

const TEST_DIR: String = "user://test_session_saves"


func before_each() -> void:
	SaveManager.save_dir = TEST_DIR
	_wipe()
	SaveManager.ensure_dir()
	GameSession.stop()
	GameSession.last_error = ""


func after_each() -> void:
	get_tree().paused = false
	_wipe()
	SaveManager.save_dir = SaveManager.SAVE_DIR
	GameSession.stop()
	GameSession.last_error = ""


func _wipe() -> void:
	var folder := DirAccess.open(TEST_DIR)
	if folder == null:
		return
	for file: String in folder.get_files():
		folder.remove(file)
	DirAccess.remove_absolute(TEST_DIR)


func _record() -> Dictionary:
	return {
		"world_name": "Liman",
		"difficulty": "Zor",
		"police_level": 3,
		"weapons": ["pistol", "bat"],
		"home": "tepe_villa",
		"car": "spor",
		"job": "taksi",
		"marital_status": "Evli",
		"character_profile": ProfileStore.for_save(),
	}


func _fake_player(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.add_to_group("player")
	node.position = at
	add_child_autofree(node)
	return node


func test_a_full_slot_starts_a_world_with_its_home_and_car() -> void:
	assert_true(SaveManager.save_slot(0, _record()), "the slot is written")
	assert_true(GameSession.start_from_slot(0), "the session starts")
	assert_true(GameSession.active, "the session is active")
	assert_eq(GameSession.slot, 0, "the session knows its slot")
	assert_eq(GameSession.money, 400, "the taxi job gives 400 at the start")
	assert_eq(GameSession.max_wanted, 3, "the police level is kept")
	assert_eq(GameSession.spawn_position, Vector3(450.0, 0.3, -202.0), "the villa spawn point")
	assert_eq(GameSession.vehicle_id, "spor", "the chosen car is kept")
	assert_eq(GameSession.vehicle_position, Vector3(450.0, 0.8, -212.0), "the car point")
	assert_false(GameSession.profile.is_empty(), "the slot profile is worn")
	assert_eq(GameSession.world_settings["marital_status"], "Evli", "the marital status is kept")
	assert_eq(GameSession.world_settings["weapons"], ["pistol", "bat"], "the weapon ids are kept")
	assert_eq(GameSession.difficulty().label, "Zor", "the difficulty resource is found")
	assert_almost_eq(GameSession.difficulty().money_multiplier, 0.8, 0.001, "the Zor money scale")


func test_an_apartment_home_is_known_at_start() -> void:
	var record := _record()
	record["home"] = "merkez_daire"
	assert_true(SaveManager.save_slot(1, record), "the slot is written")
	assert_true(GameSession.start_from_slot(1), "the session starts")
	assert_true(GameSession.spawn_from_world, "the flat floor is read from the world")
	assert_eq(GameSession.home().kind, "apartment", "the home is a flat")


func test_a_broken_slot_fails_with_a_message_and_no_crash() -> void:
	var file := FileAccess.open(SaveManager.slot_path(0), FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var started := GameSession.start_from_slot(0)
	assert_false(started, "the session does not start")
	assert_false(GameSession.active, "no world is running")
	assert_false(GameSession.last_error.is_empty(), "there is a message for the player")


func test_a_slot_with_an_unknown_home_fails() -> void:
	var record := _record()
	record["home"] = "olmayan_ev"
	assert_true(SaveManager.save_slot(2, record), "the slot is written")
	assert_false(GameSession.start_from_slot(2), "the session does not start")
	assert_false(GameSession.last_error.is_empty(), "the reason is kept")


func test_save_then_load_keeps_position_money_and_car() -> void:
	assert_true(SaveManager.save_slot(0, _record()), "the slot is written")
	assert_true(GameSession.start_from_slot(0), "the session starts")
	var player := _fake_player(Vector3(120.5, 0.3, -300.25))
	player.rotation.y = 1.25
	var car := Node3D.new()
	car.add_to_group("vehicles")
	car.position = Vector3(130.0, 0.8, -310.0)
	car.rotation.y = 0.5
	add_child_autofree(car)
	GameSession.money = 1234
	GameSession.clock_minutes = 615.0
	GameSession.inside_vehicle = true
	assert_true(GameSession.save(), "the save is written")
	GameSession.stop()
	player.queue_free()
	car.queue_free()
	await get_tree().process_frame
	assert_true(GameSession.start_from_slot(0), "the world loads again")
	assert_almost_eq(GameSession.spawn_position.x, 120.5, 0.01, "the saved x")
	assert_almost_eq(GameSession.spawn_position.z, -300.25, 0.01, "the saved z")
	assert_almost_eq(GameSession.spawn_yaw, 1.25, 0.001, "the saved heading")
	assert_almost_eq(GameSession.vehicle_position.x, 130.0, 0.01, "the saved car x")
	assert_almost_eq(GameSession.vehicle_yaw, 0.5, 0.001, "the saved car heading")
	assert_true(GameSession.inside_vehicle, "the car was occupied")
	assert_eq(GameSession.money, 1234, "the money came back")
	assert_eq(int(GameSession.clock_minutes), 615, "the clock came back")


func test_a_version_one_save_is_migrated() -> void:
	var file := FileAccess.open(SaveManager.slot_path(1), FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "world_name": "Eski", "weapons": ["pistol"]}))
	file.close()
	var loaded := SaveManager.load_slot(1)
	assert_eq(int(loaded.get("version", 0)), SaveManager.SAVE_VERSION, "the version is raised")
	assert_true(loaded.get("state") is Dictionary, "the state block was added")
	assert_eq(loaded["state"]["inventory"], ["pistol"], "the weapons became the inventory")


func test_an_apartment_spawn_is_the_flat_floor() -> void:
	var world := WorldBuilder.new()
	world.build_on_ready = false
	add_child_autofree(world)
	world.apartments = [{"living": Vector3(4.0, 3.0, -548.0), "yaw": 0.0}]
	var home := GameSession.STARTS.home_for("merkez_daire")
	var point := GameSession.resolve_spawn(home, world)
	assert_almost_eq(point.x, 4.0, 0.01, "the flat x")
	assert_almost_eq(point.y, 3.25, 0.01, "the flat floor plus the body offset")
	assert_almost_eq(point.z, -548.0, 0.01, "the flat z")


func test_a_dev_session_has_no_slot_and_no_police() -> void:
	GameSession.begin_dev_session()
	assert_true(GameSession.active, "the dev session runs")
	assert_eq(GameSession.slot, -1, "it has no slot")
	assert_eq(GameSession.max_wanted, 0, "no police")
	assert_false(GameSession.save(false), "a dev session is not saved into a slot")
