class_name GameBoot
extends Node
## Moves the player and the starting car to the points of the running session.
##
## The scene file keeps the player and the car at fixed spots, so the game opens
## even without a session. This node runs in `_ready` of the game scene and puts
## both where [GameSession] says: the saved position of a loaded world, or the
## home spawn point of a new one. An apartment spawn is only known once the
## world has read its flat list, so it waits for the world's `world_ready`.

var _world: WorldBuilder
var _player: SandboxPlayer
var _vehicle: RaycastVehicle
var _spawn_from_world: bool = false
## True while the baked world is still loading and the player and the car are
## held at their spawn points. The ground collision arrives with the baked
## core; without the hold the player and the car fall through the empty world
## behind the loading bar and land far below the map.
var _held: bool = false


func _ready() -> void:
	var main := get_parent()
	_world = main.get_node_or_null("World") as WorldBuilder
	_player = main.get_node_or_null("Player") as SandboxPlayer
	_vehicle = main.get_node_or_null("Vehicle") as RaycastVehicle
	if _world == null or _player == null:
		_return_to_menu("Dünya sahnesi açılamadı. Kayıt yüklenemedi.")
		return
	if not GameSession.active:
		GameSession.begin_dev_session()
	_place_player(GameSession.spawn_position, GameSession.spawn_yaw)
	_place_vehicle(GameSession.vehicle_position, GameSession.vehicle_yaw)
	_apply_vehicle_colour.call_deferred()
	_track_car_state()
	_reseat_saved_driver()
	_connect_health()
	_spawn_from_world = GameSession.spawn_from_world
	if _world != null:
		if not _world.world_ready.is_connected(_on_world_ready):
			_world.world_ready.connect(_on_world_ready)
		if _world.is_baked() and _world.npcs == null:
			_hold_until_ready()
		if _world.npcs != null:
			_on_world_ready()


## Holds the player and the car still while the baked world loads.
func _hold_until_ready() -> void:
	_held = true
	if _player != null:
		_player.movement_locked = true
		_player.velocity = Vector3.ZERO
	if _vehicle != null:
		_vehicle.freeze = true
		_vehicle.linear_velocity = Vector3.ZERO
		_vehicle.angular_velocity = Vector3.ZERO


## Re-places the player and the car when the world is on screen: the flat list
## is ready for an apartment spawn, and a held player goes back to the spawn
## point above the freshly loaded ground.
func _on_world_ready() -> void:
	var was_held := _held
	_held = false
	var moved := false
	if _spawn_from_world:
		_spawn_from_world = false
		var home := GameSession.home()
		if home != null:
			GameSession.spawn_position = GameSession.resolve_spawn(home, _world)
			moved = true
	if moved or was_held:
		_place_player(GameSession.spawn_position, GameSession.spawn_yaw)
		_place_vehicle(GameSession.vehicle_position, GameSession.vehicle_yaw)
		_reseat_saved_driver()
	if was_held:
		if _player != null:
			_player.movement_locked = false
		if _vehicle != null:
			_vehicle.freeze = false
			# A body that was frozen and set down wakes up asleep when it is
			# released: without this the car hung at spawn height, wheels in
			# the air, until something touched it.
			_vehicle.sleeping = false


## The scene is not complete: end the session and go back to the menu with a
## message. A broken world must never leave the player on a black screen.
func _return_to_menu(message: String) -> void:
	GameSession.last_error = message
	GameSession.stop()
	SceneTransition.change_scene(GameSession.MAIN_MENU_SCENE)


## A save taken in the car must put the player back behind the wheel, not beside
## the car. The boot enters the car when the record says it was occupied.
func _reseat_saved_driver() -> void:
	if not GameSession.inside_vehicle or _player == null or _vehicle == null:
		return
	_player.global_position = _vehicle.global_position
	_player.enter_vehicle(_vehicle)


## Keeps the session's `inside_vehicle` true while the player drives, so the
## next save records it.
func _track_car_state() -> void:
	if _player == null:
		return
	if not _player.vehicle_entered.is_connected(_on_car_entered):
		_player.vehicle_entered.connect(_on_car_entered)
	if not _player.vehicle_exited.is_connected(_on_car_exited):
		_player.vehicle_exited.connect(_on_car_exited)


## Applies the health the save held, and brings the player home on death with
## a small bill. A version 2 save has no health, so it starts full.
func _connect_health() -> void:
	if _player == null or _player.health == null:
		return
	if GameSession.player_health > 0.0:
		_player.health.health = minf(GameSession.player_health, _player.health.max_health)
		_player.health.changed.emit(_player.health.health, _player.health.max_health)
	if not _player.health.died.is_connected(_on_player_died):
		_player.health.died.connect(_on_player_died)


func _on_player_died() -> void:
	var hud := get_tree().get_first_node_in_group(&"touch_controls") as TouchControls
	if hud != null:
		hud.show_death_fade(true)
	if _player.current_vehicle != null:
		_player.exit_vehicle()
	GameSession.take_death_penalty()
	var home := GameSession.home()
	if home != null and _world != null:
		_player.global_position = GameSession.resolve_spawn(home, _world)
	_player.health.revive()
	await get_tree().create_timer(0.8).timeout
	if hud != null:
		hud.show_death_fade(false)


func _on_car_entered(_vehicle: RaycastVehicle) -> void:
	GameSession.inside_vehicle = true


func _on_car_exited(_vehicle: RaycastVehicle) -> void:
	GameSession.inside_vehicle = false


func _place_player(point: Vector3, yaw: float) -> void:
	if _player == null:
		return
	_player.global_position = point
	_player.rotation.y = yaw
	_player.velocity = Vector3.ZERO


func _place_vehicle(point: Vector3, yaw: float) -> void:
	if _vehicle == null:
		return
	_vehicle.global_position = point
	_vehicle.rotation.y = yaw
	_vehicle.linear_velocity = Vector3.ZERO
	_vehicle.angular_velocity = Vector3.ZERO
	if not _vehicle.freeze:
		_vehicle.sleeping = false


func _apply_vehicle_colour() -> void:
	if _vehicle == null:
		return
	var visual := _vehicle.get_node_or_null("Visual") as VehicleVisual
	if visual != null:
		visual.set_body_colour(GameSession.vehicle_colour())
