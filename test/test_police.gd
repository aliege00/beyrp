extends GutTest
## Plain police chase rules and the spawn cap.

const PlayerScene := preload("res://scenes/player.tscn")


func test_steer_for_turns_toward_the_target() -> void:
	var right := PoliceCar.steer_for(Vector3(10.0, 0.0, -10.0))
	var left := PoliceCar.steer_for(Vector3(-10.0, 0.0, -10.0))
	var ahead := PoliceCar.steer_for(Vector3(0.0, 0.0, -10.0))
	assert_gt(right, 0.0, "a target on the right steers right")
	assert_lt(left, 0.0, "a target on the left steers left")
	assert_almost_eq(ahead, 0.0, 0.01, "a target ahead steers straight")
	assert_almost_eq(PoliceCar.steer_for(Vector3(100.0, 0.0, -1.0)), 1.0, 0.01, "lock at 1")


func test_a_close_target_behind_makes_the_unit_reverse() -> void:
	assert_true(PoliceCar.should_reverse(Vector3(0.0, 0.0, 5.0)), "5 m behind: reverse")
	assert_false(PoliceCar.should_reverse(Vector3(0.0, 0.0, -5.0)), "5 m ahead: drive")
	assert_false(PoliceCar.should_reverse(Vector3(0.0, 0.0, 15.0)), "15 m behind: turn")


func test_road_spot_is_on_the_ring() -> void:
	var spot := PoliceDispatch.road_spot_near(Vector3(3.0, 0.0, -5.0), 20.0)
	assert_almost_eq(absf(spot.z), 20.0, 0.01, "spawn on the road ring, not inside a block")
	assert_almost_eq(spot.x, 3.0, 0.01, "stay next to the player along the ring")
	assert_almost_eq(spot.y, 1.0, 0.01)


func _scene() -> Array:
	var player: SandboxPlayer = PlayerScene.instantiate()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 0.5, 0.0)
	var wanted := WantedSystem.new()
	add_child_autofree(wanted)
	var dispatch := PoliceDispatch.new()
	add_child_autofree(dispatch)
	dispatch.set_physics_process(false)
	dispatch.wanted = wanted
	return [player, wanted, dispatch]


func test_units_spawn_at_two_stars_and_stop_at_the_cap() -> void:
	var parts := _scene()
	var wanted: WantedSystem = parts[1]
	var dispatch: PoliceDispatch = parts[2]
	wanted.set_stars(1)
	dispatch._physics_process(0.1)
	assert_eq(dispatch.active_count(), 0, "one star is not enough")

	wanted.set_stars(2)
	dispatch._physics_process(0.1)
	assert_eq(dispatch.active_count(), 1, "two stars bring the first unit")

	dispatch._physics_process(dispatch.spawn_interval_seconds + 0.1)
	assert_eq(dispatch.active_count(), 2, "the second unit follows after the interval")

	dispatch._physics_process(dispatch.spawn_interval_seconds + 0.1)
	assert_eq(dispatch.active_count(), dispatch.max_active, "never more than the cap")
	assert_lte(dispatch.active_count(), 2)


func test_units_leave_when_the_heat_is_gone() -> void:
	var parts := _scene()
	var wanted: WantedSystem = parts[1]
	var dispatch: PoliceDispatch = parts[2]
	wanted.set_stars(2)
	dispatch._physics_process(0.1)
	assert_eq(dispatch.active_count(), 1)
	wanted.clear()
	dispatch._physics_process(0.1)
	assert_eq(dispatch.active_count(), 0, "no stars: the units are removed")


func test_a_seen_player_blocks_decay() -> void:
	var parts := _scene()
	var wanted: WantedSystem = parts[1]
	var dispatch: PoliceDispatch = parts[2]
	wanted.set_stars(2)
	dispatch._physics_process(0.1)
	assert_true(wanted.police_sees_player, "a unit near the player sees it")
