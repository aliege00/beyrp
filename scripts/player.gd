class_name SandboxPlayer
extends CharacterBody3D
## Player on foot. Movement is relative to the fixed-angle top-down camera.
## Also owns getting in and out of a car, because the rules are about the
## player's position and the car's speed.

signal vehicle_entered(vehicle: RaycastVehicle)
signal vehicle_exited(vehicle: RaycastVehicle)
## The player tried to leave a car that is still too fast.
signal exit_blocked(speed_ms: float)

## Part of the walk speed that is left while the player carries the spouse.
const CARRY_SPEED_SCALE: float = 0.55

## Walk and sprint speeds, the walk and run accelerations, deceleration and
## the two turn rates. Nothing else in the game reads these numbers.
@export var tuning: CharacterTuning = preload("res://resources/character_tuning.tres")
@export_group("Look")
## Walk, jog and sprint are blended by planar speed, in m/s.
@export var animator_blend: bool = true
@export_group("Vehicles")
@export var enter_radius_m: float = VehicleAccess.ENTER_RADIUS_M
@export_group("Water")
## Speed while the player is in the sea.
@export var swim_speed: float = 2.4
## Height the player floats at, above the sea floor.
@export var float_height: float = -1.15

## The car the player is in, or null on foot.
var current_vehicle: RaycastVehicle
## True while a talk, a menu or a cut sets the player still.
var movement_locked: bool = false
## True while the player carries the spouse. The wall still blocks both.
var carrying: bool = false
## Hit points. The HUD and the boot read this node.
var health: HealthComponent
## Counts down after the feet leave the ground, so a late jump still counts.
var _coyote: float = 0.0
## Counts down after a jump press, so an early press is not lost.
var _jump_buffer: float = 0.0

var _animator: CharacterAnimator
@onready var _collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("player")
	_build_animator()
	_build_health()


## Gives the body the real humanoid clips. The model is already turned around
## in `scenes/player.tscn`: the body looks along +Z, the player turns along -Z.
## The visible player is the modular body and the clothes of the profile.
## One health node per player, created here so every scene that spawns a player
## gets hit points without editing the scene file.
func _build_health() -> void:
	if health != null:
		return
	health = HealthComponent.new()
	health.name = "Health"
	add_child(health)


func _build_animator() -> void:
	var model := get_node_or_null("Model") as ModularCharacter
	if model == null:
		return
	# The slot's own profile wins: two worlds can hold two different looks. A
	# game started without a world (--dev-start) wears the menu profile.
	var look: Dictionary = ProfileStore.profile
	if GameSession.active and not GameSession.profile.is_empty():
		look = GameSession.profile
	model.build(look, false, false)
	var skeleton := model.skeleton
	if skeleton == null:
		return
	_animator = CharacterAnimator.new()
	_animator.name = "Animator"
	add_child(_animator)
	_animator.setup(skeleton, animator_blend)
	_animator.set_speed(0.0)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _physics_process(delta: float) -> void:
	if movement_locked:
		velocity = Vector3.ZERO
		return
	_handle_interact()
	if current_vehicle != null:
		return
	var swimming := _is_in_water()
	if swimming:
		# Float at the surface and never fall through the sea floor.
		var wanted_y := 0.0
		if global_position.y < float_height:
			wanted_y = 1.6
		elif global_position.y > float_height + 0.2:
			wanted_y = -0.4
		velocity.y = move_toward(velocity.y, wanted_y, 8.0 * delta)
	elif is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= tuning.gravity * delta
	var move := _move_direction()
	var sprinting := Input.is_action_pressed(InputActions.SPRINT) and not swimming
	var target_speed := swim_speed if swimming else tuning.walk_speed
	if not swimming and sprinting:
		target_speed = tuning.sprint_speed
	if carrying:
		target_speed *= CARRY_SPEED_SCALE
	var target := move * target_speed
	var rate := tuning.deceleration
	if move.length_squared() > 0.01:
		rate = tuning.run_acceleration if sprinting else tuning.walk_acceleration
	velocity.x = move_toward(velocity.x, target.x, rate * delta)
	velocity.z = move_toward(velocity.z, target.z, rate * delta)
	_apply_jump(delta, swimming)
	move_and_slide()
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if _animator != null:
		_animator.set_speed(flat_speed)
	if move.length_squared() > 0.01:
		var wanted_yaw := atan2(-move.x, -move.z)
		# The faster the body moves, the wider the turn it needs.
		var speed_ratio := clampf(flat_speed / maxf(tuning.sprint_speed, 0.001), 0.0, 1.0)
		var turn_rate := lerpf(tuning.turn_speed, tuning.sprint_turn_speed, speed_ratio)
		rotation.y = lerp_angle(rotation.y, wanted_yaw, turn_rate * delta)


## Jump with coyote time and a press buffer.
##
## The phone delay is real: a thumb can lift a moment before the feet leave a
## ledge, or press a moment before they land. [member CharacterTuning.coyote_time]
## and [member CharacterTuning.jump_buffer] forgive both, so a jump that looked
## late still happens. Two jumps in one air time are impossible: the launch
## zeroes the coyote timer.
func _apply_jump(delta: float, swimming: bool) -> void:
	if is_on_floor() and not swimming:
		_coyote = tuning.coyote_time
	else:
		_coyote = maxf(_coyote - delta, 0.0)
	if Input.is_action_just_pressed(InputActions.JUMP):
		_jump_buffer = tuning.jump_buffer
	else:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	if swimming or carrying or _jump_buffer <= 0.0 or _coyote <= 0.0:
		return
	# v = sqrt(2 * g * h) reaches exactly jump_height, whatever the gravity is.
	velocity.y = sqrt(2.0 * tuning.gravity * tuning.jump_height)
	_jump_buffer = 0.0
	_coyote = 0.0


## The touch button and the key both only set the action state: a
## [TouchScreenButton] calls [method Input.action_press] and sends no event, so
## reading an input event here never fired. The state is polled instead.
func _handle_interact() -> void:
	if not Input.is_action_just_pressed(InputActions.INTERACT):
		return
	if current_vehicle != null:
		exit_vehicle()
	elif carrying:
		return
	elif not enter_nearest_vehicle():
		Dialogue.try_start_nearby()


## Enters the closest car inside [member enter_radius_m]. Returns true on success.
func enter_nearest_vehicle() -> bool:
	var vehicle := _nearest_vehicle()
	if vehicle == null:
		return false
	enter_vehicle(vehicle)
	return true


func enter_vehicle(vehicle: RaycastVehicle) -> void:
	if current_vehicle != null or vehicle == null or carrying:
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


## True inside a [Area3D] in the `water` group, which `WorldBuilder` adds over
## the sea.
func _is_in_water() -> bool:
	for node: Node in get_tree().get_nodes_in_group("water"):
		var area := node as Area3D
		if area != null and area.overlaps_body(self):
			return true
	return false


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
	var input := Input.get_vector(
		InputActions.MOVE_LEFT,
		InputActions.MOVE_RIGHT,
		InputActions.MOVE_FORWARD,
		InputActions.MOVE_BACK
	)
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
