class_name Spouse
extends Node3D
## The wife or husband of the player: a modular body, a daily plan and a small
## walk of its own.
##
## The plan follows the clock the game already runs: sleep at night, home in the
## morning, the market around noon, the beach in the late afternoon. The spouse
## walks to the point of the plan; the controller gives those points, because
## the baked house geometry has no named furniture.
##
## The node has no physics body, like the crowd. It is the player's partner, so
## it never culls and never falls silent: [method hold] stops it for a talk and
## [method follow] makes it walk behind the player to the beach.

const WALK_SPEED: float = 1.15
const STOP_DISTANCE: float = 0.7
const FOLLOW_DISTANCE: float = 1.8
const BLINK_SHAPE: String = "blink"
const BLINK_SECONDS: float = 0.14
const BLINK_MIN_SECONDS: float = 2.5
const BLINK_MAX_SECONDS: float = 6.0

## `sleep`, `home`, `market`, `beach` or `walk`.
var current_plan: StringName = &"home"
## True while the spouse stands still for a talk or a pose.
var held: bool = false
## True while the spouse walks behind the player.
var following: bool = false
var character: ModularCharacter
## The look the body was built from. The save keeps the same dictionary.
var profile: Dictionary = {}

var _animator: CharacterAnimator
var _goal: Vector3 = Vector3.ZERO
var _has_goal: bool = false
var _sit: bool = false
var _points: Dictionary = {}
var _player: Node3D
var _blink_mesh: MeshInstance3D
var _blink_index: int = -1
var _blink_left: float = 0.0
var _blink_timer: float = 3.0
var _head_tilt: float = 0.0


## Builds the body and the animation player. Returns false when the wardrobe
## files are missing, so a broken install shows no spouse instead of crashing.
func setup(look: Dictionary) -> bool:
	profile = look.duplicate(true)
	character = ModularCharacter.new()
	character.name = "Character"
	add_child(character)
	if not character.build(profile, false, false, false):
		push_warning("Spouse: could not build the body")
		return false
	if character.skeleton != null:
		_animator = CharacterAnimator.new()
		_animator.name = "Animator"
		add_child(_animator)
		_animator.setup(character.skeleton, false)
		_play(&"idle")
	_collect_blink(character.body_mesh)
	_blink_timer = randf_range(BLINK_MIN_SECONDS, BLINK_MAX_SECONDS)
	add_to_group(&"spouse")
	return true


## The points the daily plan uses. Missing points keep the home point.
func assign_points(home: Vector3, bed: Vector3, market: Vector3, beach: Vector3) -> void:
	_points = {"home": home, "bed": bed, "market": market, "beach": beach}
	_goal = home
	_has_goal = true


## The plan of an hour of the day.
static func plan_for(hour: int) -> StringName:
	if hour >= 23 or hour < 7:
		return &"sleep"
	if hour < 12:
		return &"home"
	if hour < 16:
		return &"market"
	if hour < 19:
		return &"beach"
	return &"home"


## Follows the clock: picks the plan and walks to its point. Called by the
## controller about once a second, never every frame.
func update_schedule(hour: int) -> void:
	if following or held:
		return
	var plan := plan_for(hour)
	if plan == current_plan and _has_goal:
		return
	current_plan = plan
	var key := "home"
	match plan:
		&"sleep":
			key = "bed"
		&"market":
			key = "market"
		&"beach":
			key = "beach"
	if _points.has(key):
		set_goal(_points[key], plan == &"sleep")


## Walks to [param point]. [param sit] plays the sit clip on arrival.
func set_goal(point: Vector3, sit: bool = false) -> void:
	_goal = point
	_sit = sit
	_has_goal = true
	following = false
	_play(&"walk")


## Walks behind the player, up to [constant FOLLOW_DISTANCE].
func follow(target: Node3D) -> void:
	_player = target
	following = true
	_has_goal = false
	_play(&"walk")


## Stops following and returns to the plan.
func stop_following() -> void:
	following = false
	_player = null
	update_schedule(int(GameSession.clock_minutes / 60.0))


## Stops for a talk and turns to [param face_point].
func hold(face_point: Vector3) -> void:
	held = true
	following = false
	_has_goal = false
	velocity_zero()
	_face(face_point)
	_play(&"idle")


