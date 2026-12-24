class_name NpcCharacter
extends Node3D
## One person on the map: a real character model from `assets/characters`, a
## set of clothing pieces, a route to follow and the same retargeted humanoid
## clips the player uses.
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

const MODEL_DIR: String = "res://assets/characters/"
## LOD0 game model per person. The first four are men, the last four women.
const MODELS: Array[String] = [
	"npc_man_28",
	"npc_man_34",
	"npc_man_45",
	"npc_man_60",
	"npc_woman_24",
	"npc_woman_32",
	"npc_woman_40",
	"npc_woman_55",
]
const FEMALE_FROM: int = 4
## Above this distance the pose is advanced at [constant FAR_HZ] instead of
## every frame.
const FAR_DISTANCE: float = 45.0
const FAR_HZ: float = 4.0

var walk_speed: float = 1.2
var zone: StringName = &"city"
var mode: int = Mode.WALK
var route: PackedVector3Array = PackedVector3Array()
var cull_distance: float = 130.0
var sit_yaw: float = 0.0

var _skeleton: Skeleton3D
var _bones: Dictionary = {}
var _parts: Array[Dictionary] = []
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
	var body := MODELS[clampi(model_index, 0, MODELS.size() - 1)]
	var packed := load("%s%s/%s_game.glb" % [MODEL_DIR, body, body]) as PackedScene
	if packed == null:
		push_warning("NpcCharacter: missing model %s" % body)
		return
	var model := packed.instantiate()
	model.name = "Body"
	add_child(model)
	_skeleton = _find_skeleton(model)
	if _skeleton == null:
		push_warning("NpcCharacter: model %s has no skeleton" % body)
		return
	_cache_bones()
	var outfit := NpcOutfit.pick(zone, seed_value, model_index >= FEMALE_FROM)
	_dress(outfit)
	if points.size() >= 2:
		route = points
		position = route[0]
		_target = 1
		_face_towards(route[_target])
		_waits_left = 1 + seed_value % 2
	_start_animation()
	_update_clothing()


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
	_update_clothing()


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


func _cache_bones() -> void:
	for name: String in [
		"pelvis",
		"spine_01",
		"spine_02",
		"spine_03",
		"neck_01",
		"head",
		"upperarm_l",
		"lowerarm_l",
		"upperarm_r",
		"lowerarm_r",
		"thigh_l",
		"calf_l",
		"thigh_r",
		"calf_r",
	]:
		var index := _skeleton.find_bone(name)
		if index < 0:
			continue
		_bones[name] = index


func _dress(outfit: NpcOutfit) -> void:
	for part: Dictionary in outfit.parts():
		var instance := MeshInstance3D.new()
		instance.name = "Cloth_%s" % part["kind"]
		instance.mesh = part["mesh"] as Mesh
		instance.material_override = part["material"] as Material
		instance.scale = part["scale"]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(instance)
		_parts.append({"node": instance, "kind": part["kind"]})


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


## Follows the bones with the clothing pieces. Each piece is a child of this
## node, so the transform is built in local space.
func _update_clothing() -> void:
	if _skeleton == null:
		return
	var to_local := global_transform.affine_inverse() * _skeleton.global_transform
	for part: Dictionary in _parts:
		var node := part["node"] as MeshInstance3D
		var kind: StringName = part["kind"]
		match kind:
			&"spine":
				node.transform = Transform3D(Basis(), _bone_local("spine_02", to_local))
			&"pelvis":
				node.transform = Transform3D(Basis(), _bone_local("pelvis", to_local))
			&"head":
				node.transform = Transform3D(
					Basis(), _bone_local("head", to_local) + Vector3(0.0, 0.12, 0.0)
				)
			&"arm_l":
				node.transform = _limb_transform("upperarm_l", "lowerarm_l", 0.5, to_local)
			&"arm_r":
				node.transform = _limb_transform("upperarm_r", "lowerarm_r", 0.5, to_local)
			&"leg_l":
				node.transform = _limb_transform("thigh_l", "calf_l", 0.5, to_local)
			&"leg_r":
				node.transform = _limb_transform("thigh_r", "calf_r", 0.5, to_local)


func _bone_local(bone: String, to_local: Transform3D) -> Vector3:
	if not _bones.has(bone):
		return Vector3.ZERO
	var pose := _skeleton.get_bone_global_pose(_bones[bone]).origin
	return to_local * pose


## A limb piece sits halfway between two bones and points along them.
func _limb_transform(
	from_bone: String, to_bone: String, along: float, to_local: Transform3D
) -> Transform3D:
	if not _bones.has(from_bone) or not _bones.has(to_bone):
		return Transform3D()
	var start := to_local * _skeleton.get_bone_global_pose(_bones[from_bone]).origin
	var end := to_local * _skeleton.get_bone_global_pose(_bones[to_bone]).origin
	var delta := end - start
	if delta.length_squared() < 0.0001:
		return Transform3D(Basis(), start)
	var point := start + delta * along
	return Transform3D(Basis(Quaternion(Vector3.UP, delta.normalized())), point)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
