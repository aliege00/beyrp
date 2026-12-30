extends GutTest
## GameBoot: a save taken inside the car puts the player back behind the wheel,
## and the session learns when the player gets in or out.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle.tscn")

var main: Node3D
var player: SandboxPlayer
var car: RaycastVehicle
var boot: GameBoot


func before_each() -> void:
	GameSession.stop()
	main = Node3D.new()
	main.name = "Main"
	add_child(main)
	var world := WorldBuilder.new()
	world.name = "World"
	world.build_on_ready = false
	main.add_child(world)
	player = PLAYER_SCENE.instantiate() as SandboxPlayer
	player.name = "Player"
	main.add_child(player)
	car = VEHICLE_SCENE.instantiate() as RaycastVehicle
	car.name = "Vehicle"
	main.add_child(car)
	await get_tree().process_frame


func after_each() -> void:
	GameSession.stop()
	main.queue_free()
	await get_tree().process_frame


func _boot() -> GameBoot:
	boot = GameBoot.new()
	boot.name = "GameBoot"
	main.add_child(boot)
	return boot


func test_a_saved_car_puts_the_player_behind_the_wheel() -> void:
	GameSession.begin_dev_session()
	GameSession.spawn_position = Vector3(10.0, 0.3, 10.0)
	GameSession.vehicle_position = Vector3(10.0, 0.8, 16.0)
	GameSession.inside_vehicle = true
	_boot()
	await get_tree().physics_frame
	assert_not_null(player.current_vehicle, "the player is in the car after the load")
	assert_false(player.visible, "the body is hidden in the car")


func test_a_saved_walk_keeps_the_player_on_foot() -> void:
	GameSession.begin_dev_session()
	GameSession.spawn_position = Vector3(4.0, 0.3, 4.0)
	GameSession.inside_vehicle = false
	_boot()
	await get_tree().physics_frame
	assert_null(player.current_vehicle, "the player is on foot")
	assert_true(player.visible, "the body is visible")


func test_the_player_and_car_are_held_until_the_baked_world_is_ready() -> void:
	GameSession.begin_dev_session()
	GameSession.spawn_position = Vector3(4.0, 0.3, 4.0)
	var world := main.get_node("World") as WorldBuilder
	# A loader that never ran: the baked flag is on and the crowd is missing,
	# which is the state of the world behind the loading screen.
	world.baked = BakedWorldLoader.new()
	world.baked.name = "BakedWorld"
	world.add_child(world.baked)
	_boot()
	await get_tree().physics_frame
	assert_true(player.movement_locked, "the player is held while the world loads")
	assert_true(car.freeze, "the car is held while the world loads")
	var npcs := NpcPopulation.new()
	world.add_child(npcs)
	world.npcs = npcs
	world.world_ready.emit()
	await get_tree().physics_frame
	assert_false(player.movement_locked, "the player is free after the world is ready")
	assert_false(car.freeze, "the car is free after the world is ready")
	assert_almost_eq(player.global_position.x, 4.0, 0.01, "the player waits at the spawn point")
	assert_almost_eq(player.global_position.y, 0.3, 0.01, "the player did not fall")


func test_the_session_learns_when_the_player_drives() -> void:
	GameSession.begin_dev_session()
	_boot()
	await get_tree().physics_frame
	player.enter_vehicle(car)
	await get_tree().physics_frame
	assert_true(GameSession.inside_vehicle, "the session knows the player drives")
	player.exit_vehicle()
	await get_tree().physics_frame
	assert_false(GameSession.inside_vehicle, "the session knows the player walks")