## Ends the talk.
func release() -> void:
	held = false
	update_schedule(int(GameSession.clock_minutes / 60.0))


## Puts the spouse at [param point] without walking, for a carry or a seat.
func teleport(point: Vector3, yaw: float = NAN) -> void:
	position = point
	if not is_nan(yaw):
		rotation.y = yaw
	_has_goal = false
	velocity_zero()


## Stops the walk.
func velocity_zero() -> void:
	_has_goal = false


## The pose name the portrait and the couple poses use.
func face(point: Vector3) -> void:
	_face(point)


## The world point of the head, for the portrait camera.
func head_position() -> Vector3:
	if character == null or character.skeleton == null:
		return global_position + Vector3.UP * 1.6
	var skeleton := character.skeleton
	var index := CouplePose.bone_index(skeleton, "head")
	if index < 0:
		return global_position + Vector3.UP * 1.6
	return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin


## The walk speed the save and the tests read.
func walk_speed() -> float:
	return WALK_SPEED


## A tiny head tilt for the dialogue expression. No emotion shape key exists on
## the body, so the tilt and the blink are the whole face language:
## `neutral`, `smile`, `angry`, `sad`. Reported as missing shape keys.
func set_expression(expression: StringName) -> void:
	match expression:
		&"smile":
			_head_tilt = deg_to_rad(-6.0)
		&"angry":
			_head_tilt = deg_to_rad(8.0)
		&"sad":
			_head_tilt = deg_to_rad(10.0)
		_:
			_head_tilt = 0.0
	_apply_head_tilt()


func _process(delta: float) -> void:
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_left = BLINK_SECONDS
		_blink_timer = randf_range(BLINK_MIN_SECONDS, BLINK_MAX_SECONDS)
	if _blink_left > 0.0:
		_blink_left -= delta
	_animate_blink()
	if held:
		return
	if following:
		_follow_step(delta)
		return
	if not _has_goal:
		return
	var flat := Vector3(_goal.x - position.x, 0.0, _goal.z - position.z)
	if flat.length() <= STOP_DISTANCE:
		_has_goal = false
		position.y = _goal.y
		_play(&"sit" if _sit else &"idle")
		return
	var step := flat.normalized() * WALK_SPEED * delta
	position.x += step.x
	position.z += step.z
	position.y = lerpf(position.y, _goal.y, minf(1.0, delta * 4.0))
	_face(_goal)


func _follow_step(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		following = false
		return
	var target := _player.global_position
	var flat := Vector3(target.x - position.x, 0.0, target.z - position.z)
	if flat.length() <= FOLLOW_DISTANCE:
		_play(&"idle")
		_face(target)
		return
	var step := flat.normalized() * WALK_SPEED * delta
	position.x += step.x
	position.z += step.z
	position.y = lerpf(position.y, target.y, minf(1.0, delta * 4.0))
	_face(target)


func _face(point: Vector3) -> void:
	var flat := Vector3(point.x - position.x, 0.0, point.z - position.z)
	if flat.length_squared() < 0.0001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), 0.25)


func _play(clip: StringName) -> void:
	if _animator == null:
		return
	_animator.play(clip)
	if _animator.player != null:
		_animator.player.speed_scale = 1.0


func _collect_blink(instance: MeshInstance3D) -> void:
	_blink_mesh = null
	_blink_index = -1
	if instance == null:
		return
	var array_mesh := instance.mesh as ArrayMesh
	if array_mesh == null:
		return
	for index: int in range(array_mesh.get_blend_shape_count()):
		if array_mesh.get_blend_shape_name(index) == BLINK_SHAPE:
			_blink_mesh = instance
			_blink_index = index
			return


func _animate_blink() -> void:
	if _blink_mesh == null or _blink_index < 0:
		return
	var weight := 1.0 if _blink_left > BLINK_SECONDS * 0.5 else 0.0
	_blink_mesh.set_blend_shape_value(_blink_index, weight)


func _apply_head_tilt() -> void:
	if character == null or character.skeleton == null:
		return
	var index := CouplePose.bone_index(character.skeleton, "head")
	if index < 0:
		return
	var rest := character.skeleton.get_bone_rest(index).basis.get_euler()
	var basis := Basis.from_euler(rest + Vector3(_head_tilt, 0.0, 0.0))
	character.skeleton.set_bone_pose_rotation(index, Quaternion(basis))
