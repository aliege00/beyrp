class_name PoliceDispatch
extends Node
## Spawns police units while the wanted stars reach [member activation_stars],
## gives them the player as target and removes them when the heat is gone.
##
## The number of units is capped by [member max_active]. Each unit is a plain
## [PoliceCar] that drives at the target; there is no director AI.

const POLICE_SCENE: PackedScene = preload("res://scenes/police_car.tscn")

## Stars needed before the first unit comes.
@export var activation_stars: int = 2
## Most units on the street at the same time.
@export var max_active: int = 2
## Seconds between two spawns, so they do not all arrive at once.
@export var spawn_interval_seconds: float = 4.0
## The block road ring sits at this distance from the block centre, in metres.
@export var road_radius_m: float = 20.0
## A unit counts as seeing the player inside this range, in metres.
@export var sight_range_m: float = 55.0

var wanted: WantedSystem

var _units: Array[PoliceCar] = []
var _spawn_wait: float = 0.0


func _ready() -> void:
	add_to_group(&"police_dispatch")


func _physics_process(delta: float) -> void:
	if wanted == null:
		wanted = _find_wanted()
	if wanted == null:
		return
	if not wanted.is_wanted():
		_clear_units()
		wanted.set_police_awareness(false)
		return
	var player := _find_player()
	if player == null:
		return
	var target := _target_of(player)
	_spawn_wait -= delta
	if wanted.stars >= activation_stars and _units.size() < max_active and _spawn_wait <= 0.0:
		_spawn(player.global_position)
		_spawn_wait = spawn_interval_seconds
	_update_units(target)
	wanted.set_police_awareness(_any_unit_sees(target))


## Number of live units. Used by the tests.
func active_count() -> int:
	return _units.size()


## Spawn point on the block road ring closest to [param position].
static func road_spot_near(position: Vector3, radius: float) -> Vector3:
	var x := position.x
	var z := position.z
	if absf(x) >= absf(z):
		var side := -1.0 if x < 0.0 else 1.0
		return Vector3(side * radius, 1.0, clampf(z, -radius, radius))
	var side_z := -1.0 if z < 0.0 else 1.0
	return Vector3(clampf(x, -radius, radius), 1.0, side_z * radius)


func _spawn(player_position: Vector3) -> void:
	var unit: PoliceCar = POLICE_SCENE.instantiate()
	add_child(unit)
	var spot := road_spot_near(player_position, road_radius_m)
	unit.global_position = spot
	var look := Vector3(player_position.x, spot.y, player_position.z)
	if look.distance_squared_to(spot) > 0.01:
		unit.look_at(look, Vector3.UP)
	_units.append(unit)


func _update_units(target: Node3D) -> void:
	_units = _units.filter(func(unit: PoliceCar) -> bool: return is_instance_valid(unit))
	for unit: PoliceCar in _units:
		unit.target = target


func _clear_units() -> void:
	for unit: PoliceCar in _units:
		if is_instance_valid(unit):
			unit.queue_free()
	_units.clear()


func _any_unit_sees(target: Node3D) -> bool:
	if target == null:
		return false
	for unit: PoliceCar in _units:
		if is_instance_valid(unit) and _sees(unit, target):
			return true
	return false


func _sees(unit: PoliceCar, target: Node3D) -> bool:
	var from := unit.global_position + Vector3.UP * 1.2
	var to := target.global_position + Vector3.UP * 1.2
	if from.distance_to(to) > sight_range_m:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [unit.get_rid()])
	return unit.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _target_of(player: SandboxPlayer) -> Node3D:
	if player.current_vehicle != null:
		return player.current_vehicle
	return player


func _find_player() -> SandboxPlayer:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if node is SandboxPlayer:
			return node as SandboxPlayer
	return null


func _find_wanted() -> WantedSystem:
	for node: Node in get_tree().get_nodes_in_group(&"wanted_system"):
		if node is WantedSystem:
			return node as WantedSystem
	return null
