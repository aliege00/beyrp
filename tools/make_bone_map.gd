extends SceneTree
## Writes the Godot humanoid bone map for the MPFB "game_engine" rig.
##
## The rig keeps MPFB's own bone names, because renaming bones after weighting
## risks broken skin weights. Godot retargeting works from a BoneMap instead:
## the map says which skeleton bone plays each SkeletonProfileHumanoid role.
##
##     godot --headless --path . -s tools/make_bone_map.gd

const OUTPUT_PATH: String = "res://assets/characters/humanoid_bone_map.tres"

## profile bone name -> MPFB game_engine bone name
const BONES: Dictionary = {
	"Root": "Root",
	"Hips": "pelvis",
	"Spine": "spine_01",
	"Chest": "spine_02",
	"UpperChest": "spine_03",
	"Neck": "neck_01",
	"Head": "head",
	"LeftShoulder": "clavicle_l",
	"LeftUpperArm": "upperarm_l",
	"LeftLowerArm": "lowerarm_l",
	"LeftHand": "hand_l",
	"LeftThumbMetacarpal": "thumb_01_l",
	"LeftThumbProximal": "thumb_02_l",
	"LeftThumbDistal": "thumb_03_l",
	"LeftIndexProximal": "index_01_l",
	"LeftIndexIntermediate": "index_02_l",
	"LeftIndexDistal": "index_03_l",
	"LeftMiddleProximal": "middle_01_l",
	"LeftMiddleIntermediate": "middle_02_l",
	"LeftMiddleDistal": "middle_03_l",
	"LeftRingProximal": "ring_01_l",
	"LeftRingIntermediate": "ring_02_l",
	"LeftRingDistal": "ring_03_l",
	"LeftLittleProximal": "pinky_01_l",
	"LeftLittleIntermediate": "pinky_02_l",
	"LeftLittleDistal": "pinky_03_l",
	"LeftUpperLeg": "thigh_l",
	"LeftLowerLeg": "calf_l",
	"LeftFoot": "foot_l",
	"LeftToes": "ball_l",
	"RightShoulder": "clavicle_r",
	"RightUpperArm": "upperarm_r",
	"RightLowerArm": "lowerarm_r",
	"RightHand": "hand_r",
	"RightThumbMetacarpal": "thumb_01_r",
	"RightThumbProximal": "thumb_02_r",
	"RightThumbDistal": "thumb_03_r",
	"RightIndexProximal": "index_01_r",
	"RightIndexIntermediate": "index_02_r",
	"RightIndexDistal": "index_03_r",
	"RightMiddleProximal": "middle_01_r",
	"RightMiddleIntermediate": "middle_02_r",
	"RightMiddleDistal": "middle_03_r",
	"RightRingProximal": "ring_01_r",
	"RightRingIntermediate": "ring_02_r",
	"RightRingDistal": "ring_03_r",
	"RightLittleProximal": "pinky_01_r",
	"RightLittleIntermediate": "pinky_02_r",
	"RightLittleDistal": "pinky_03_r",
	"RightUpperLeg": "thigh_r",
	"RightLowerLeg": "calf_r",
	"RightFoot": "foot_r",
	"RightToes": "ball_r",
}


func _init() -> void:
	var map := BoneMap.new()
	map.profile = SkeletonProfileHumanoid.new()
	for profile_bone: String in BONES:
		map.set_skeleton_bone_name(profile_bone, BONES[profile_bone])
	var error := ResourceSaver.save(map, OUTPUT_PATH)
	print("bone map saved: %s (%d bones, error %d)" % [OUTPUT_PATH, BONES.size(), error])
	quit(0 if error == OK else 1)
