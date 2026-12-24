extends Node3D
## Turns the Quaternius Universal Animation Library into clips for the MPFB
## characters.
##
## Both rigs are mapped to Godot's [SkeletonProfileHumanoid] with a [BoneMap],
## which is the table that says which skeleton bone plays each humanoid role.
## Import-time Retarget would also rewrite the rest pose of nine MPFB bodies
## (`Overwrite Axis`), and with no GPU here that change cannot be looked at, so
## the clips are rebased instead: every pose is moved from the UAL rest into the
## MPFB rest of the same humanoid bone. The rotations are exact, the clips stay
## in place, and the bodies keep the rest pose they were rendered with.
##
##     godot --headless --path . tools/retarget_animations.tscn
##
## Writes `assets/characters/animations/ual_humanoid.res` and
## `assets/characters/ual_bone_map.tres`, and prints a short report.

const UAL_SCENE: String = "res://assets/characters/animations/ual1_standard.glb"
const HERO_SCENE: String = "res://assets/characters/hero/hero_high.glb"
const MPFB_MAP_PATH: String = "res://assets/characters/humanoid_bone_map.tres"
const UAL_MAP_PATH: String = "res://assets/characters/ual_bone_map.tres"
const OUTPUT_PATH: String = "res://assets/characters/animations/ual_humanoid.res"

## Clip name in the game -> clip name in the Quaternius library.
const CLIPS: Dictionary = {
	&"idle": &"Idle",
	&"walk": &"Walk",
	&"jog": &"Jog_Fwd",
	&"sprint": &"Sprint",
	&"sit": &"Sitting_Idle",
	&"talk": &"Idle_Talking",
	&"interact": &"Interact",
}

## Humanoid profile bone -> Quaternius (Rigify DEF) bone.
const UAL_BONES: Dictionary = {
	"Root": "root",
	"Hips": "DEF-hips",
	"Spine": "DEF-spine.001",
	"Chest": "DEF-spine.002",
	"UpperChest": "DEF-spine.003",
	"Neck": "DEF-neck",
	"Head": "DEF-head",
	"LeftShoulder": "DEF-shoulder.L",
	"LeftUpperArm": "DEF-upper_arm.L",
	"LeftLowerArm": "DEF-forearm.L",
	"LeftHand": "DEF-hand.L",
	"LeftThumbMetacarpal": "DEF-thumb.01.L",
	"LeftThumbProximal": "DEF-thumb.02.L",
	"LeftThumbDistal": "DEF-thumb.03.L",
	"LeftIndexProximal": "DEF-f_index.01.L",
	"LeftIndexIntermediate": "DEF-f_index.02.L",
	"LeftIndexDistal": "DEF-f_index.03.L",
	"LeftMiddleProximal": "DEF-f_middle.01.L",
	"LeftMiddleIntermediate": "DEF-f_middle.02.L",
	"LeftMiddleDistal": "DEF-f_middle.03.L",
	"LeftRingProximal": "DEF-f_ring.01.L",
	"LeftRingIntermediate": "DEF-f_ring.02.L",
	"LeftRingDistal": "DEF-f_ring.03.L",
	"LeftLittleProximal": "DEF-f_pinky.01.L",
	"LeftLittleIntermediate": "DEF-f_pinky.02.L",
	"LeftLittleDistal": "DEF-f_pinky.03.L",
	"LeftUpperLeg": "DEF-thigh.L",
	"LeftLowerLeg": "DEF-shin.L",
	"LeftFoot": "DEF-foot.L",
	"LeftToes": "DEF-toe.L",
	"RightShoulder": "DEF-shoulder.R",
	"RightUpperArm": "DEF-upper_arm.R",
	"RightLowerArm": "DEF-forearm.R",
	"RightHand": "DEF-hand.R",
	"RightThumbMetacarpal": "DEF-thumb.01.R",
	"RightThumbProximal": "DEF-thumb.02.R",
	"RightThumbDistal": "DEF-thumb.03.R",
	"RightIndexProximal": "DEF-f_index.01.R",
	"RightIndexIntermediate": "DEF-f_index.02.R",
	"RightIndexDistal": "DEF-f_index.03.R",
	"RightMiddleProximal": "DEF-f_middle.01.R",
	"RightMiddleIntermediate": "DEF-f_middle.02.R",
	"RightMiddleDistal": "DEF-f_middle.03.R",
	"RightRingProximal": "DEF-f_ring.01.R",
	"RightRingIntermediate": "DEF-f_ring.02.R",
	"RightRingDistal": "DEF-f_ring.03.R",
	"RightLittleProximal": "DEF-f_pinky.01.R",
	"RightLittleIntermediate": "DEF-f_pinky.02.R",
	"RightLittleDistal": "DEF-f_pinky.03.R",
	"RightUpperLeg": "DEF-thigh.R",
	"RightLowerLeg": "DEF-shin.R",
	"RightFoot": "DEF-foot.R",
	"RightToes": "DEF-toe.R",
}


