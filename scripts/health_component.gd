class_name HealthComponent
extends Node
## Hit points for the player. Damage goes through the difficulty setting, so
## "easy" really hurts less; healing never passes the maximum.
##
## The HUD reads the signals, the boot reads [signal died] to bring the player
## back home, and the save file keeps the number.

signal changed(current: float, maximum: float)
signal damaged(amount: float)
signal healed(amount: float)
signal died

@export var max_health: float = 100.0
## Set false when a test wants raw damage, without the session difficulty.
@export var use_difficulty: bool = true

var health: float = 100.0


func _ready() -> void:
	health = max_health
	changed.emit(health, max_health)


## Takes [param amount] of damage, scaled by the difficulty, and returns the
## damage that really landed. Already dead means no second death signal.
func take_damage(amount: float) -> float:
	if amount <= 0.0 or is_dead():
		return 0.0
	var landed := amount * _multiplier()
	health = clampf(health - landed, 0.0, max_health)
	damaged.emit(landed)
	changed.emit(health, max_health)
	if health <= 0.0:
		died.emit()
	return landed


func heal(amount: float) -> float:
	if amount <= 0.0 or is_dead():
		return 0.0
	var before := health
	health = clampf(health + amount, 0.0, max_health)
	var gained := health - before
	if gained > 0.0:
		healed.emit(gained)
		changed.emit(health, max_health)
	return gained


## Back on your feet at full health, after a death or a load.
func revive() -> void:
	health = max_health
	changed.emit(health, max_health)


func is_dead() -> bool:
	return health <= 0.0


func fraction() -> float:
	if max_health <= 0.0:
		return 0.0
	return clampf(health / max_health, 0.0, 1.0)


func _multiplier() -> float:
	if not use_difficulty or not GameSession.active:
		return 1.0
	return maxf(0.0, GameSession.difficulty().damage_taken_multiplier)
