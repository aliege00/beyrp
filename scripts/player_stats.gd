class_name PlayerStats
extends RefCounted
## Small, testable model that holds player health.
## Kept free of nodes so GUT can unit test it without a scene tree.

var max_health: int = 100
var health: int = 100


func _init(new_max_health: int = 100) -> void:
	max_health = new_max_health
	health = new_max_health


## Removes [param amount] health. Never goes below zero.
func take_damage(amount: int) -> int:
	if amount < 0:
		push_error("take_damage() got a negative amount: %d" % amount)
		return health
	health = maxi(health - amount, 0)
	return health


func is_dead() -> bool:
	return health <= 0