func _ready() -> void:
	var mpfb_map := _load_map(MPFB_MAP_PATH)
	var ual_map := _save_ual_map()
	if mpfb_map == null or ual_map == null:
		push_error("retarget: a bone map is missing")
		get_tree().quit(1)
		return
	var target := _load_scene(HERO_SCENE)
	var source := _load_scene(UAL_SCENE)
	if target == null or source == null:
		push_error("retarget: a scene did not load")
		get_tree().quit(1)
		return
	var target_skeleton := _find_skeleton(target)
	var source_skeleton := _find_skeleton(source)
	var source_player := _find_player(source)
	if target_skeleton == null or source_skeleton == null or source_player == null:
		push_error("retarget: a skeleton or an animation player is missing")
		get_tree().quit(1)
		return
	var pairs := _bone_pairs(mpfb_map, ual_map)
	print("retarget: %d humanoid bones mapped" % pairs.size())
	var library := AnimationLibrary.new()
	for name: StringName in CLIPS:
		var source_name: StringName = CLIPS[name]
		if not source_player.has_animation(source_name):
			push_error("retarget: missing clip %s" % source_name)
			continue
		var clip := _convert(
			source_player.get_animation(source_name), source_skeleton, target_skeleton, pairs
		)
		clip.loop_mode = Animation.LOOP_LINEAR
		clip.resource_name = name
		library.add_animation(name, clip)
		print(
			(
				"retarget: %s <- %s, %.2f s, %d tracks"
				% [name, source_name, clip.length, clip.get_track_count()]
			)
		)
	var error := ResourceSaver.save(library, OUTPUT_PATH)
	print("retarget: saved %s (error %d)" % [OUTPUT_PATH, error])
	get_tree().quit(0 if error == OK else 1)


func _convert(
	animation: Animation, from: Skeleton3D, to: Skeleton3D, pairs: Dictionary
) -> Animation:
	var clip := Animation.new()
	clip.length = animation.length
	for track: int in range(animation.get_track_count()):
		var path := animation.track_get_path(track)
		var bone := _path_bone(path)
		if bone.is_empty() or not pairs.has(bone):
			continue
		var target_bone: String = pairs[bone]
		var target_index := to.find_bone(target_bone)
		var source_index := from.find_bone(bone)
		if target_index < 0 or source_index < 0:
			continue
		var kind := animation.track_get_type(track)
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D:
			continue
		# Positions only matter for the hips and the root; the rest would
		# stretch the body of a differently sized character.
		if kind == Animation.TYPE_POSITION_3D and target_bone != "pelvis" and target_bone != "Root":
			continue
		var new_track := clip.add_track(kind)
		clip.track_set_path(new_track, NodePath("Skeleton3D:%s" % target_bone))
		var source_rest := from.get_bone_rest(source_index)
		var target_rest := to.get_bone_rest(target_index)
		var delta_rest := target_rest * source_rest.affine_inverse()
		var keys := animation.track_get_key_count(track)
		clip.track_set_interpolation_type(new_track, animation.track_get_interpolation_type(track))
		for key: int in range(keys):
			var time := animation.track_get_key_time(track, key)
			var value: Variant = animation.track_get_key_value(track, key)
			if kind == Animation.TYPE_ROTATION_3D:
				var wanted := delta_rest.basis * Basis(value as Quaternion)
				clip.rotation_track_insert_key(new_track, time, wanted.get_rotation_quaternion())
			else:
				var transformed: Vector3 = delta_rest * (value as Vector3)
				clip.position_track_insert_key(new_track, time, transformed)
		## The same loop the source uses, so a blended walk does not pop.
		if animation.track_get_interpolation_loop_wrap(track):
			clip.track_set_interpolation_loop_wrap(new_track, true)
	return clip


func _path_bone(path: NodePath) -> String:
	return path.get_concatenated_subnames()


func _bone_pairs(mpfb_map: BoneMap, ual_map: BoneMap) -> Dictionary:
	var out := {}
	var profile := mpfb_map.profile
	for index: int in range(profile.bone_size):
		var role := profile.get_bone_name(index)
		var mpfb := mpfb_map.get_skeleton_bone_name(role)
		var ual := ual_map.get_skeleton_bone_name(role)
		if mpfb.is_empty() or ual.is_empty():
			continue
		out[String(ual)] = String(mpfb)
	return out


func _load_scene(path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	add_child(scene)
	return scene


func _load_map(path: String) -> BoneMap:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as BoneMap


func _save_ual_map() -> BoneMap:
	var map := BoneMap.new()
	map.profile = SkeletonProfileHumanoid.new()
	for role: String in UAL_BONES:
		map.set_skeleton_bone_name(role, UAL_BONES[role])
	var error := ResourceSaver.save(map, UAL_MAP_PATH)
	if error != OK:
		return null
	return load(UAL_MAP_PATH) as BoneMap


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null
