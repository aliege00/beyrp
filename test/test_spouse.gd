extends GutTest
## The spouse side: the look builder, the daily plan, the bed flow and the
## carry rule. The body is not built here (no GPU, slow assets); the controller
## logic is driven with a bare [Spouse] node, which is all the bed flow and the
## carry rule touch.

const TEST_DIR: String = "user://test_saves_marriage"


func before_each() -> void:
	SaveManager.save_dir = TEST_DIR
	_wipe()
	SaveManager.ensure_dir()


func after_each() -> void:
	_wipe()
	SaveManager.save_dir = SaveManager.SAVE_DIR
	GameSession.stop()


func _wipe() -> void:
	var folder := DirAccess.open(TEST_DIR)
	if folder == null:
		return
	for file: String in folder.get_files():
		folder.remove(file)
	DirAccess.remove_absolute(TEST_DIR)


func _married_session() -> void:
	GameSession.world_settings = {
		"marital_status": "Evli",
		"spouse_gender": "female",
		"spouse_look": "sade",
		"home": "liman_evi",
	}
	GameSession.clock_minutes = 600.0
	GameSession.day = 3
	GameSession.relationship = Relationship.new()
	GameSession.money = 100


func _controller() -> SpouseController:
	var controller := SpouseController.new()
	controller.spouse_enabled = false
	add_child_autofree(controller)
	var spouse := Spouse.new()
	add_child_autofree(spouse)
	controller.spouse = spouse
	var bed := InteractionSlot.make("Bed", InteractionSlot.Kind.BED, Vector3(0.0, 0.0, 0.0), 0.0)
	controller.add_child(bed)
	controller._slots["bed"] = bed
	return controller


func test_the_spouse_look_is_a_valid_profile() -> void:
	var look := SpouseProfile.make("female", "sik", 1234)
	assert_eq(look["gender"], "female", "the chosen gender is kept")
	var repaired := ProfileStore.validated(look)
	assert_eq(repaired, look, "the catalog accepted every garment")
	var male := SpouseProfile.make("male", "spor", 99)
	assert_eq(male["gender"], "male", "the other gender builds too")
	assert_eq(SpouseProfile.opposite("male"), "female", "the default is the opposite gender")
	assert_eq(SpouseProfile.opposite("female"), "male", "both ways")


func test_the_plan_follows_the_clock() -> void:
	assert_eq(Spouse.plan_for(2), &"sleep", "night is sleep")
	assert_eq(Spouse.plan_for(9), &"home", "morning is at home")
	assert_eq(Spouse.plan_for(13), &"market", "noon is the market")
	assert_eq(Spouse.plan_for(17), &"beach", "late afternoon is the beach")
	assert_eq(Spouse.plan_for(21), &"home", "evening is home")


func test_the_bed_flow_fades_skips_time_and_heals() -> void:
	_married_session()
	var controller := _controller()
	var before_minutes := GameSession.clock_minutes
	var before_love := GameSession.relationship.love
	var result := controller.bed_flow()
	assert_true(bool(result.get("ok", false)), "the bed flow runs")
	assert_almost_eq(
		GameSession.clock_minutes,
		fposmod(before_minutes + SpouseController.BED_SKIP_MINUTES, 1440.0),
		0.01,
		"two and a half hours passed"
	)
	assert_gt(GameSession.relationship.love, before_love, "love went up")
	assert_almost_eq(
		GameSession.relationship.gained_today,
		float(result.get("added", 0.0)),
		0.01,
		"the gain is the one the relationship gave"
	)


func test_the_bed_is_once_a_day() -> void:
	_married_session()
	var controller := _controller()
	var first := controller.bed_flow()
	assert_true(bool(first.get("ok", false)), "first use works")
	var second := controller.bed_flow()
	assert_false(bool(second.get("ok", true)), "the second use on the same day is refused")
	assert_eq(str(second.get("reason", "")), "used", "the reason is the used bed")


