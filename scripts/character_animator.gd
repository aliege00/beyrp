class_name CharacterAnimator
extends Node
## Plays the real humanoid clips from the Quaternius library on one skeleton.
##
## The clips are stored in `assets/characters/animations/ual_humanoid.res` by
## `tools/retarget_animations.tscn`, already rebased onto the MPFB rest pose.
## They are not made from bone code here: a bone-coded walk is what made the old
## crowd look wrong.
##
## Two modes:
## - [code]blend = true[/code] builds an [AnimationTree] with one
##   [AnimationNodeBlendSpace1D]. Give it a speed in m/s and it blends idle,
##   walk, jog and sprint. The player uses this.
## - [code]blend = false[/code] gives a plain [AnimationPlayer] with one clip at
##   a time. A crowd can use this and skip the tree cost.
##
## The node is added next to the skeleton, so the clip tracks
## (`Skeleton3D:<bone>`) resolve inside every character scene.

const LIBRARY_PATH: String = "res://assets/characters/animations/ual_humanoid.res"

## Speed in m/s at each blend point. The walk and jog clips are not slowed down
## by the tree: it blends them, so the feet stay near the ground.
const BLEND_IDLE: float = 0.0
const BLEND_WALK: float = 1.4
const BLEND_JOG: float = 4.6
const BLEND_SPRINT: float = 7.6

var player: AnimationPlayer
var tree: AnimationTree
var skeleton: Skeleton3D
var blend: bool = false


## Builds the player (and the tree) under [param target]. Safe to call twice.
func setup(target: Skeleton3D, with_blend: bool = true) -> void:
	if target == null or player != null:
		return
	skeleton = target
	blend = with_blend
	var library := load(LIBRARY_PATH) as AnimationLibrary
	if library == null:
		push_warning("CharacterAnimator: %s is missing" % LIBRARY_PATH)
		return
	player = AnimationPlayer.new()
	player.name = "Animator"
	target.get_parent().add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", library)
	if not blend:
		player.play(&"idle")
		return
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	target.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = _build_tree(library)
	tree.active = true
	set_speed(0.0)


## Speed in m/s. Only the blend mode uses it.
func set_speed(speed: float) -> void:
	if tree == null:
		return
	tree.set("parameters/blend/blend_position", clampf(speed, BLEND_IDLE, BLEND_SPRINT))


## Plays one clip by name on the plain player.
func play(clip: StringName) -> void:
	if player == null:
		return
	if not player.has_animation(clip):
		return
	player.play(clip)


## The clip that is playing, for the tests.
func current_clip() -> StringName:
	if player == null:
		return &""
	return player.current_animation


func _build_tree(library: AnimationLibrary) -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = BLEND_IDLE
	space.max_space = BLEND_SPRINT
	space.sync = true
	var points: Array[float] = [BLEND_IDLE, BLEND_WALK, BLEND_JOG, BLEND_SPRINT]
	var names: Array[StringName] = [&"idle", &"walk", &"jog", &"sprint"]
	for index: int in range(names.size()):
		if not library.has_animation(names[index]):
			continue
		var node := AnimationNodeAnimation.new()
		node.animation = names[index]
		space.add_blend_point(node, points[index], -1, names[index])
	graph.add_node(&"blend", space, Vector2(0.0, 0.0))
	graph.connect_node(&"output", 0, &"blend")
	return graph
