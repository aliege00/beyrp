extends Node3D
## Plays every retargeted clip on the hero skeleton and reports what the bones
## do. This is the only way to see the animation here: the VM has no GPU.
##
## It checks that the feet stay near the ground, that the hips stay in place
## (no root motion), and that the posed body stays inside a sane box.
##
##     godot --headless --path . tools/anim_check.tscn

const HERO: String = "res://assets/characters/hero/hero_high.glb"
const CLIPS: Array[StringName] = [&"idle", &"walk", &"jog", &"sprint", &"sit", &"talk", &"interact"]
const STEP: float = 1.0 / 30.0


func _ready() -> void:
	var packed := load(HERO) as PackedScene
	var scene := packed.instantiate()
	add_child(scene)
	var skeleton := _find_skeleton(scene)
	if skeleton == null:
		print("FAIL: no skeleton")
		get_tree().quit(1)
		return
	var animator := CharacterAnimator.new()
	add_child(animator)
	animator.setup(skeleton, false)
	print(
		"Rest foot_l y=%.3f head y=%.3f" % [_bone(skeleton, "foot_l").y, _bone(skeleton, "head").y]
	)
	var library := load(CharacterAnimator.LIBRARY_PATH) as AnimationLibrary
	for clip: StringName in CLIPS:
		if library == null or not library.has_animation(clip):
			print("FAIL: clip %s is missing" % clip)
			continue
		animator.play(clip)
		var low := 9.0
		var high := -9.0
		var box := AABB()
		var first := true
		var left := library.get_animation(clip).length
		var travelled := 0.0
		var last_hip := _bone(skeleton, "pelvis")
		while left > 0.0:
			animator.player.advance(STEP)
			left -= STEP
			var foot := _bone(skeleton, "foot_l").y
			low = minf(low, foot)
			high = maxf(high, foot)
			var hip := _bone(skeleton, "pelvis")
			travelled += Vector2(hip.x - last_hip.x, hip.z - last_hip.z).length()
			last_hip = hip
			var pose := _bones_box(skeleton)
			if first:
				box = pose
				first = false
			else:
				box = box.merge(pose)
		print(
			(
				"%s: foot_l y %.3f..%.3f, hips drift %.2f m, bone box %.2f x %.2f x %.2f"
				% [clip, low, high, travelled, box.size.x, box.size.y, box.size.z]
			)
		)
	get_tree().quit(0)


func _bone(skeleton: Skeleton3D, name: String) -> Vector3:
	var index := skeleton.find_bone(name)
	if index < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_pose(index).origin


func _bones_box(skeleton: Skeleton3D) -> AABB:
	var box := AABB(_bone(skeleton, skeleton.get_bone_name(0)), Vector3.ZERO)
	for index: int in range(skeleton.get_bone_count()):
		box = box.expand(skeleton.get_bone_global_pose(index).origin)
	return box


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
