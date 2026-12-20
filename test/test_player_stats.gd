extends GutTest
## Sample test that proves GUT is wired up. Uses scripts/player_stats.gd.

const PlayerStatsScript := preload("res://scripts/player_stats.gd")


func test_starts_at_full_health() -> void:
	var stats := PlayerStatsScript.new(50)
	assert_eq(stats.health, 50, "health starts at max")
	assert_false(stats.is_dead(), "player is alive at start")


func test_damage_reduces_health() -> void:
	var stats := PlayerStatsScript.new(100)
	assert_eq(stats.take_damage(30), 70, "30 damage leaves 70")


func test_health_never_goes_below_zero() -> void:
	var stats := PlayerStatsScript.new(20)
	stats.take_damage(999)
	assert_eq(stats.health, 0, "health clamps at zero")
	assert_true(stats.is_dead(), "player dies")
