class_name CouplePose
extends RefCounted
## The two-person poses: hug, cheek, forehead and lip kiss, head pat, joke and
## the carry.
##
## These are NOT motion-captured clips. The free clip library has no two-person
## animation, so a pose is a small set of bone rotations written here and
## blended in over a short time. They are rough on purpose: the camera cut and
## the fade hide the hands, and the report says which pose is real and which is
## bone code.
##
## The skeleton bone names differ between the MPFB body and a retargeted clip,
## so every bone is looked up by a list of candidate names. A missing bone is
## skipped, never fatal.

## Degrees around each local axis per pose and bone. The key is the pose name,
## the value a dictionary of bone name -> Vector3 of degrees.
const POSES: Dictionary = {
	"hug":
	{
		"upperarm_l": Vector3(0.0, 10.0, -55.0),
		"upperarm_r": Vector3(0.0, -10.0, 55.0),
		"lowerarm_l": Vector3(20.0, 0.0, -45.0),
		"lowerarm_r": Vector3(20.0, 0.0, 45.0),
		"spine_02": Vector3(6.0, 0.0, 0.0),
	},
	"kiss":
	{
		"head": Vector3(12.0, 0.0, 8.0),
		"neck_01": Vector3(8.0, 0.0, 0.0),
		"upperarm_l": Vector3(0.0, 0.0, -25.0),
		"upperarm_r": Vector3(0.0, 0.0, 25.0),
	},
	"head_pat":
	{
		"upperarm_r": Vector3(-70.0, 0.0, 25.0),
		"lowerarm_r": Vector3(-55.0, 0.0, 0.0),
		"head": Vector3(-6.0, 0.0, 0.0),
	},
	"joke":
	{
		"upperarm_l": Vector3(0.0, 0.0, -35.0),
		"upperarm_r": Vector3(0.0, 0.0, 35.0),
		"head": Vector3(-8.0, 0.0, 0.0),
	},
	"carry":
	{
		"upperarm_l": Vector3(-60.0, 0.0, -20.0),
		"upperarm_r": Vector3(-60.0, 0.0, 20.0),
		"lowerarm_l": Vector3(-45.0, 0.0, 0.0),
		"lowerarm_r": Vector3(-45.0, 0.0, 0.0),
		"spine_03": Vector3(4.0, 0.0, 0.0),
	},
	"eat":
	{
		"upperarm_r": Vector3(-35.0, 0.0, 28.0),
		"lowerarm_r": Vector3(-95.0, 0.0, 0.0),
		"head": Vector3(10.0, 0.0, 0.0),
	},
	"drink":
	{
		"upperarm_r": Vector3(-20.0, 0.0, 22.0),
		"lowerarm_r": Vector3(-110.0, 0.0, 0.0),
		"head": Vector3(-4.0, 0.0, 0.0),
	},
}
## Where the second person stands for each pose, in metres in front of the first.
const PLACEMENT: Dictionary = {
	"hug": 0.62,
	"kiss": 0.42,
	"head_pat": 0.55,
	"joke": 0.75,
	"carry": 0.0,
}
## Candidate bone names per logical bone, in Godot's Skeleton3D.
const BONES: Dictionary = {
	"upperarm_l": ["upperarm_l", "DEF-upper_arm.L"],
	"upperarm_r": ["upperarm_r", "DEF-upper_arm.R"],
	"lowerarm_l": ["lowerarm_l", "DEF-forearm.L"],
	"lowerarm_r": ["lowerarm_r", "DEF-forearm.R"],
	"head": ["head", "DEF-head"],
	"neck_01": ["neck_01", "DEF-neck"],
	"spine_02": ["spine_02", "DEF-spine.002"],
	"spine_03": ["spine_03", "DEF-spine.003"],
}


## The bone index of a logical bone in [param skeleton], or -1.
static func bone_index(skeleton: Skeleton3D, logical: String) -> int:
	if skeleton == null:
		return -1
	var names: Array = BONES.get(logical, [logical])
	for name: String in names:
		var index := skeleton.find_bone(name)
		if index >= 0:
			return index
	return -1


## Applies [param pose] to [param skeleton] with [param weight] 0..1. A weight
## of 0 restores the rest pose of the bones the pose touches.
static func apply(skeleton: Skeleton3D, pose: String, weight: float) -> void:
	if skeleton == null or not POSES.has(pose):
		return
	var values: Dictionary = POSES[pose]
	for logical: String in values.keys():
		var index := bone_index(skeleton, logical)
		if index < 0:
			continue
		var degrees: Vector3 = values[logical]
		var rest := skeleton.get_bone_rest(index).basis.get_euler()
		var wanted := Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z))
		var blended: Vector3 = rest.lerp(rest + wanted, clampf(weight, 0.0, 1.0))
		var basis := Basis.from_euler(blended)
		skeleton.set_bone_pose_rotation(index, Quaternion(basis))


## Clears every pose this class can write.
static func clear(skeleton: Skeleton3D) -> void:
	for pose: String in POSES.keys():
		apply(skeleton, pose, 0.0)


## Distance the two people stand apart for [param pose].
static func spacing(pose: String) -> float:
	return float(PLACEMENT.get(pose, 0.6))