func test_carrying_blocks_jump_and_blocks_the_car() -> void:
	_married_session()
	var player := SandboxPlayer.new()
	player.name = "TestPlayer"
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	player.add_child(shape)
	add_child_autofree(player)
	var controller := _controller()
	var result := controller.act("carry")
	assert_eq(result, "Kucakta.", "the put-down-and-carry button carries")
	assert_true(player.carrying, "the player knows he carries")
	var car := RaycastVehicle.new()
	player.enter_vehicle(car)
	assert_null(player.current_vehicle, "a carrying player cannot get in a car")
	controller.act("carry")
	assert_false(player.carrying, "the second press puts the spouse down")
	car.free()


func test_the_carried_body_sways_with_the_walk() -> void:
	_married_session()
	var player := SandboxPlayer.new()
	player.name = "SwayPlayer"
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	player.add_child(shape)
	add_child_autofree(player)
	var controller := _controller()
	controller.carrying = true
	player.velocity = Vector3(0.0, 0.0, -2.0)
	var most := 0.0
	for _step: int in range(60):
		controller._keep_carry_position(0.02)
		most = maxf(most, absf(controller.spouse.position.x))
	assert_gt(most, 0.003, "the carried body shifts sideways while the player walks")
	assert_lt(most, SpouseController.CARRY_SWAY_SIDE + 0.001, "the shift stays small")
	assert_almost_eq(
		controller.spouse.position.y,
		SpouseController.CARRY_LIFT,
		0.02,
		"the body stays on the arms"
	)
	player.velocity = Vector3.ZERO
	for _step: int in range(60):
		controller._keep_carry_position(0.02)
	assert_almost_eq(controller.spouse.position.x, 0.0, 0.001, "a stopped player has no sway")
	assert_almost_eq(controller.spouse.rotation.z, 0.0, 0.001, "and no lean is left")


func test_a_single_world_has_no_spouse() -> void:
	GameSession.world_settings = {"marital_status": "Bekar"}
	GameSession.relationship = null
	var controller := SpouseController.new()
	add_child_autofree(controller)
	assert_null(controller.spouse, "no spouse in a single world")
	assert_false(GameSession.is_married(), "the session says single")


func test_the_schedule_saves_and_loads() -> void:
	_married_session()
	GameSession.relationship.love = 64.0
	GameSession.relationship.last_minute["hug"] = 500.0
	GameSession.day = 5
	var record := {
		"world_name": "Ev",
		"home": "liman_evi",
		"car": "sedan",
		"job": "issiz",
		"marital_status": "Evli",
		"relationship": GameSession.relationship.to_dict(),
		"spouse_profile": SpouseProfile.make("female", "sade", 7),
		"spouse_position": [3.0, 0.3, -540.0],
		"day": 5,
	}
	assert_true(SaveManager.save_slot(0, record), "the save is written")
	assert_true(GameSession.start_from_slot(0), "the world loads")
	assert_almost_eq(GameSession.relationship.love, 64.0, 0.01, "love came back")
	assert_almost_eq(
		float(GameSession.relationship.last_minute["hug"]), 500.0, 0.01, "cooldown came back"
	)
	assert_eq(GameSession.day, 5, "the day came back")
	assert_eq(str(GameSession.spouse_profile.get("gender", "")), "female", "the look came back")
	GameSession.stop()


func test_an_old_save_gets_the_marriage_fields_on_load() -> void:
	var old := {"version": 3, "world_name": "Eski", "marital_status": "Bekar", "state": {}}
	assert_true(SaveManager.save_slot(1, old), "a version 3 file is written")
	var raw := FileAccess.get_file_as_string(SaveManager.slot_path(1))
	var parsed: Dictionary = JSON.parse_string(raw)
	parsed["version"] = 3
	var file := FileAccess.open(SaveManager.slot_path(1), FileAccess.WRITE)
	file.store_string(JSON.stringify(parsed))
	file.close()
	var loaded := SaveManager.load_slot(1)
	assert_eq(int(loaded.get("version", 0)), SaveManager.SAVE_VERSION, "the file was migrated")
	assert_true(loaded.get("relationship") is Dictionary, "the marriage block exists")
	assert_true(loaded.get("spouse_profile") is Dictionary, "the spouse look block exists")
	assert_eq(int(loaded.get("day", 0)), 1, "the day starts at one")
