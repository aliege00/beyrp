class_name NpcCharacter
extends Node3D
## One person on the map: a modular body from `assets/characters/wardrobe`, the
## clothes the catalog picks for the zone, a route to follow and the same
## retargeted humanoid clips the player uses.
##
## The walk, idle and sit clips come from the Quaternius library through
## [CharacterAnimator]. The walk clip plays faster or slower to match the
## person's speed, so the feet do not slide much. No bone is posed by hand.
##
## A person far from the player stops drawing; between 45 m and the cull
## distance the pose is only advanced four times a second, which is enough to
## read from that far and saves phone time. There is no physics body: routes
## are laid on the roads and the paths, where nothing blocks the way.

enum Mode { WALK, PAUSE, SIT }

## Above this distance the pose is advanced at [constant FAR_HZ] instead of
## every frame.
const FAR_DISTANCE: float = 45.0
const FAR_HZ: float = 4.0
const FEMALE_FROM: int = 4
const MODEL_COUNT: int = 8

var walk_speed: float = 1.2
var zone: StringName = &"city"
var mode: int = Mode.WALK
var route: PackedVector3Array = PackedVector3Array()
var cull_distance: float = 130.0
var sit_yaw: float = 0.0
var character: ModularCharacter

var _skeleton: Skeleton3D
var _animator: CharacterAnimator
var _target: int = 1
var _direction: int = 1
var _wait: float = 0.0
var _waits_left: int = 1
var _player: Node3D
var _far_time: float = 0.0


## Builds the body and the clothes. Call after the node is in the scene tree.
func setup(
	model_index: int, look_zone: StringName, points: PackedVector3Array, seed_value: int
) -> void:
	zone = look_zone
	walk_speed = 1.05 + fmod(float(seed_value) * 0.37, 0.45)
	var female := model_index >= FEMALE_FROM
	var profile := NpcOutfit.pick(zone, seed_value, female)
	character = ModularCharacter.new()
	character.name = "Character"
	add_child(character)
	if not character.build(profile, false, true, true):
		push_warning("NpcCharacter: could not build the modular body")
		return
	_skeleton = character.skeleton
	if points.size() >= 2:
		route = points
		position = route[0]
		_target = 1
		_face_towards(route[_target])
		_waits_left = 1 + seed_value % 2
		_start_animation()


## Stands still and looks around. [param yaw] is the facing angle.
func set_idle(at: Vector3, yaw: float) -> void:
	mode = Mode.PAUSE
	position = at
	rotation.y = yaw
	_wait = 1000000.0
	_play(&"idle")


## Sits on [param seat]. The sit clip drops the hips and bends the knees.
func set_sitting(seat: Vector3, yaw: float) -> void:
	mode = Mode.SIT
	position = seat
	rotation.y = yaw
	sit_yaw = yaw
	_play(&"sit")


func _process(delta: float) -> void:
	if _skeleton == null:
		return
	var distance := 0.0
	var player := _player_node()
	if player != null:
		distance = global_position.distance_to(player.global_position)
	if player != null and distance > cull_distance:
		visible = false
		return
	visible = true
	_update_animation_rate(delta, distance)
	match mode:
		Mode.WALK:
			_walk(delta)
		Mode.PAUSE:
			_wait -= delta
			if _wait <= 0.0:
				mode = Mode.WALK
				_play(&"walk")
		Mode.SIT:
			pass


func _walk(delta: float) -> void:
	if route.size() < 2:
		return
	var goal := route[_target]
	var flat := Vector3(goal.x - position.x, 0.0, goal.z - position.z)
	if flat.length() < 0.5:
		_reach_point()
		return
	var step := flat.normalized() * walk_speed * delta
	position.x += step.x
	position.z += step.z
	position.y = lerpf(position.y, goal.y, minf(1.0, delta * 4.0))
	_face_towards(goal)


func _reach_point() -> void:
	if _waits_left > 0 and route.size() > 3:
		_waits_left -= 1
		mode = Mode.PAUSE
		_wait = 1.6 + fmod(float(route.size()), 2.0)
		_play(&"idle")
		return
	if _target + _direction >= route.size() or _target + _direction < 0:
		_direction = -_direction
	_target = clampi(_target + _direction, 0, route.size() - 1)
	if _target == route.size() - 1 or _target == 0:
		_waits_left = 1


func _face_towards(point: Vector3) -> void:
	var flat := Vector3(point.x - position.x, 0.0, point.z - position.z)
	if flat.length_squared() < 0.0001:
		return
	# The model looks along its local +Z, so the yaw is atan2(x, z).
	rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), 0.25)


func _player_node() -> Node3D:
	if _player != null and is_instance_valid(_player):
		return _player
	_player = get_tree().get_first_node_in_group("player") as Node3D
	return _player


func _start_animation() -> void:
	_animator = CharacterAnimator.new()
	_animator.name = "Animator"
	add_child(_animator)
	_animator.setup(_skeleton, false)
	_play(&"walk")


## Plays one clip and sets the speed so the feet keep up with the route.
func _play(clip: StringName) -> void:
	if _animator == null:
		return
	_animator.play(clip)
	if _animator.player == null:
		return
	if clip == &"walk":
		# The walk clip covers about 1.5 m/s at normal speed.
		_animator.player.speed_scale = clampf(walk_speed / 1.5, 0.55, 1.6)
	else:
		_animator.player.speed_scale = 1.0


## Far people keep their pose but only advance it [constant FAR_HZ] times a
## second; the walk itself is still stepped every frame.
func _update_animation_rate(delta: float, distance: float) -> void:
	if _animator == null or _animator.player == null:
		return
	var far := distance > FAR_DISTANCE
	_animator.player.active = not far
	if not far:
		_far_time = 0.0
		return
	_far_time += delta
	if _far_time < 1.0 / FAR_HZ:
		return
	_animator.player.advance(_far_time)
	_far_time = 0.0
