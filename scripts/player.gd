class_name SandboxPlayer
extends CharacterBody3D
## Player on foot. Movement is relative to the fixed-angle top-down camera.
## Also owns getting in and out of a car, because the rules are about the
## player's position and the car's speed.

signal vehicle_entered(vehicle: RaycastVehicle)
signal vehicle_exited(vehicle: RaycastVehicle)
## The player tried to leave a car that is still too fast.
signal exit_blocked(speed_ms: float)

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.0
@export var acceleration: float = 24.0
@export var gravity: float = 24.0
@export var turn_speed: float = 14.0
@export_group("Vehicles")
@export var enter_radius_m: float = VehicleAccess.ENTER_RADIUS_M

## The car the player is in, or null on foot.
var current_vehicle: RaycastVehicle = null

@onready var _collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("player")


func _physics_process(delta: float) -> void:
	if current_vehicle != null:
		return
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	var move := _move_direction()
	var target_speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := move * target_speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	move_and_slide()
	if move.length_squared() > 0.01:
		var wanted_yaw := atan2(-move.x, -move.z)
		rotation.y = lerp_angle(rotation.y, wanted_yaw, turn_speed * delta)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	if current_vehicle != null:
		exit_vehicle()
	else:
		enter_nearest_vehicle()


## Enters the closest car inside [member enter_radius_m]. Returns true on success.
func enter_nearest_vehicle() -> bool:
	var vehicle := _nearest_vehicle()
	if vehicle == null:
		return false
	enter_vehicle(vehicle)
	return true


func enter_vehicle(vehicle: RaycastVehicle) -> void:
	if current_vehicle != null or vehicle == null:
		return
	current_vehicle = vehicle
	vehicle.set_driver(self)
	visible = false
	_collision.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	vehicle_entered.emit(vehicle)


## Leaves the car. Refused at or above [constant VehicleAccess.MAX_EXIT_SPEED_MS].
func exit_vehicle() -> bool:
	var vehicle := current_vehicle
	if vehicle == null:
		return false
	if not VehicleAccess.can_exit(vehicle.speed):
		exit_blocked.emit(vehicle.speed)
		return false
	var side := vehicle.global_transform.basis.x.normalized()
	global_position = vehicle.global_position + side * 2.0 + Vector3.UP * 0.3
	current_vehicle = null
	visible = true
	_collision.set_deferred("disabled", false)
	vehicle.release_driver()
	vehicle_exited.emit(vehicle)
	return true


func _nearest_vehicle() -> RaycastVehicle:
	var candidates: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group("vehicles"):
		if node is RaycastVehicle:
			candidates.append(node as Node3D)
	var found := VehicleAccess.find_nearest(global_position, candidates)
	if found is RaycastVehicle:
		return found as RaycastVehicle
	return null


func _move_direction() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length_squared() < 0.0001:
		return Vector3.ZERO
	var yaw := _camera_yaw()
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	return direction.limit_length(1.0)


## Yaw of the active camera, so "up" on the stick means "away from the camera".
func _camera_yaw() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return 0.0
	return atan2(-forward.x, -forward.z)
