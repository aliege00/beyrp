extends GutTest
## Integration of the sandbox flow: every home spawn point is on the ground with
## room for the player and the starting car, the player can get in and out of
## the car, the sea holds the player up, the map edge holds the player and the
## car, and the baked world's load time is measured.
##
## The whole world is built once in [method before_all], so these checks run
## against the real collision shapes and not against a mock.

const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle.tscn")
const FRAME_LIMIT: int = 2400

var world: WorldBuilder
var player: SandboxPlayer
var car: RaycastVehicle


func before_all() -> void:
	world = WORLD_SCENE.instantiate() as WorldBuilder
	world.quality = WorldDetail.Level.LOW
	add_child(world)
	var frames := 0
	while frames < FRAME_LIMIT and not _world_ready():
		await get_tree().process_frame
		frames += 1
	# No chunk streaming while the checks run: a chunk that arrives mid-test
	# changes the collision world under the checks, and the headless dummy
	# renderer logs an engine error when it builds the chunk's textures.
	if world.baked != null:
		world.baked.set_process(false)
	player = PLAYER_SCENE.instantiate() as SandboxPlayer
	add_child(player)
	car = VEHICLE_SCENE.instantiate() as RaycastVehicle
	add_child(car)
	await get_tree().physics_frame


func after_all() -> void:
	if world != null:
		world.queue_free()
	if player != null:
		player.queue_free()
	if car != null:
		car.queue_free()


func _world_ready() -> bool:
	if world.baked != null:
		return world.npcs != null and world.loaded_chunk_count() > 0
	return world.npcs != null


func _space() -> PhysicsDirectSpaceState3D:
	return world.get_world_3d().direct_space_state


func _ground_at(point: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 4.0, point - Vector3.UP * 6.0
	)
	query.collide_with_areas = false
	return _space().intersect_ray(query)


func _is_free(shape: Shape3D, at: Transform3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = at
	query.collide_with_areas = false
	return _space().intersect_shape(query, 4).is_empty()


func _player_capsule() -> CapsuleShape3D:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	return capsule


func _car_box() -> BoxShape3D:
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.0, 4.0)
	return box


func test_every_home_spawns_on_the_ground_with_room_for_the_car() -> void:
	assert_not_null(world, "the world is built")
	for entry: Resource in GameSession.STARTS.homes:
		var home := entry as HomeDefinition
		var point := GameSession.resolve_spawn(home, world)
		if home.is_apartment():
			# A flat's floor slab has no collision of its own; the point comes
			# from the world's flat list, so only the free-space check applies.
			assert_gt(point.y, 1.0, "%s: the flat floor is above the street" % home.id)
		else:
			var hit := _ground_at(point)
			assert_false(hit.is_empty(), "%s: ground under the spawn" % home.id)
			if not hit.is_empty():
				var ground_y := float((hit["position"] as Vector3).y)
				assert_almost_eq(point.y, ground_y + 0.3, 0.4, "%s: spawn height" % home.id)
		var player_at := Transform3D(Basis(), point + Vector3.UP * 0.85)
		assert_true(_is_free(_player_capsule(), player_at), "%s: the player fits" % home.id)
		var car_at := Transform3D(
			Basis(Vector3.UP, home.yaw()), home.vehicle_spawn + Vector3.UP * 0.9
		)
		assert_true(_is_free(_car_box(), car_at), "%s: the car fits" % home.id)


func test_the_player_gets_in_and_out_of_the_car() -> void:
	var home := GameSession.STARTS.home_for("liman_evi")
	car.global_position = home.vehicle_spawn
	car.rotation.y = 0.0
	car.linear_velocity = Vector3.ZERO
	player.global_position = home.vehicle_spawn + Vector3(2.0, 0.2, 0.0)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	assert_true(player.enter_nearest_vehicle(), "the player gets in")
	assert_not_null(player.current_vehicle, "the car is driven")
	assert_false(player.visible, "the body is hidden inside the car")
	assert_true(player.exit_vehicle(), "the player gets out while stopped")
	assert_null(player.current_vehicle, "the player is on foot again")
	assert_true(player.visible, "the body is visible again")


func test_the_sea_holds_the_player_up() -> void:
	player.global_position = Vector3(0.0, 0.0, 700.0)
	player.velocity = Vector3.ZERO
	for index: int in range(120):
		await get_tree().physics_frame
	assert_gt(player.global_position.y, -3.0, "the player floats instead of sinking")


func test_the_map_edge_stops_the_player() -> void:
	player.global_position = Vector3(0.0, 0.3, -740.0)
	player.velocity = Vector3(0.0, 0.0, -40.0)
	for index: int in range(90):
		await get_tree().physics_frame
	assert_gt(player.global_position.z, -798.0, "the north wall holds the player")


func test_the_car_does_not_drive_through_the_map_edge() -> void:
	car.global_position = Vector3(0.0, 0.9, -700.0)
	car.rotation.y = 0.0
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.input_enabled = false
	car.throttle = 1.0
	for index: int in range(180):
		await get_tree().physics_frame
	car.throttle = 0.0
	assert_gt(car.global_position.z, -798.0, "the wall holds the car")


func test_the_baked_world_load_time_is_measured() -> void:
	var seconds := world.baked_load_seconds()
	if world.is_baked():
		gut.p("Baked world load: %.2f s" % seconds)
		assert_lt(seconds, 30.0, "the load stays under the 30 s target")
	else:
		gut.p("The world was built on the main thread; no baked load time")
