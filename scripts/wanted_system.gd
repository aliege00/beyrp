class_name WantedSystem
extends Node
## Heat from 0 to 100 that turns into stars, and the decay of that heat.
##
## Crimes come in through [method report_crime]. Police sets
## [member police_sees_player] every frame; heat only falls while that is
## false, so the player cannot wait out a chase in plain sight.
## All thresholds and points live in [member rules] ([WantedRules]).

signal heat_changed(heat: float, stars: int)
signal stars_changed(stars: int)

const DEFAULT_RULES: WantedRules = preload("res://resources/wanted_rules.tres")

const CRIME_VEHICLE_THEFT: String = "vehicle_theft"
const CRIME_RAM_VEHICLE: String = "ram_vehicle"
const CRIME_RAM_POLICE: String = "ram_police"
const CRIME_HIT_PEDESTRIAN: String = "hit_pedestrian"

## Heat table, star thresholds, witness share and decay, all editable.
@export var rules: WantedRules = DEFAULT_RULES

## True while a police unit sees the player. Blocks decay.
var police_sees_player: bool = false
## Current heat, from 0 to `rules.max_heat`.
var heat: float = 0.0
## Current star count, 0 to the size of `rules.star_thresholds`.
var stars: int = 0

var _since_crime: float = 0.0
var _last_crime: String = ""
var _duplicate_lock: float = 0.0


func _ready() -> void:
	add_to_group(&"wanted_system")
	if rules == null:
		rules = WantedRules.new()
	_connect_player()


func _process(delta: float) -> void:
	tick(delta, police_sees_player)


## Adds [param crime] to the heat. Returns the heat added, or 0.0 when the
## same crime comes again inside the duplicate cooldown.
func report_crime(crime: String, witnessed: bool = true) -> float:
	if _duplicate_lock > 0.0 and crime == _last_crime:
		return 0.0
	var add := rules.points_for(crime, witnessed)
	if add <= 0.0:
		return 0.0
	_last_crime = crime
	_duplicate_lock = rules.duplicate_cooldown_seconds
	_since_crime = 0.0
	set_heat(heat + add)
	return add


## Advances timers and, when the police do not see the player, lets heat fall.
func tick(delta: float, seen: bool) -> void:
	_duplicate_lock = maxf(_duplicate_lock - delta, 0.0)
	_since_crime += delta
	if seen or heat <= 0.0:
		return
	if _since_crime < rules.decay_delay_seconds:
		return
	var loss := rules.decay_per_second + rules.decay_per_star * float(maxi(stars - 1, 0))
	_apply_heat(heat - loss * delta)


## Sets the heat, re-reads the star count and restarts the decay delay.
func set_heat(value: float) -> void:
	_since_crime = 0.0
	_apply_heat(value)


func _apply_heat(value: float) -> void:
	heat = clampf(value, 0.0, rules.max_heat)
	var next_stars := rules.stars_for(heat)
	var stars_moved := next_stars != stars
	stars = next_stars
	heat_changed.emit(heat, stars)
	if stars_moved:
		stars_changed.emit(stars)


## Jumps to the bottom of [param level] stars, for cheats and the tests.
func set_stars(level: int) -> void:
	_since_crime = 0.0
	_last_crime = ""
	_duplicate_lock = 0.0
	set_heat(rules.heat_for_stars(level))


## Sets whether a police unit sees the player right now.
func set_police_awareness(seen: bool) -> void:
	police_sees_player = seen


## True while the player has at least one star.
func is_wanted() -> bool:
	return stars > 0


## Drops all heat, stars and timers.
func clear() -> void:
	_since_crime = 0.0
	_last_crime = ""
	_duplicate_lock = 0.0
	set_heat(0.0)


func _connect_player() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if node is SandboxPlayer:
			(node as SandboxPlayer).vehicle_entered.connect(_on_vehicle_entered)
			return


## Stealing a car is a witnessed crime until pedestrians exist.
func _on_vehicle_entered(vehicle: RaycastVehicle) -> void:
	if vehicle == null or vehicle.is_police:
		return
	report_crime(CRIME_VEHICLE_THEFT, true)
