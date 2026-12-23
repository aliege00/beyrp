class_name NpcCharacter
extends Node3D
## One person on the map: a real character model from `assets/characters`, a
## set of clothing pieces, a procedural walk cycle and a route to follow.
##
## The models have a 53-bone MPFB skeleton but no animation clips, so the walk
## is made here from four bones per leg and arm. That keeps one shared skeleton
## and no animation data, which is what a phone needs for a crowd.
##
## A person far from the player stops drawing and stops moving; the route
## carries on when the player comes back. There is no physics body: routes are
## laid on the roads and the paths, where nothing blocks the way.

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

var walk_speed: float = 1.2
var zone: StringName = &"city"
var mode: int = Mode.WALK
var route: PackedVector3Array = PackedVector3Array()
var cull_distance: float = 130.0
var sit_yaw: float = 0.0

var _skeleton: Skeleton3D
var _bones: Dictionary = {}
var _rest: Dictionary = {}
var _parts: Array[Dictionary] = []
var _phase: float = 0.0
var _bob: float = 0.0
var _target: int = 1
var _direction: int = 1
var _wait: float = 0.0
var _waits_left: int = 1
var _player: Node3D
var _animate_extra: float = 0.0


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
	_update_clothing()
	_animate(0.0)


## Stands still and looks around. [param yaw] is the facing angle.
func set_idle(at: Vector3, yaw: float) -> void:
	mode = Mode.PAUSE
	position = at
	rotation.y = yaw
	_wait = 1000000.0
	_animate(0.0)


## Sits on [param seat]. The hips drop to the seat height and the knees bend.
func set_sitting(seat: Vector3, yaw: float) -> void:
	mode = Mode.SIT
	position = seat
	rotation.y = yaw
	sit_yaw = yaw
	_animate(0.0)


func _process(delta: float) -> void:
	if _skeleton == null:
		return
	var player := _player_node()
	if player != null and global_position.distance_to(player.global_position) > cull_distance:
		visible = false
		return
	visible = true
	match mode:
		Mode.WALK:
			_walk(delta)
		Mode.PAUSE:
			_wait -= delta
			if _wait <= 0.0:
				mode = Mode.WALK
		Mode.SIT:
			pass
	_animate(delta)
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
	_phase += delta * (5.2 + walk_speed * 1.6)


func _reach_point() -> void:
	if _waits_left > 0 and route.size() > 3:
		_waits_left -= 1
		mode = Mode.PAUSE
		_wait = 1.6 + fmod(_bob, 2.0)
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
		_rest[name] = _skeleton.get_bone_rest(index).basis.get_rotation_quaternion()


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


## Poses the four limbs and the spine for a walk, an idle breath or a sit.
func _animate(delta: float) -> void:
	if _skeleton == null:
		return
	_bob += delta
	var walking := mode == Mode.WALK
	var swing := sin(_phase) * (0.62 if walking else 0.0)
	var lift := maxf(0.0, -sin(_phase)) * (0.85 if walking else 0.0)
	var breath := sin(_bob * 1.7) * 0.02
	var sit := mode == Mode.SIT
	var thigh := -1.25 if sit else swing * 0.5
	var calf := 1.15 if sit else lift * 0.6
	_pose("thigh_l", Vector3.RIGHT, thigh)
	_pose("calf_l", Vector3.RIGHT, calf)
	_pose("thigh_r", Vector3.RIGHT, -thigh)
	_pose("calf_r", Vector3.RIGHT, calf)
	_pose_arm("upperarm_l", -1.15, swing * 0.55)
	_pose_arm("upperarm_r", 1.15, -swing * 0.55)
	_pose("lowerarm_l", Vector3.RIGHT, -0.18 - lift * 0.15)
	_pose("lowerarm_r", Vector3.RIGHT, -0.18 - lift * 0.15)
	_pose("spine_01", Vector3.RIGHT, breath + (0.16 if sit else 0.0))
	_pose("neck_01", Vector3.RIGHT, -0.04 + breath * 0.5)
	_pose("head", Vector3.UP, 0.0 if walking else sin(_bob * 0.7) * 0.25)
	_skeleton.force_update_all_bone_transforms()


func _pose(bone: String, axis: Vector3, angle: float) -> void:
	if not _bones.has(bone):
		return
	var rest: Quaternion = _rest[bone]
	_skeleton.set_bone_pose_rotation(_bones[bone], rest * Quaternion(axis, angle))


## Arm needs two rotations: one to bring the A-pose arm down, one to swing it.
func _pose_arm(bone: String, down: float, swing: float) -> void:
	if not _bones.has(bone):
		return
	var rest: Quaternion = _rest[bone]
	var pose := rest * Quaternion(Vector3.BACK, down) * Quaternion(Vector3.RIGHT, swing)
	_skeleton.set_bone_pose_rotation(_bones[bone], pose)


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
