extends GutTest
## The player movement numbers live in one resource and the player reads them.
## The last two tests measure the two numbers a player feels: the time to reach
## the walk speed and the distance covered while stopping.

const TUNING: CharacterTuning = preload("res://resources/character_tuning.tres")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")


func test_the_saved_file_matches_the_script_defaults() -> void:
	var defaults := CharacterTuning.new()
	assert_almost_eq(TUNING.walk_speed, defaults.walk_speed, 0.001)
	assert_almost_eq(TUNING.sprint_speed, defaults.sprint_speed, 0.001)
	assert_almost_eq(TUNING.walk_acceleration, defaults.walk_acceleration, 0.001)
	assert_almost_eq(TUNING.run_acceleration, defaults.run_acceleration, 0.001)
	assert_almost_eq(TUNING.deceleration, defaults.deceleration, 0.001)
	assert_almost_eq(TUNING.turn_speed, defaults.turn_speed, 0.001)
	assert_almost_eq(TUNING.sprint_turn_speed, defaults.sprint_turn_speed, 0.001)
	assert_almost_eq(TUNING.gravity, defaults.gravity, 0.001)


func test_the_defaults_are_not_instant() -> void:
	assert_almost_eq(CharacterTuning.new().walk_acceleration, 6.0, 0.001, "walk accel 6 m/s²")
	assert_almost_eq(CharacterTuning.new().run_acceleration, 4.0, 0.001, "run accel 4 m/s²")
	assert_almost_eq(CharacterTuning.new().deceleration, 9.0, 0.001, "deceleration 9 m/s²")
	assert_lt(
		CharacterTuning.new().sprint_turn_speed,
		CharacterTuning.new().turn_speed,
		"turning is slower at a sprint"
	)


func test_the_player_starts_with_the_shared_tuning() -> void:
	var player := PLAYER_SCENE.instantiate() as SandboxPlayer
	add_child_autofree(player)
	await wait_frames(1)
	assert_not_null(player.tuning, "the player has a tuning resource")
	assert_almost_eq(player.tuning.walk_speed, TUNING.walk_speed, 0.001)


func test_a_changed_walk_speed_changes_the_top_speed() -> void:
	var player := PLAYER_SCENE.instantiate() as SandboxPlayer
	add_child_autofree(player)
	var custom := CharacterTuning.new()
	custom.walk_speed = 1.0
	custom.walk_acceleration = 40.0
	player.tuning = custom
	await wait_frames(1)
	Input.action_press("move_forward")
	await wait_physics_frames(30)
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_forward")
	assert_almost_eq(flat, 1.0, 0.15, "the player walks at the resource speed")


## 5 m/s at 6 m/s² takes 0.83 s.
func test_the_walk_speed_is_reached_in_the_expected_time() -> void:
	var player := PLAYER_SCENE.instantiate() as SandboxPlayer
	add_child_autofree(player)
	await wait_frames(1)
	Input.action_press("move_forward")
	var seconds := 0.0
	while seconds < 3.0:
		await get_tree().physics_frame
		seconds += 1.0 / float(Engine.physics_ticks_per_second)
		if Vector2(player.velocity.x, player.velocity.z).length() >= 4.9:
			break
	Input.action_release("move_forward")
	assert_almost_eq(seconds, 4.9 / 6.0, 0.15, "about 0.83 s to near the walk speed")


## 5 m/s at 9 m/s² stops in 25 / 18 = 1.39 m.
func test_the_stopping_distance_matches_the_deceleration() -> void:
	var player := PLAYER_SCENE.instantiate() as SandboxPlayer
	add_child_autofree(player)
	await wait_frames(1)
	Input.action_press("move_forward")
	await wait_physics_frames(80)
	var start := player.global_position
	Input.action_release("move_forward")
	await wait_physics_frames(60)
	var travelled := (
		Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	)
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	assert_lt(speed, 0.2, "the player is stopped after one second")
	assert_almost_eq(travelled, 25.0 / 18.0, 0.35, "stops in about 1.4 m from 5 m/s")
