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
## A positive X on an arm bone swings it forward (the body faces -Y in the rig),
## a negative Z on the left arm brings it in across the chest, and the right arm
## mirrors the left: the X keeps its sign, the Y and Z flip. A positive X on the
## lower arm bends the elbow. These numbers come from the four-frame contact
## sheets in `docs/renders/couple/`: the hands reach the other body and no bone
## goes through it.
const POSES: Dictionary = {
	"hug":
	{
		"upperarm_l": Vector3(40.0, 0.0, -35.0),
		"upperarm_r": Vector3(40.0, 0.0, 35.0),
		"lowerarm_l": Vector3(45.0, 0.0, 0.0),
		"lowerarm_r": Vector3(45.0, 0.0, 0.0),
		"spine_02": Vector3(6.0, 0.0, 0.0),
		"head": Vector3(0.0, 18.0, 4.0),
	},
	"kiss_cheek":
	{
		"head": Vector3(4.0, 22.0, 10.0),
		"neck_01": Vector3(2.0, 8.0, 6.0),
		"upperarm_l": Vector3(10.0, 0.0, -45.0),
		"upperarm_r": Vector3(10.0, 0.0, 45.0),
		"lowerarm_l": Vector3(40.0, 0.0, 0.0),
		"lowerarm_r": Vector3(40.0, 0.0, 0.0),
		"spine_02": Vector3(3.0, 0.0, 0.0),
	},
	"kiss_forehead":
	{
		"head": Vector3(16.0, 8.0, 0.0),
		"neck_01": Vector3(10.0, 4.0, 0.0),
		"upperarm_l": Vector3(10.0, 0.0, -45.0),
		"upperarm_r": Vector3(10.0, 0.0, 45.0),
		"lowerarm_l": Vector3(40.0, 0.0, 0.0),
		"lowerarm_r": Vector3(40.0, 0.0, 0.0),
		"spine_02": Vector3(3.0, 0.0, 0.0),
	},
	"kiss_lips":
	{
		"head": Vector3(6.0, 6.0, 0.0),
		"neck_01": Vector3(4.0, 3.0, 0.0),
		"upperarm_l": Vector3(10.0, 0.0, -45.0),
		"upperarm_r": Vector3(10.0, 0.0, 45.0),
		"lowerarm_l": Vector3(40.0, 0.0, 0.0),
		"lowerarm_r": Vector3(40.0, 0.0, 0.0),
		"spine_02": Vector3(3.0, 0.0, 0.0),
	},
	"head_pat":
	{
		# The shoulder lifts the arm first; without it the palm stops 5 cm short
		# of the partner's head and the pat does not touch.
		"clavicle_r": Vector3(0.0, 0.0, 18.0),
		"upperarm_r": Vector3(114.0, 0.0, 4.0),
		"lowerarm_r": Vector3(4.0, 0.0, 0.0),
		"spine_02": Vector3(5.0, 0.0, 0.0),
		"head": Vector3(-6.0, 0.0, 0.0),
	},
	"joke":
	{
		"upperarm_l": Vector3(30.0, 0.0, -20.0),
		"upperarm_r": Vector3(30.0, 0.0, 20.0),
		"lowerarm_l": Vector3(55.0, 0.0, 0.0),
		"lowerarm_r": Vector3(55.0, 0.0, 0.0),
		"spine_02": Vector3(-4.0, 0.0, 0.0),
		"head": Vector3(-8.0, 0.0, 0.0),
	},
	"carry":
	{
		# The player's half of the bridal carry: both arms are under the partner's
		# back and hips, with a short lean back against the weight.
		"upperarm_l": Vector3(-6.0, 0.0, -62.0),
		"upperarm_r": Vector3(0.0, 0.0, 57.0),
		"lowerarm_l": Vector3(88.0, 0.0, 0.0),
		"lowerarm_r": Vector3(82.0, 0.0, 0.0),
		"spine_02": Vector3(-6.0, 0.0, 0.0),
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
## The poses the second person plays for a couple pose, when its own body does
## not play [constant POSES]. The carry is the one pose where the two bodies do
## different things: the partner lies horizontal in the arms.
const PARTNER_POSES: Dictionary = {
	"carry":
	{
		# Lying on the back, head toward the player, arms round the player's
		# neck. The partner looks the same way as the player and tips back, so
		# the face stays up; `+ PI` in the old carry turned the back up instead.
		"pelvis": Vector3(-80.0, 0.0, 0.0),
		"thigh_l": Vector3(-15.0, 0.0, -12.0),
		"thigh_r": Vector3(-15.0, 0.0, 12.0),
		"calf_l": Vector3(-55.0, 0.0, 0.0),
		"calf_r": Vector3(-55.0, 0.0, 0.0),
		"upperarm_l": Vector3(95.0, 0.0, -45.0),
		"upperarm_r": Vector3(95.0, 0.0, 45.0),
		"lowerarm_l": Vector3(80.0, 0.0, 0.0),
		"lowerarm_r": Vector3(80.0, 0.0, 0.0),
		"neck_01": Vector3(-6.0, 0.0, 0.0),
		"head": Vector3(-8.0, 20.0, 8.0),
	},
}
## Where the second person stands for each pose, in metres in front of the first.
const PLACEMENT: Dictionary = {
	"hug": 0.48,
	"kiss_cheek": 0.43,
	"kiss_forehead": 0.44,
	"kiss_lips": 0.41,
	"head_pat": 0.40,
	"joke": 0.62,
	"carry": 0.55,
}
## Candidate bone names per logical bone, in Godot's Skeleton3D.
const BONES: Dictionary = {
	"upperarm_l": ["upperarm_l", "DEF-upper_arm.L"],
	"upperarm_r": ["upperarm_r", "DEF-upper_arm.R"],
	"clavicle_r": ["clavicle_r", "DEF-shoulder.R"],
	"lowerarm_l": ["lowerarm_l", "DEF-forearm.L"],
	"lowerarm_r": ["lowerarm_r", "DEF-forearm.R"],
	"pelvis": ["pelvis", "DEF-spine"],
	"head": ["head", "DEF-head"],
	"neck_01": ["neck_01", "DEF-neck"],
	"thigh_l": ["thigh_l", "DEF-thigh.L"],
	"thigh_r": ["thigh_r", "DEF-thigh.R"],
	"calf_l": ["calf_l", "DEF-shin.L"],
	"calf_r": ["calf_r", "DEF-shin.R"],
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
	_set_bones(skeleton, POSES[pose], weight)


## Applies the second person's half of [param pose]. Most poses are the same for
## both bodies; the carry is not, so it has its own entry.
static func apply_partner(skeleton: Skeleton3D, pose: String, weight: float) -> void:
	if skeleton == null:
		return
	if PARTNER_POSES.has(pose):
		_set_bones(skeleton, PARTNER_POSES[pose], weight)
		return
	apply(skeleton, pose, weight)


static func _set_bones(skeleton: Skeleton3D, values: Dictionary, weight: float) -> void:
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


## Clears every pose this class can write, both halves.
static func clear(skeleton: Skeleton3D) -> void:
	if skeleton == null:
		return
	for pose: String in POSES.keys():
		_set_bones(skeleton, POSES[pose], 0.0)
	for pose: String in PARTNER_POSES.keys():
		_set_bones(skeleton, PARTNER_POSES[pose], 0.0)


## Distance the two people stand apart for [param pose].
static func spacing(pose: String) -> float:
	return float(PLACEMENT.get(pose, 0.6))
