extends GutTest
## The player movement numbers live in one resource and the player reads them.

const TUNING: CharacterTuning = preload("res://resources/character_tuning.tres")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")


func test_the_saved_file_matches_the_script_defaults() -> void:
	var defaults := CharacterTuning.new()
	assert_almost_eq(TUNING.walk_speed, defaults.walk_speed, 0.001)
	assert_almost_eq(TUNING.sprint_speed, defaults.sprint_speed, 0.001)
	assert_almost_eq(TUNING.acceleration, defaults.acceleration, 0.001)
	assert_almost_eq(TUNING.deceleration, defaults.deceleration, 0.001)
	assert_almost_eq(TUNING.turn_speed, defaults.turn_speed, 0.001)
	assert_almost_eq(TUNING.gravity, defaults.gravity, 0.001)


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
	custom.acceleration = 40.0
	player.tuning = custom
	await wait_frames(1)
	Input.action_press("move_forward")
	await wait_physics_frames(30)
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_forward")
	assert_almost_eq(flat, 1.0, 0.15, "the player walks at the resource speed")
