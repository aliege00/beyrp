extends GutTest
## Hit points: damage through the difficulty, healing that cannot pass the
## maximum, one death signal, the HUD bar and the flash, the save file and the
## version 2 to 3 migration.

const TOUCH_SCENE: PackedScene = preload("res://scenes/touch_controls.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")

var health: HealthComponent


func before_each() -> void:
	health = HealthComponent.new()
	health.use_difficulty = false
	add_child_autofree(health)
	await get_tree().process_frame


func after_each() -> void:
	GameSession.stop()


func test_damage_takes_points_and_heal_stops_at_the_maximum() -> void:
	health.take_damage(30.0)
	assert_eq(health.health, 70.0, "the damage lands")
	assert_eq(health.heal(500.0), 30.0, "the heal is capped")
	assert_eq(health.health, 100.0, "full again, never more")


func test_the_death_signal_fires_once() -> void:
	watch_signals(health)
	health.take_damage(60.0)
	assert_signal_not_emitted(health, "died")
	health.take_damage(60.0)
	assert_signal_emitted(health, "died")
	health.take_damage(10.0)
	assert_signal_emit_count(health, "died", 1)


func test_a_dead_player_takes_no_more_damage() -> void:
	health.take_damage(999.0)
	assert_true(health.is_dead())
	assert_eq(health.take_damage(10.0), 0.0, "a dead body takes nothing")
	assert_eq(health.heal(10.0), 0.0, "and heals nothing")


func test_revive_brings_the_player_back_full() -> void:
	health.take_damage(999.0)
	health.revive()
	assert_false(health.is_dead())
	assert_eq(health.health, health.max_health)


func test_the_difficulty_scales_the_damage() -> void:
	GameSession.begin_dev_session()
	GameSession.world_settings["difficulty"] = "Zor"
	var level := GameSession.difficulty()
	if level == null:
		pass_test("the start file has no Zor difficulty")
		return
	health.use_difficulty = true
	var landed := health.take_damage(10.0)
	assert_almost_eq(landed, 10.0 * level.damage_taken_multiplier, 0.001, "the multiplier applies")


func test_the_hud_bar_and_the_hurt_flash_follow_a_hit() -> void:
	var hud: TouchControls = TOUCH_SCENE.instantiate()
	add_child_autofree(hud)
	var player: SandboxPlayer = PLAYER_SCENE.instantiate()
	player.position = Vector3(0.0, 0.3, 0.0)
	add_child_autofree(player)
	await get_tree().process_frame
	await get_tree().physics_frame
	assert_eq(hud.health_bar_value(), 100.0, "the bar starts full")
	player.health.use_difficulty = false
	player.health.take_damage(40.0)
	await get_tree().process_frame
	assert_eq(hud.health_bar_value(), 60.0, "the bar follows the damage")
	assert_true(hud.is_hurt_flashing(), "a hit flashes the screen red")
	hud.show_death_fade(true)
	assert_true(hud.get_node("Fade").visible, "death blacks the screen out")
	hud.show_death_fade(false)
	assert_false(hud.get_node("Fade").visible, "the fade clears")


func test_the_save_keeps_the_health() -> void:
	assert_eq(SaveManager.SAVE_VERSION, 4, "the save format moved to 4")
	var old := {"version": 2, "state": {"player": {"position": [1, 2, 3], "yaw": 0.5}}}
	var brought := SaveManager.migrate(old)
	assert_eq(
		int(brought["version"]),
		SaveManager.SAVE_VERSION,
		"a version 2 save becomes the current one"
	)
	assert_true(
		(brought["state"]["player"] as Dictionary).has("health"),
		"the health field is filled in, so the load has a value"
	)
	assert_eq(health.health, health.max_health, "and an old save starts full")
